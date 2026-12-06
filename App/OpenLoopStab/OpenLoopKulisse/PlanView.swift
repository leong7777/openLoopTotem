import SwiftUI

// Planen (Handy in der Hand): was nehme ich mir heute vor?
// Sieben Zeilen, so viele wie Plätze am Stab. Die Grenze ist sichtbar, ohne Zähler.
struct PlanView: View {
    @EnvironmentObject var store: StabStore
    @EnvironmentObject var box: BoxConnection

    private struct EditTarget: Identifiable {
        let id = UUID()
        let task: STask?
    }

    @State private var editing: EditTarget?
    @State private var showBox = false
    @State private var showDayEnd = false
    @State private var showSettings = false
    @State private var openDayEndAfterBox = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 28) {
                    header
                    slots
                    if !store.doneToday.isEmpty { doneList }
                }
                .padding(.horizontal, 20)
                .padding(.top, 8)
                .padding(.bottom, 24)
            }
            .background(Theme.background)
            .safeAreaInset(edge: .bottom) { bottomBar }
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { showSettings = true } label: {
                        Image(systemName: "gearshape")
                    }
                    .accessibilityLabel("Einstellungen")
                }
            }
            .sheet(item: $editing) { target in
                TaskEditor(original: target.task)
                    .environmentObject(store)
            }
            .sheet(isPresented: $showDayEnd) {
                DayEndView().environmentObject(store)
            }
            .sheet(isPresented: $showSettings) {
                SettingsView()
                    .environmentObject(store)
                    .environmentObject(box)
            }
            .fullScreenCover(isPresented: $showBox, onDismiss: {
                if openDayEndAfterBox {
                    openDayEndAfterBox = false
                    showDayEnd = true
                }
            }) {
                BoxFlowView(onDayEnd: {
                    openDayEndAfterBox = true
                    showBox = false
                })
                .environmentObject(store)
                .environmentObject(box)
            }
        }
    }

    // MARK: Kopf

    private var header: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Heute")
                .font(Theme.font(34, .bold, relativeTo: .largeTitle))
                .foregroundStyle(Theme.ink)
            Text(Date.now.formatted(.dateTime.weekday(.wide).day().month(.wide)))
                .font(Theme.font(17, .regular))
                .foregroundStyle(Theme.secondary)
            HStack(spacing: 6) {
                Circle().fill(box.isConnected ? Theme.accent : Theme.line).frame(width: 7, height: 7)
                Text(box.isConnected ? "Box verbunden" : box.status)
                    .font(Theme.font(13, .regular, relativeTo: .footnote))
                    .foregroundStyle(Theme.secondary)
            }
            .padding(.top, 2)
        }
        .padding(.top, 4)
    }

    // MARK: Sieben Plätze

    private var slots: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Was nimmst du dir vor?")
                .font(Theme.font(15, .medium, relativeTo: .subheadline))
                .foregroundStyle(Theme.secondary)
            VStack(spacing: 0) {
                ForEach(0..<StabStore.maxTasks, id: \.self) { i in
                    if i < store.tasks.count {
                        taskRow(store.tasks[i])
                    } else if i == store.tasks.count {
                        addRow
                    } else {
                        emptyRow
                    }
                    if i < StabStore.maxTasks - 1 {
                        Rectangle().fill(Theme.line).frame(height: 1).padding(.leading, 16)
                    }
                }
            }
            .background(RoundedRectangle(cornerRadius: 16).fill(Theme.surface))
        }
    }

    private func taskRow(_ t: STask) -> some View {
        Button { editing = EditTarget(task: t) } label: {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(t.title)
                        .font(Theme.font(17, .medium))
                        .foregroundStyle(Theme.ink)
                        .multilineTextAlignment(.leading)
                    Text(subline(t))
                        .font(Theme.font(13, .regular, relativeTo: .footnote))
                        .foregroundStyle(Theme.secondary)
                }
                Spacer(minLength: 8)
                Image(systemName: "chevron.right")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Theme.line)
            }
            .padding(.horizontal, 16)
            .frame(minHeight: 58)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityHint("Bearbeiten")
    }

    private var addRow: some View {
        Button { editing = EditTarget(task: nil) } label: {
            HStack(spacing: 10) {
                Image(systemName: "plus")
                    .font(.system(size: 15, weight: .semibold))
                Text("Aufgabe hinzufügen")
                    .font(Theme.font(17, .medium))
                Spacer()
            }
            .foregroundStyle(Theme.accent)
            .padding(.horizontal, 16)
            .frame(minHeight: 58)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private var emptyRow: some View {
        HStack {
            Rectangle().fill(Theme.line).frame(width: 28, height: 1.5)
            Spacer()
        }
        .padding(.horizontal, 16)
        .frame(minHeight: 58)
        .accessibilityHidden(true)
    }

    private func subline(_ t: STask) -> String {
        var parts: [String] = []
        if !t.category.isEmpty { parts.append(t.category) }
        switch (t.element, t.place) {
        case (nil, _): parts.append("wartet auf ein Element")
        case (_?, .some(StabStore.jetzt)): parts.append("im Jetzt-Platz")
        case (_?, _?): parts.append("am Stab")
        case (_?, nil): parts.append("Element nicht am Stab")
        }
        return parts.joined(separator: " · ")
    }

    // MARK: Heute geschafft

    private var doneList: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Heute geschafft")
                .font(Theme.font(15, .medium, relativeTo: .subheadline))
                .foregroundStyle(Theme.secondary)
            VStack(alignment: .leading, spacing: 8) {
                ForEach(store.doneToday) { t in
                    HStack(spacing: 10) {
                        Image(systemName: "checkmark")
                            .font(.system(size: 12, weight: .bold))
                            .foregroundStyle(Theme.secondary)
                        Text(t.title)
                            .font(Theme.font(16))
                            .foregroundStyle(Theme.secondary)
                    }
                }
            }
        }
    }

    // MARK: Unten

    private var bottomBar: some View {
        VStack(spacing: 10) {
            Button("In die Box") { showBox = true }
                .buttonStyle(PrimaryButtonStyle())
                .disabled(store.tasks.isEmpty && !store.lightOn)
            if !store.doneToday.isEmpty || !store.tasks.isEmpty {
                Button("Feierabend") { showDayEnd = true }
                    .buttonStyle(SecondaryButtonStyle())
            }
        }
        .padding(.horizontal, 20)
        .padding(.top, 10)
        .padding(.bottom, 8)
        .background(Theme.background)
    }
}

// MARK: - Aufgabe anlegen / bearbeiten

struct TaskEditor: View {
    @EnvironmentObject var store: StabStore
    @Environment(\.dismiss) private var dismiss

    let original: STask?
    @State private var title = ""
    @State private var category = ""
    @State private var note = ""
    @State private var confirmDelete = false
    @FocusState private var titleFocused: Bool

    private var isNew: Bool { original == nil }
    private var canSave: Bool { !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("z. B. Kapitel 3 gliedern", text: $title)
                        .focused($titleFocused)
                        .submitLabel(.done)
                        .onSubmit { if canSave { save() } }
                } header: {
                    Text("Titel")
                }
                Section {
                    TextField("z. B. Uni", text: $category)
                } header: {
                    Text("Kategorie (optional)")
                }
                Section {
                    TextField("Was gehört dazu?", text: $note, axis: .vertical)
                        .lineLimit(3...6)
                } header: {
                    Text("Beschreibung (optional)")
                } footer: {
                    Text("Kategorie und Beschreibung erscheinen nur im Jetzt-Platz.")
                }
                if !isNew {
                    Section {
                        Button("Aufgabe löschen", role: .destructive) { confirmDelete = true }
                    }
                }
            }
            .font(Theme.font(17))
            .scrollContentBackground(.hidden)
            .background(Theme.background)
            .navigationTitle(isNew ? "Neue Aufgabe" : "Aufgabe")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Abbrechen") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(isNew ? "Hinzufügen" : "Sichern") { save() }
                        .disabled(!canSave)
                }
            }
            .confirmationDialog("Aufgabe löschen?", isPresented: $confirmDelete, titleVisibility: .visible) {
                Button("Löschen", role: .destructive) {
                    if let o = original { store.delete(o.id) }
                    dismiss()
                }
            } message: {
                if let o = original, store.isOnStab(o) {
                    Text("Ihr Element wird frei. Leg es danach in den Speicher.")
                } else {
                    Text("Die Aufgabe verschwindet aus dem Plan.")
                }
            }
            .onAppear {
                if let o = original {
                    title = o.title; category = o.category; note = o.note
                } else {
                    titleFocused = true
                }
            }
        }
    }

    private func save() {
        if let o = original {
            store.update(o.id, title: title, note: note, category: category)
        } else {
            store.add(title: title, note: note, category: category)
        }
        dismiss()
    }
}
