import SwiftUI
import Combine
import UIKit

// Die Box-Ansicht: Das iPhone steckt hochkant hinter der Maske.
// Sichtbar sind nur die Ausschnitte:
//   Jetzt-Fenster (oben)   – Aufgabe im Jetzt-Platz bzw. „Element aufstecken“ beim Einrichten
//   Haken (rundes Loch)    – Touch-Knopf: erledigt / nochmal drücken = zurücknehmen
//   Liste (unten rechts)   – 7 Zeilen, je eine neben einem Platz (Platz 1 unten), nur Titel
//   Licht (kleines Loch)   – leuchtet, solange ein freies Element in den Speicher gehört
// Lang auf das Jetzt-Fenster drücken öffnet das Menü (zurück zur Planung; in der Entwicklung: Ausrichten, Testmodus).
struct StabView: View {
    @EnvironmentObject var store: StabStore
    @EnvironmentObject var box: BoxConnection
    @Environment(\.dismiss) private var dismiss

    // Feierabend direkt aus der Box öffnen (wird von der Planung gesetzt)
    var onDayEnd: (() -> Void)? = nil

    private enum Mode { case normal, menu, calibrate }

    @State private var mask = MaskLayout.load()
    @AppStorage("st.brightness") private var brightness = 0.35
    @AppStorage("olt.dev") private var devMode = false
    @State private var mode: Mode = .normal
    @State private var zone: Zone = .jetzt
    @State private var resizing = false
    @State private var pulse = false
    @State private var shift = CGSize.zero
    @State private var dragStart: NRect? = nil
    @State private var savedBrightness: CGFloat? = nil
    private let shiftTimer = Timer.publish(every: 180, on: .main, in: .common).autoconnect()

    // Ohne Verbindung (und ohne Testmodus) kann die Box nichts erkennen
    private var offline: Bool { !box.isConnected && !store.testMode }

    var body: some View {
        GeometryReader { geo in
            let size = geo.size
            ZStack(alignment: .topLeading) {
                Theme.display
                listZone(size)
                checkZone(size)
                lightZone(size)
                jetztZone(size)
                if mode == .calibrate { calibrationOverlay(size) }
            }
            .offset(mode == .normal ? shift : .zero)
            .animation(.easeInOut(duration: 0.35), value: store.tasks)
            .animation(.easeInOut(duration: 0.35), value: store.stab)
        }
        .ignoresSafeArea()
        .statusBarHidden()
        .persistentSystemOverlays(.hidden)
        .onAppear {
            UIApplication.shared.isIdleTimerDisabled = true
            savedBrightness = currentScreen?.brightness
            setBrightness(brightness)
            withAnimation(.easeInOut(duration: 1.6).repeatForever(autoreverses: true)) { pulse = true }
        }
        .onDisappear {
            UIApplication.shared.isIdleTimerDisabled = false
            if let b = savedBrightness { currentScreen?.brightness = b }
        }
        .onReceive(shiftTimer) { _ in
            // Schutz vor Einbrennen: alles minimal verschieben
            shift = CGSize(width: Double.random(in: -2...2), height: Double.random(in: -2...2))
        }
        .onChange(of: brightness) { _, value in setBrightness(value) }
        .onChange(of: mask) { _, value in value.save() }
    }

    // MARK: Jetzt-Fenster

    @ViewBuilder
    private func jetztZone(_ size: CGSize) -> some View {
        let r = mask.frame(.jetzt, in: size)
        Group {
            switch mode {
            case .normal:
                jetztContent
                    .contentShape(Rectangle())
                    .onTapGesture { if store.testMode { store.tapPlace(StabStore.jetzt) } }
                    .onLongPressGesture(minimumDuration: 1.0) { mode = .menu }
            case .menu:
                menuPanel
            case .calibrate:
                calibrationPanel(size)
            }
        }
        .frame(width: max(r.width, 1), height: max(r.height, 1), alignment: .topLeading)
        .position(x: r.midX, y: r.midY)
    }

    private var jetztContent: some View {
        VStack(alignment: .leading, spacing: 3) {
            if offline {
                label("BOX NICHT VERBUNDEN")
                hint("Schalte die Box ein. Sie verbindet sich von selbst.")
            } else {
                switch store.jetztState {
                case .working(let t):
                    label(t.category.isEmpty ? "JETZT" : "JETZT · \(t.category.uppercased())")
                    bigTitle(t.title, lines: t.note.isEmpty ? 3 : 2)
                    if !t.note.isEmpty {
                        Text(t.note)
                            .font(Theme.fixed(14))
                            .foregroundStyle(Theme.displayInk.opacity(0.6))
                            .lineLimit(3).minimumScaleFactor(0.8)
                    }
                case .justDone(let title):
                    label("ERLEDIGT")
                    bigTitle(title, opacity: 0.5, lines: 2)
                    Text("Element in den Speicher legen")
                        .font(Theme.fixed(16, .medium)).foregroundStyle(Theme.displayAccent)
                case .stray:
                    label("FREIES ELEMENT")
                    Text("Leg es in den Speicher.")
                        .font(Theme.fixed(18, .medium)).foregroundStyle(Theme.displayAccent)
                case .setup(let t):
                    label("ELEMENT AUFSTECKEN")
                    bigTitle(t.title, lines: 2)
                    Text("auf einen freien Platz")
                        .font(Theme.fixed(13)).foregroundStyle(Theme.displayInk.opacity(0.5))
                case .next:
                    hint("Nächste Aufgabe in den Jetzt-Platz stecken")
                case .empty:
                    hint("Am Stab ist nichts mehr offen.")
                    Spacer(minLength: 4)
                    HStack(spacing: 8) {
                        displayButton("Feierabend", filled: true) {
                            if let onDayEnd { onDayEnd() } else { dismiss() }
                        }
                        displayButton("Zur Planung", filled: false) { dismiss() }
                    }
                }
            }
            Spacer(minLength: 0)
            if store.testMode { testFooter }
        }
        .padding(12)
    }

    // Knopf im Jetzt-Fenster (nur wenn das Handy ohnehin herausgenommen wird)
    private func displayButton(_ title: String, filled: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(Theme.fixed(14, .semibold))
                .foregroundStyle(filled ? Theme.display : Theme.displayInk)
                .frame(maxWidth: .infinity, minHeight: 34)
                .background(
                    RoundedRectangle(cornerRadius: 9)
                        .fill(filled ? Theme.displayAccent : Color.clear)
                        .overlay(RoundedRectangle(cornerRadius: 9)
                            .stroke(Theme.displayInk.opacity(filled ? 0 : 0.4), lineWidth: 1))
                )
        }
        .buttonStyle(.plain)
    }

    private var testFooter: some View {
        HStack(spacing: 6) {
            Text("TEST")
            if let h = store.hand { Text("· in der Hand: E\(h)") }
            Spacer(minLength: 0)
        }
        .font(Theme.fixed(10))
        .foregroundStyle(Theme.displayAccent.opacity(0.6))
    }

    private func label(_ s: String) -> some View {
        Text(s).font(Theme.fixed(11, .semibold)).kerning(0.8)
            .foregroundStyle(Theme.displayInk.opacity(0.45))
            .lineLimit(1)
    }

    private func bigTitle(_ s: String, opacity: Double = 0.95, lines: Int) -> some View {
        Text(s).font(Theme.fixed(26, .semibold))
            .foregroundStyle(Theme.displayInk.opacity(opacity))
            .lineLimit(lines).minimumScaleFactor(0.5)
    }

    private func hint(_ s: String) -> some View {
        Text(s).font(Theme.fixed(19, .medium))
            .foregroundStyle(Theme.displayInk.opacity(0.75))
            .lineLimit(3).minimumScaleFactor(0.6)
    }

    // MARK: Liste neben den Plätzen (nur Titel)

    private func listZone(_ size: CGSize) -> some View {
        ForEach(1...StabStore.places, id: \.self) { p in
            let r = mask.rowFrame(p, in: size)
            rowView(p, height: r.height)
                .frame(width: max(r.width, 1), height: max(r.height, 1), alignment: .leading)
                .contentShape(Rectangle())
                .onTapGesture { if mode == .normal { store.tapPlace(p) } }
                .position(x: r.midX, y: r.midY)
        }
    }

    @ViewBuilder
    private func rowView(_ p: Int, height: Double) -> some View {
        let fs = min(16, max(10, height * 0.48))
        Group {
            switch store.row(p) {
            case .task(let t):
                Text(t.title)
                    .font(Theme.fixed(fs, .medium))
                    .foregroundStyle(Theme.displayInk.opacity(0.85))
                    .lineLimit(1).minimumScaleFactor(0.6)
            case .toStorage:
                Text("in den Speicher")
                    .font(Theme.fixed(fs - 2)).foregroundStyle(Theme.displayAccent.opacity(0.8))
                    .lineLimit(1).minimumScaleFactor(0.6)
            case .contactError:
                Text("Kontakt prüfen")
                    .font(Theme.fixed(fs - 2)).foregroundStyle(Theme.displayAccent.opacity(0.8))
                    .lineLimit(1).minimumScaleFactor(0.6)
            case .empty:
                // Platzhalter neben einem freien Platz
                Rectangle().fill(Theme.displayInk.opacity(0.14))
                    .frame(height: 1)
                    .padding(.trailing, 10)
            }
        }
        .padding(.leading, 8)
    }

    // MARK: Haken-Knopf

    private func checkZone(_ size: CGSize) -> some View {
        let r = mask.frame(.check, in: size)
        let state = store.jetztState
        let active: Bool = { if case .working = state { return !offline }; return false }()
        let undo: Bool = { if case .justDone = state { return store.canUndo }; return false }()
        return ZStack {
            Circle().fill(undo ? Theme.displayAccent : Theme.displayInk.opacity(active ? 0.12 : 0.04))
            Circle().stroke(Theme.displayInk.opacity(active ? 0.7 : 0.15), lineWidth: 1.5)
            Image(systemName: "checkmark")
                .font(.system(size: r.width * 0.42, weight: .semibold))
                .foregroundStyle(undo ? Theme.display : Theme.displayInk.opacity(active ? 0.95 : 0.2))
        }
        .frame(width: max(r.width, 1), height: max(r.height, 1))
        .contentShape(Circle())
        .onTapGesture {
            guard mode == .normal, active || undo else { return }
            UIImpactFeedbackGenerator(style: .medium).impactOccurred()
            store.pressCheck()
        }
        .accessibilityLabel(undo ? "Erledigt zurücknehmen" : "Erledigt")
        .position(x: r.midX, y: r.midY)
    }

    // MARK: Licht am Speicher

    private func lightZone(_ size: CGSize) -> some View {
        let r = mask.frame(.light, in: size)
        let on = store.lightOn
        return Circle()
            .fill(on ? Theme.light.opacity(pulse ? 1.0 : 0.55) : Theme.display)
            .shadow(color: on ? Theme.light.opacity(0.8) : .clear, radius: r.width * 0.4)
            .frame(width: max(r.width, 1), height: max(r.height, 1))
            .position(x: r.midX, y: r.midY)
    }

    // MARK: Menü (lang auf das Jetzt-Fenster drücken)

    private var menuPanel: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Circle().fill(box.isConnected ? Theme.displayAccent : Color.gray).frame(width: 6, height: 6)
                Text(box.status).lineLimit(1)
                Spacer()
                Button("Schließen") { mode = .normal }.bold()
            }
            .font(Theme.fixed(12))
            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 6) {
                menuButton("Zur Planung") { dismiss() }
                if devMode {
                    menuButton("Ausrichten") { zone = .jetzt; mode = .calibrate }
                    menuButton(store.testMode ? "Testmodus aus" : "Testmodus an") { store.testMode.toggle() }
                    if store.testMode { menuButton("Test-Plätze leeren") { store.resetTest() } }
                }
            }
        }
        .padding(8)
        .foregroundStyle(Theme.displayInk)
        .background(Color(white: 0.08))
    }

    private func menuButton(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title).font(Theme.fixed(13, .medium))
                .frame(maxWidth: .infinity, minHeight: 30)
                .background(RoundedRectangle(cornerRadius: 8).fill(Color.white.opacity(0.12)))
        }
        .buttonStyle(.plain)
    }

    // MARK: Ausrichten (Entwicklung)

    // Umrisse aller Ausschnitte; ohne Maske lassen sie sich an den Griffen ziehen
    private func calibrationOverlay(_ size: CGSize) -> some View {
        ZStack(alignment: .topLeading) {
            ForEach(Zone.allCases) { z in
                let r = mask.frame(z, in: size)
                let sel = z == zone
                Group {
                    if z.isCircle {
                        Circle().stroke(Color.orange, lineWidth: sel ? 3 : 1)
                    } else {
                        Rectangle().stroke(Color.orange, lineWidth: sel ? 3 : 1)
                    }
                }
                .frame(width: r.width, height: r.height)
                .position(x: r.midX, y: r.midY)
                .allowsHitTesting(false)

                handle(z, size: size, resize: false).position(x: r.minX - 12, y: r.minY - 12)
                handle(z, size: size, resize: true).position(x: r.maxX + 12, y: r.maxY + 12)
            }
            ForEach(1...StabStore.places, id: \.self) { p in
                let r = mask.rowFrame(p, in: size)
                Rectangle().fill(Color.orange.opacity(0.6)).frame(width: r.width, height: 1)
                    .position(x: r.midX, y: r.midY)
                    .allowsHitTesting(false)
                Text("\(p)").font(.system(size: 10, weight: .bold)).foregroundStyle(.orange)
                    .position(x: r.minX - 8, y: r.midY)
                    .allowsHitTesting(false)
            }
        }
    }

    private func handle(_ z: Zone, size: CGSize, resize: Bool) -> some View {
        Circle()
            .fill(Color.orange.opacity(z == zone ? 0.9 : 0.5))
            .frame(width: 18, height: 18)
            .overlay(Image(systemName: resize ? "arrow.up.left.and.arrow.down.right" : "arrow.up.and.down.and.arrow.left.and.right")
                .font(.system(size: 8, weight: .bold)).foregroundStyle(.black))
            .frame(width: 36, height: 36)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 1, coordinateSpace: .global)
                    .onChanged { v in
                        zone = z
                        if dragStart == nil { dragStart = mask[z] }
                        guard let start = dragStart else { return }
                        var m = mask
                        m[z] = start
                        let dy: Double = (resize && z.isCircle) ? 0 : Double(v.translation.height)
                        m.nudge(z, dx: Double(v.translation.width), dy: dy, resize: resize, in: size)
                        mask = m
                    }
                    .onEnded { _ in dragStart = nil }
            )
    }

    // Bedienfeld im Jetzt-Fenster: Ausschnitt wählen, mit Pfeilen verschieben oder Größe ändern
    private func calibrationPanel(_ size: CGSize) -> some View {
        VStack(spacing: 5) {
            Picker("", selection: $zone) {
                ForEach(Zone.allCases) { Text($0.rawValue).tag($0) }
            }
            .pickerStyle(.segmented)

            HStack(spacing: 4) {
                Picker("", selection: $resizing) {
                    Text("Lage").tag(false)
                    Text("Größe").tag(true)
                }
                .pickerStyle(.segmented)
                .frame(width: 96)
                Spacer(minLength: 0)
                arrow("arrow.left", dx: -1, dy: 0, size: size)
                arrow("arrow.up", dx: 0, dy: -1, size: size)
                arrow("arrow.down", dx: 0, dy: 1, size: size)
                arrow("arrow.right", dx: 1, dy: 0, size: size)
            }

            HStack(spacing: 6) {
                Image(systemName: "sun.min").font(.system(size: 11))
                Slider(value: $brightness, in: 0.05...1.0)
                Button("Standard") { mask = MaskLayout() }.font(.system(size: 11))
                Button("Fertig") { mode = .normal }.font(.system(size: 13, weight: .bold))
            }
        }
        .controlSize(.small)
        .padding(6)
        .foregroundStyle(.white)
        .background(Color(white: 0.08).opacity(0.92))
        .environment(\.colorScheme, .dark)
    }

    private func arrow(_ icon: String, dx: Double, dy: Double, size: CGSize) -> some View {
        Button {
            mask.nudge(zone, dx: dx, dy: dy, resize: resizing, in: size)
        } label: {
            Image(systemName: icon).font(.system(size: 13, weight: .semibold))
                .frame(width: 30, height: 26)
                .background(RoundedRectangle(cornerRadius: 6).fill(Color.white.opacity(0.15)))
        }
        .buttonStyle(.plain)
        .buttonRepeatBehavior(.enabled)
    }

    // MARK: Helligkeit

    private var currentScreen: UIScreen? {
        (UIApplication.shared.connectedScenes.first as? UIWindowScene)?.screen
    }

    private func setBrightness(_ value: Double) {
        currentScreen?.brightness = value
    }
}
