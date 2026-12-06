import SwiftUI

// Feierabend (Handy in der Hand): kurzer Rückblick beim Namen, ohne Zahl.
// Ist noch etwas offen, entscheidest du: am Stab lassen oder den Plan zurücksetzen.
struct DayEndView: View {
    @EnvironmentObject var store: StabStore
    @Environment(\.dismiss) private var dismiss
    @State private var confirmReset = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 28) {
                    Text("Feierabend")
                        .font(Theme.font(34, .bold, relativeTo: .largeTitle))
                        .foregroundStyle(Theme.ink)

                    section("Heute geschafft") {
                        if store.doneToday.isEmpty {
                            Text("Heute ist nichts abgehakt.")
                                .font(Theme.font(17)).foregroundStyle(Theme.secondary)
                        } else {
                            ForEach(store.doneToday) { t in
                                HStack(alignment: .firstTextBaseline, spacing: 10) {
                                    Image(systemName: "checkmark")
                                        .font(.system(size: 13, weight: .bold))
                                        .foregroundStyle(Theme.accent)
                                    Text(t.title).font(Theme.font(17)).foregroundStyle(Theme.ink)
                                }
                            }
                        }
                    }

                    if !store.tasks.isEmpty {
                        section("Noch offen") {
                            ForEach(store.tasks) { t in
                                Text(t.title).font(Theme.font(17)).foregroundStyle(Theme.ink)
                            }
                        }
                        VStack(alignment: .leading, spacing: 18) {
                            choice(title: "Am Stab lassen",
                                   text: "Die Aufgaben bleiben ihren Elementen zugeordnet und sind morgen wieder da.",
                                   primary: true) {
                                store.endDay(keepOpen: true)
                                dismiss()
                            }
                            choice(title: "Plan zurücksetzen",
                                   text: "Alle Aufgaben werden gelöscht, die Elemente sind frei. Morgen planst du neu.",
                                   primary: false) {
                                confirmReset = true
                            }
                        }
                    }
                }
                .padding(20)
            }
            .background(Theme.background)
            .safeAreaInset(edge: .bottom) {
                if store.tasks.isEmpty {
                    Button("Tag abschließen") {
                        store.endDay(keepOpen: true)
                        dismiss()
                    }
                    .buttonStyle(PrimaryButtonStyle())
                    .padding(.horizontal, 20)
                    .padding(.bottom, 8)
                }
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Zurück") { dismiss() }
                }
            }
            .confirmationDialog("Plan zurücksetzen?", isPresented: $confirmReset, titleVisibility: .visible) {
                Button("Zurücksetzen", role: .destructive) {
                    store.endDay(keepOpen: false)
                    dismiss()
                }
            } message: {
                Text("Die offenen Aufgaben werden gelöscht. Nimm die Elemente danach vom Stab und leg sie in den Speicher.")
            }
        }
    }

    private func section<Content: View>(_ title: String, @ViewBuilder _ content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title)
                .font(Theme.font(15, .medium, relativeTo: .subheadline))
                .foregroundStyle(Theme.secondary)
            VStack(alignment: .leading, spacing: 8) { content() }
        }
    }

    private func choice(title: String, text: String, primary: Bool, action: @escaping () -> Void) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            if primary {
                Button(title, action: action).buttonStyle(PrimaryButtonStyle())
            } else {
                Button(title, action: action).buttonStyle(SecondaryButtonStyle())
            }
            Text(text)
                .font(Theme.font(14, .regular, relativeTo: .footnote))
                .foregroundStyle(Theme.secondary)
        }
    }
}
