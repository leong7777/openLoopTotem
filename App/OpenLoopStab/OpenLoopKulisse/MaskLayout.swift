import SwiftUI

// Lage der Maskenausschnitte auf dem Bildschirm, als Anteile von Breite (x, w) und Höhe (y, h).
// Kreise (Haken, Licht): x/y = linke obere Ecke, w = Durchmesser als Anteil der Breite.
struct NRect: Codable, Equatable {
    var x: Double
    var y: Double
    var w: Double
    var h: Double
}

enum Zone: String, CaseIterable, Identifiable {
    case jetzt = "Jetzt"
    case list = "Liste"
    case check = "Haken"
    case light = "Licht"
    var id: String { rawValue }
    var isCircle: Bool { self == .check || self == .light }
}

struct MaskLayout: Codable, Equatable {
    // Startwerte grob nach dem Pappe-Prototyp (06.12.2026), werden in der Box ausgerichtet
    var jetzt = NRect(x: 0.12, y: 0.13, w: 0.62, h: 0.15)
    var check = NRect(x: 0.12, y: 0.31, w: 0.10, h: 0)
    var list  = NRect(x: 0.46, y: 0.36, w: 0.30, h: 0.46)
    var light = NRect(x: 0.12, y: 0.88, w: 0.06, h: 0)

    private static let key = "olt.mask.v1"

    // Aktuelle Lage als Swift-Code (Einstellungen → Entwicklung → kopieren),
    // um sie oben in dieser Datei als feste Startwerte einzutragen
    var swiftCode: String {
        func r(_ v: NRect) -> String {
            String(format: "NRect(x: %.4f, y: %.4f, w: %.4f, h: %.4f)", v.x, v.y, v.w, v.h)
        }
        return """
        var jetzt = \(r(jetzt))
        var check = \(r(check))
        var list  = \(r(list))
        var light = \(r(light))
        """
    }

    static func load() -> MaskLayout {
        guard let data = UserDefaults.standard.data(forKey: key),
              let m = try? JSONDecoder().decode(MaskLayout.self, from: data) else { return MaskLayout() }
        return m
    }

    func save() {
        if let data = try? JSONEncoder().encode(self) {
            UserDefaults.standard.set(data, forKey: Self.key)
        }
    }

    subscript(zone: Zone) -> NRect {
        get {
            switch zone {
            case .jetzt: return jetzt
            case .list: return list
            case .check: return check
            case .light: return light
            }
        }
        set {
            switch zone {
            case .jetzt: jetzt = newValue
            case .list: list = newValue
            case .check: check = newValue
            case .light: light = newValue
            }
        }
    }

    // Rahmen in Punkten
    func frame(_ zone: Zone, in size: CGSize) -> CGRect {
        let r = self[zone]
        let w = r.w * size.width
        let h = zone.isCircle ? w : r.h * size.height
        return CGRect(x: r.x * size.width, y: r.y * size.height, width: w, height: h)
    }

    // Zeile für Platz p (1 = unten, 7 = oben), gleichmäßig über das Listenfenster verteilt
    func rowFrame(_ p: Int, in size: CGSize) -> CGRect {
        let l = frame(.list, in: size)
        let rowH = l.height / Double(StabStore.places)
        return CGRect(x: l.minX, y: l.maxY - Double(p) * rowH, width: l.width, height: rowH)
    }

    // Verschieben / Größe ändern um Punkte
    mutating func nudge(_ zone: Zone, dx: Double, dy: Double, resize: Bool, in size: CGSize) {
        var r = self[zone]
        let fx = dx / size.width, fy = dy / size.height
        if resize {
            if zone.isCircle {
                r.w = max(0.02, r.w + fx + dy / size.width)
            } else {
                r.w = max(0.05, r.w + fx)
                r.h = max(0.03, r.h + fy)
            }
        } else {
            r.x = min(max(r.x + fx, -0.2), 1.0)
            r.y = min(max(r.y + fy, -0.2), 1.0)
        }
        self[zone] = r
    }
}
