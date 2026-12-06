import Foundation
import Combine
import SwiftUI

// Eine Aufgabe für heute.
// element = Nummer des Elements (E1…E7), place = Platz am Stab (1…7, 8 = Jetzt, nil = nicht am Stab)
struct STask: Identifiable, Codable, Equatable {
    var id = UUID()
    var title: String
    var note: String = ""        // Beschreibung, optional, nur im Jetzt-Platz sichtbar
    var category: String = ""    // optional, nur im Jetzt-Platz sichtbar
    var element: Int? = nil
    var place: Int? = nil
}

// Was oben im Jetzt-Fenster der Maske steht
enum JetztState: Equatable {
    case working(STask)      // Element mit Aufgabe steckt im Jetzt-Platz
    case justDone(String)    // gerade erledigt, Element steckt noch im Jetzt-Platz
    case stray(Int)          // Element ohne Aufgabe im Jetzt-Platz
    case setup(STask)        // Aufgabe wartet auf ein Element („Element aufstecken“)
    case next                // Elemente am Stab, Jetzt-Platz leer
    case empty               // nichts mehr am Stab
}

// Was im Listenfenster neben einem Platz steht
enum RowState: Equatable {
    case task(STask)
    case toStorage           // Element ohne Aufgabe (z. B. erledigt) → in den Speicher
    case contactError
    case empty               // Platzhalter
}

// Zustand von Stab und Tagesplan.
// Die App bildet genau einen Tag ab: höchstens 7 Aufgaben, so viele wie Plätze am Stab.
// Ablauf:
//  1. Aufgaben anlegen (Handy in der Hand).
//  2. Handy in die Box. Oben erscheint jede Aufgabe ohne Element einzeln: „Element aufstecken“.
//     Das nächste neue Element, das irgendwo am Stab aufgesteckt wird, gehört zu ihr.
//  3. Element in den Jetzt-Platz → oben steht die Aufgabe. Noch offen → zurück auf einen beliebigen Platz,
//     die Aufgabe wandert mit ihrem Element mit. Abnehmen allein erledigt nichts.
//  4. Haken (Touch-Knopf durch die Maske) → erledigt, das Element ist frei, das Licht leuchtet,
//     bis es vom Stab genommen und in den Speicher gelegt ist.
//     Haken nochmal drücken, solange das Element noch im Jetzt-Platz steckt → zurücknehmen.
//  5. Feierabend (Handy in der Hand): Rückblick, offene Aufgaben am Stab lassen oder Plan zurücksetzen.
final class StabStore: ObservableObject {
    static let places = 7          // Plätze 1…7 (1 = unten), Platz 8 = Jetzt
    static let jetzt = 8
    static let maxTasks = 7
    private static let testKey = "olt.testMode"

    @Published private(set) var tasks: [STask] = []   // Jetzt, dann oben am Stab zuerst, dann ohne Platz
    @Published private(set) var doneToday: [STask] = []
    @Published private(set) var stab: [Int] = Array(repeating: 0, count: 8)   // P1…P7, Jetzt: 0 leer, -1 Kontaktfehler, 1…7 = E1…E7
    @Published private(set) var hasStabData = false
    @Published private(set) var lastDone: String? = nil
    @Published private(set) var canUndo = false
    @Published private(set) var hand: Int? = nil    // Testmodus: zuletzt abgenommenes Element mit Aufgabe
    @Published var testMode = false {
        didSet {
            UserDefaults.standard.set(testMode, forKey: Self.testKey)
            if !testMode { resetTest() }
        }
    }

    private var real = [Int](repeating: 0, count: 8)   // was der Stab per Bluetooth meldet
    private var overrides: [Int: Int] = [:]            // Testmodus: Platz-Index → simulierter Wert
    private var freed: Set<Int> = []                   // ohne Aufgabe, steckt aber noch am Stab
    private var undoInfo: (task: STask, element: Int)? = nil
    private var day = ""                               // Datum, zu dem doneToday gehört

    private let saveKey = "olt.day.v2"

    init() {
        testMode = UserDefaults.standard.object(forKey: Self.testKey) as? Bool ?? false
        load()
        apply(saving: false)
        checkNewDay()
    }

    // MARK: Abfragen

    func task(_ id: UUID?) -> STask? {
        guard let id else { return nil }
        return tasks.first { $0.id == id }
    }

    func owner(of e: Int) -> STask? { tasks.first { $0.element == e } }

    func isOnStab(_ t: STask) -> Bool {
        guard let e = t.element else { return false }
        return stab.contains(e)
    }

    var canAddTask: Bool { tasks.count < Self.maxTasks }

    // Aufgaben, die noch einem Element am Stab gehören (für den Feierabend)
    var openOnStab: [STask] { tasks.filter { isOnStab($0) } }

    // Die Aufgabe, die gerade auf ein Element wartet (in der Reihenfolge des Anlegens)
    var setupTask: STask? { tasks.first { $0.element == nil } }

    var jetztState: JetztState {
        let e = stab[Self.jetzt - 1]
        if e > 0 {
            if let t = owner(of: e) { return .working(t) }
            if freed.contains(e) && canUndo { return .justDone(lastDone ?? "") }
            return .stray(e)
        }
        if let t = setupTask { return .setup(t) }
        // Auch ein Element, das gerade in der Hand ist (zugeordnet, aber nicht am Stab), ist noch offen
        if tasks.contains(where: { $0.element != nil }) { return .next }
        return .empty
    }

    func row(_ p: Int) -> RowState {
        let e = stab[p - 1]
        if e < 0 { return .contactError }
        if e == 0 { return .empty }
        if let t = owner(of: e) { return .task(t) }
        return .toStorage
    }

    // Licht am Speicher: solange ein Element ohne Aufgabe am Stab steckt
    var lightOn: Bool { stab.contains { $0 > 0 && owner(of: $0) == nil } }

    var stabLine: String {
        stab.map { $0 == 0 ? "-" : ($0 < 0 ? "?" : "E\($0)") }.joined(separator: ",")
    }

    // MARK: Meldung vom Stab, z. B. "E4,-,E1,-,-,-,-,E3"

    func receive(_ text: String) {
        let parts = text.split(separator: ",", omittingEmptySubsequences: false)
            .map { $0.trimmingCharacters(in: .whitespaces) }
        guard parts.count == 8 else { return }
        var new = [Int](repeating: 0, count: 8)
        for (i, p) in parts.enumerated() {
            if p == "?" { new[i] = -1 }
            else if p.hasPrefix("E"), let n = Int(p.dropFirst()), (1...7).contains(n) { new[i] = n }
        }
        // Echte Änderung auf einem Platz hebt die Simulation dort auf
        for i in 0..<8 where new[i] != real[i] { overrides[i] = nil }
        // Ein echtes Element gibt es nur einmal: simulierte Plätze mit derselben Nummer werden leer
        for e in new where e > 0 {
            for (i, v) in overrides where v == e && new[i] != e { overrides[i] = 0 }
        }
        if let h = hand, new.contains(h) { hand = nil }
        let changed = new != real || !hasStabData
        real = new
        hasStabData = true
        if changed { apply() }
    }

    // MARK: Zustand neu berechnen

    private func apply(saving: Bool = true) {
        var s = (0..<8).map { overrides[$0] ?? real[$0] }
        // Doppelte Nummer: nur der erste Platz zählt, die weiteren zeigen „Kontakt prüfen“
        var seen = Set<Int>()
        for i in [Self.jetzt - 1] + Array(0..<Self.places) where s[i] > 0 {
            if seen.contains(s[i]) { s[i] = -1 } else { seen.insert(s[i]) }
        }
        stab = s
        relayout()
        if saving { save() }
    }

    private func relayout() {
        // abgenommene freie Elemente sind wieder normal verfügbar
        freed = freed.filter { stab.contains($0) }
        // Zurücknehmen geht nur, solange das Element noch im Jetzt-Platz steckt
        if let u = undoInfo, stab[Self.jetzt - 1] != u.element { undoInfo = nil }
        canUndo = undoInfo != nil

        // 1. Aufgaben folgen ihrem Element
        for i in tasks.indices {
            if let e = tasks[i].element, let idx = stab.firstIndex(of: e) {
                tasks[i].place = idx + 1
            } else {
                tasks[i].place = nil
            }
        }

        // 2. Neues Element (egal auf welchem Platz) gehört zur Aufgabe, die gerade wartet
        for idx in 0..<8 {
            let e = stab[idx]
            guard e > 0, !freed.contains(e), owner(of: e) == nil,
                  let t = tasks.firstIndex(where: { $0.element == nil }) else { continue }
            tasks[t].element = e
            tasks[t].place = idx + 1
        }

        // 3. Sortieren: Jetzt, dann von oben nach unten, dann ohne Platz (Reihenfolge sonst stabil)
        tasks = tasks.enumerated().sorted { a, b in
            let pa = a.element.place ?? 0, pb = b.element.place ?? 0
            return pa != pb ? pa > pb : a.offset < b.offset
        }.map { $0.element }
    }

    // MARK: Haken-Knopf

    func pressCheck() {
        switch jetztState {
        case .working(let t): markDone(t.id)
        case .justDone: undoDone()
        default: break
        }
    }

    private func markDone(_ id: UUID) {
        guard let i = tasks.firstIndex(where: { $0.id == id }) else { return }
        var t = tasks.remove(at: i)
        if let e = t.element {
            if stab.contains(e) { freed.insert(e) }
            if stab[Self.jetzt - 1] == e { undoInfo = (task: t, element: e) } else { undoInfo = nil }
        } else {
            undoInfo = nil
        }
        t.element = nil
        t.place = nil
        doneToday.append(t)
        lastDone = t.title
        apply()
    }

    private func undoDone() {
        guard let u = undoInfo, stab[Self.jetzt - 1] == u.element else { return }
        doneToday.removeAll { $0.id == u.task.id }
        freed.remove(u.element)
        tasks.append(u.task)
        undoInfo = nil
        lastDone = doneToday.last?.title
        apply()
    }

    // MARK: Planen

    @discardableResult
    func add(title: String, note: String, category: String) -> Bool {
        let t = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty, canAddTask else { return false }
        tasks.append(STask(title: t,
                           note: note.trimmingCharacters(in: .whitespacesAndNewlines),
                           category: category.trimmingCharacters(in: .whitespacesAndNewlines)))
        apply()
        return true
    }

    func update(_ id: UUID, title: String, note: String, category: String) {
        let t = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty, let i = tasks.firstIndex(where: { $0.id == id }) else { return }
        tasks[i].title = t
        tasks[i].note = note.trimmingCharacters(in: .whitespacesAndNewlines)
        tasks[i].category = category.trimmingCharacters(in: .whitespacesAndNewlines)
        apply()
    }

    // Aufgabe löschen. Steckt ihr Element am Stab, wird es frei (Licht zeigt: in den Speicher).
    func delete(_ id: UUID) {
        if let e = task(id)?.element, stab.contains(e) { freed.insert(e) }
        tasks.removeAll { $0.id == id }
        apply()
    }

    // MARK: Feierabend

    // keepOpen = true: offene Aufgaben bleiben ihren Elementen zugeordnet und sind morgen wieder da.
    // keepOpen = false: Plan zurücksetzen. Alle Aufgaben weg, alle Elemente frei.
    func endDay(keepOpen: Bool) {
        if !keepOpen {
            for t in tasks { if let e = t.element, stab.contains(e) { freed.insert(e) } }
            tasks = []
        }
        doneToday = []
        lastDone = nil
        undoInfo = nil
        day = Self.today
        apply()
    }

    // Neuer Kalendertag ohne Feierabend: der Rückblick von gestern verschwindet, der Plan bleibt
    func checkNewDay() {
        guard day != Self.today else { return }
        if !day.isEmpty { doneToday = [] }
        lastDone = nil
        day = Self.today
        save()
    }

    private static var today: String {
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd"
        return f.string(from: Date())
    }

    // MARK: Testmodus (Plätze ohne Stecker per Antippen in der Maske, nur Entwicklung)

    // belegt → Element abnehmen (gehört es zu einer Aufgabe, ist es „in der Hand“)
    // leer   → Element aus der Hand aufstecken, sonst ein freies Element aus dem Speicher
    func tapPlace(_ p: Int) {
        guard testMode else { return }
        let idx = p - 1
        let cur = stab[idx]
        if cur != 0 {
            overrides[idx] = 0
            hand = (cur > 0 && owner(of: cur) != nil) ? cur : nil
        } else {
            guard let e = hand ?? freeElement() else { return }
            overrides[idx] = e
            hand = nil
        }
        apply()
    }

    private func freeElement() -> Int? {
        (1...7).first { n in !stab.contains(n) && owner(of: n) == nil && n != hand }
    }

    func resetTest() {
        overrides = [:]
        hand = nil
        apply()
    }

    // Alles löschen (Einstellungen → Entwicklung)
    func resetAll() {
        tasks = []
        doneToday = []
        freed = []
        overrides = [:]
        hand = nil
        undoInfo = nil
        lastDone = nil
        apply()
    }

    // MARK: Speichern (lokal auf dem Gerät)

    private struct Saved: Codable {
        var tasks: [STask]
        var doneToday: [STask]
        var overrides: [Int: Int]
        var freed: [Int]
        var day: String
    }

    private func save() {
        let s = Saved(tasks: tasks, doneToday: doneToday, overrides: overrides, freed: Array(freed), day: day)
        if let data = try? JSONEncoder().encode(s) {
            UserDefaults.standard.set(data, forKey: saveKey)
        }
    }

    private func load() {
        guard let data = UserDefaults.standard.data(forKey: saveKey),
              let saved = try? JSONDecoder().decode(Saved.self, from: data) else { return }
        tasks = saved.tasks
        doneToday = saved.doneToday
        overrides = saved.overrides
        freed = Set(saved.freed)
        day = saved.day
    }
}
