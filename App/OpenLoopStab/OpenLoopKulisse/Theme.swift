import SwiftUI
import UIKit
import CoreText

// Gestaltung an einer Stelle. Farben sind vorläufig (neutral, eine Signalfarbe)
// und werden angepasst, sobald der finale Look des Produkts steht.
enum Theme {
    // App (Handy in der Hand)
    static let background = Color(white: 0.965)
    static let surface = Color.white
    static let ink = Color(white: 0.07)
    static let secondary = Color(white: 0.42)
    static let line = Color(white: 0.86)
    static let accent = Color(red: 1.0, green: 0.36, blue: 0.08)      // Signalfarbe
    static let onAccent = Color.white

    // Box (Display hinter der Maske)
    static let display = Color.black
    static let displayInk = Color.white
    static let displayAccent = Color(red: 1.0, green: 0.45, blue: 0.15)
    static let light = Color(red: 1.0, green: 0.62, blue: 0.30)       // Licht am Speicher

    // MARK: Schrift: Instrument Sans, wenn eingebunden, sonst Systemschrift

    // Für Texte in der App: wächst mit der Textgröße aus den iOS-Einstellungen
    static func font(_ size: CGFloat, _ weight: Font.Weight = .regular,
                     relativeTo style: Font.TextStyle = .body) -> Font {
        if let name = FontLoader.name(for: weight) {
            return .custom(name, size: size, relativeTo: style)
        }
        return .system(size: size, weight: weight)
    }

    // Für die Box: feste Größe, weil die Fenster der Maske fest sind
    static func fixed(_ size: CGFloat, _ weight: Font.Weight = .regular) -> Font {
        if let name = FontLoader.name(for: weight) {
            return .custom(name, fixedSize: size)
        }
        return .system(size: size, weight: weight)
    }
}

// Lädt alle Schriftdateien (.ttf/.otf), die im App-Ordner liegen, ohne Eintrag in der Info.plist.
// Instrument Sans (Google Fonts, SIL Open Font License): die statischen Dateien
// InstrumentSans-Regular/-Medium/-SemiBold/-Bold.ttf in den Ordner „Fonts“ legen.
enum FontLoader {
    private static var registered = false
    private static var names: [Font.Weight: String] = [:]

    static func registerAll() {
        guard !registered else { return }
        registered = true
        let root = Bundle.main.bundleURL
        if let files = FileManager.default.enumerator(at: root, includingPropertiesForKeys: nil) {
            for case let url as URL in files where ["ttf", "otf"].contains(url.pathExtension.lowercased()) {
                _ = CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
            }
        }
        let candidates: [(Font.Weight, String)] = [
            (.regular, "InstrumentSans-Regular"),
            (.medium, "InstrumentSans-Medium"),
            (.semibold, "InstrumentSans-SemiBold"),
            (.bold, "InstrumentSans-Bold"),
        ]
        for (w, n) in candidates where UIFont(name: n, size: 12) != nil { names[w] = n }
    }

    static func name(for weight: Font.Weight) -> String? {
        if let n = names[weight] { return n }
        // nächstliegender Schnitt
        switch weight {
        case .heavy, .black: return names[.bold] ?? names[.semibold] ?? names[.regular]
        case .bold: return names[.semibold] ?? names[.regular]
        case .semibold: return names[.bold] ?? names[.medium] ?? names[.regular]
        case .medium: return names[.regular]
        default: return names[.regular]
        }
    }
}

// Hauptknopf in der Signalfarbe
struct PrimaryButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(Theme.font(17, .semibold))
            .foregroundStyle(Theme.onAccent)
            .frame(maxWidth: .infinity, minHeight: 54)
            .background(RoundedRectangle(cornerRadius: 14)
                .fill(Theme.accent.opacity(isEnabled ? (configuration.isPressed ? 0.8 : 1) : 0.35)))
    }
}

// Zweiter Knopf, ruhig
struct SecondaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(Theme.font(17, .medium))
            .foregroundStyle(Theme.ink)
            .frame(maxWidth: .infinity, minHeight: 54)
            .background(RoundedRectangle(cornerRadius: 14)
                .stroke(Theme.ink.opacity(configuration.isPressed ? 0.4 : 0.85), lineWidth: 1.5))
    }
}
