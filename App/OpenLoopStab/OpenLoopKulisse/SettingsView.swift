import SwiftUI
import UIKit

// Einstellungen. Der Bereich „Entwicklung“ ist versteckt:
// fünfmal auf die Versionszeile tippen blendet ihn ein.
struct SettingsView: View {
    @EnvironmentObject var store: StabStore
    @EnvironmentObject var box: BoxConnection
    @Environment(\.dismiss) private var dismiss

    @AppStorage("st.brightness") private var brightness = 0.35
    @AppStorage("olt.dev") private var devMode = false
    @AppStorage("olt.onboarded") private var onboarded = true
    @State private var versionTaps = 0
    @State private var confirmForget = false
    @State private var confirmResetAll = false
    @State private var copied = false

    private var version: String {
        let v = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0"
        let b = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "1"
        return "\(v) (\(b))"
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    HStack(spacing: 8) {
                        Circle().fill(box.isConnected ? Theme.accent : Theme.line).frame(width: 8, height: 8)
                        Text(box.status)
                    }
                    if box.hasKnownBox {
                        Button("Andere Box koppeln") { confirmForget = true }
                    }
                } header: {
                    Text("Box")
                } footer: {
                    Text("Die App verbindet sich nur mit deiner Box. Zum Wechseln die Kopplung lösen, dann die neue Box einschalten.")
                }

                Section {
                    HStack(spacing: 10) {
                        Image(systemName: "sun.min").foregroundStyle(Theme.secondary)
                        Slider(value: $brightness, in: 0.05...1.0)
                        Image(systemName: "sun.max").foregroundStyle(Theme.secondary)
                    }
                } header: {
                    Text("Helligkeit in der Box")
                }

                Section {
                    Button("Einführung ansehen") {
                        onboarded = false
                        dismiss()
                    }
                    HStack {
                        Text("Version")
                        Spacer()
                        Text(version).foregroundStyle(Theme.secondary)
                    }
                    .contentShape(Rectangle())
                    .onTapGesture {
                        versionTaps += 1
                        if versionTaps >= 5 { devMode = true; versionTaps = 0 }
                    }
                } header: {
                    Text("Open Loop Totem")
                } footer: {
                    Text("Bachelorprojekt Interaktive Medien, Technische Hochschule Augsburg. Alle Daten bleiben auf diesem Gerät.")
                }

                if devMode { developerSection }
            }
            .font(Theme.font(17))
            .scrollContentBackground(.hidden)
            .background(Theme.background)
            .navigationTitle("Einstellungen")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Fertig") { dismiss() }
                }
            }
            .confirmationDialog("Kopplung lösen?", isPresented: $confirmForget, titleVisibility: .visible) {
                Button("Lösen", role: .destructive) { box.forget() }
            } message: {
                Text("Die App sucht danach die nächste eingeschaltete Box.")
            }
            .confirmationDialog("Alles löschen?", isPresented: $confirmResetAll, titleVisibility: .visible) {
                Button("Alles löschen", role: .destructive) { store.resetAll() }
            } message: {
                Text("Aufgaben, Rückblick und Zuordnungen werden gelöscht.")
            }
        }
    }

    // MARK: Entwicklung (für Tests mit dem Prototyp)

    private var developerSection: some View {
        Section {
            Toggle("Testmodus (Plätze antippen)", isOn: $store.testMode)
            if store.testMode {
                Button("Test-Plätze leeren") { store.resetTest() }
            }
            LabeledContent("Stab P1…P7, Jetzt") {
                Text(store.stabLine).font(.caption.monospaced())
            }
            Button(copied ? "Kopiert" : "Maskenlage als Code kopieren") {
                UIPasteboard.general.string = MaskLayout.load().swiftCode
                copied = true
            }
            Button("Alles löschen", role: .destructive) { confirmResetAll = true }
            Button("Entwicklung ausblenden") { devMode = false }
        } header: {
            Text("Entwicklung")
        } footer: {
            Text("Ausrichten der Maske: in der Box lang auf das obere Fenster drücken. Der kopierte Code wird in MaskLayout.swift als Startwert eingetragen.")
        }
    }
}
