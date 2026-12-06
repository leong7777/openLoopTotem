import SwiftUI

// Erster Start: das Prinzip in drei Schritten, dann die Box verbinden.
// Keine Anmeldung. Die Maske muss nicht ausgerichtet werden, die Lage ist fest in der App.
struct OnboardingView: View {
    @EnvironmentObject var box: BoxConnection
    var onDone: () -> Void

    @State private var page = 0

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if page == 0 { principle } else { connect }
            Spacer(minLength: 16)
            bottom
        }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(Theme.background)
        .animation(.easeInOut(duration: 0.3), value: page)
    }

    // MARK: Seite 1: Prinzip

    private var principle: some View {
        VStack(alignment: .leading, spacing: 28) {
            VStack(alignment: .leading, spacing: 8) {
                Text("Open Loop Totem")
                    .font(Theme.font(34, .bold, relativeTo: .largeTitle))
                    .foregroundStyle(Theme.ink)
                Text("Dein Tag, sichtbar am Stab.")
                    .font(Theme.font(19))
                    .foregroundStyle(Theme.secondary)
            }
            .padding(.top, 40)

            VStack(alignment: .leading, spacing: 22) {
                step(1, "Planen",
                     "Leg am Handy fest, was du dir heute vornimmst. Höchstens sieben Aufgaben, so viele wie Plätze am Stab.")
                step(2, "Aufstecken",
                     "Steck das Handy in die Box. Für jede Aufgabe steckst du ein Element an einen Platz.")
                step(3, "Arbeiten",
                     "Das Element, an dem du arbeitest, kommt in den Jetzt-Platz. Fertig: Haken drücken, Element in den Speicher.")
            }
        }
    }

    private func step(_ n: Int, _ title: String, _ text: String) -> some View {
        HStack(alignment: .top, spacing: 16) {
            Text("\(n)")
                .font(Theme.font(15, .semibold))
                .foregroundStyle(Theme.onAccent)
                .frame(width: 28, height: 28)
                .background(Circle().fill(Theme.ink))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(Theme.font(19, .semibold)).foregroundStyle(Theme.ink)
                Text(text).font(Theme.font(16)).foregroundStyle(Theme.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .accessibilityElement(children: .combine)
    }

    // MARK: Seite 2: Box verbinden

    private var connect: some View {
        VStack(alignment: .leading, spacing: 20) {
            Text("Box verbinden")
                .font(Theme.font(34, .bold, relativeTo: .largeTitle))
                .foregroundStyle(Theme.ink)
                .padding(.top, 40)
            Text("Schalte die Box ein und leg das Handy daneben. Die App findet sie über Bluetooth und merkt sich deine Box.")
                .font(Theme.font(17))
                .foregroundStyle(Theme.secondary)
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 10) {
                if box.isConnected {
                    Image(systemName: "checkmark.circle.fill").foregroundStyle(Theme.accent)
                } else {
                    ProgressView()
                }
                Text(box.status).font(Theme.font(17, .medium)).foregroundStyle(Theme.ink)
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 14).fill(Theme.surface))
        }
    }

    // MARK: Unten

    private var bottom: some View {
        VStack(spacing: 10) {
            if page == 0 {
                Button("Weiter") { page = 1 }.buttonStyle(PrimaryButtonStyle())
            } else if box.isConnected {
                Button("Los geht's") { onDone() }.buttonStyle(PrimaryButtonStyle())
            } else {
                Button("Später verbinden") { onDone() }.buttonStyle(SecondaryButtonStyle())
            }
        }
    }
}

// MARK: - In die Box: erst die Einsteck-Erklärung, dann die Box-Ansicht

struct BoxFlowView: View {
    @EnvironmentObject var store: StabStore
    @EnvironmentObject var box: BoxConnection
    @Environment(\.dismiss) private var dismiss
    var onDayEnd: (() -> Void)? = nil
    @State private var showGuide = true

    var body: some View {
        if showGuide {
            InsertGuideView(onContinue: { showGuide = false }, onCancel: { dismiss() })
        } else {
            StabView(onDayEnd: onDayEnd)
        }
    }
}

// PLATZHALTER: Hier kommt die Animation hin, die zeigt, wie das Handy in die Box gesteckt wird.
// Sobald das finale Produkt steht, nur den Bereich „illustration“ austauschen
// (z. B. Video mit AVPlayer, Lottie oder eine SwiftUI-Animation). Texte und Ablauf bleiben.
struct InsertGuideView: View {
    var onContinue: () -> Void
    var onCancel: () -> Void
    @State private var down = false

    var body: some View {
        VStack(spacing: 28) {
            HStack {
                Button("Zurück", action: onCancel)
                    .font(Theme.font(17))
                    .foregroundStyle(Theme.ink)
                Spacer()
            }
            Spacer(minLength: 0)
            illustration
            VStack(spacing: 10) {
                Text("Steck das Handy in die Box")
                    .font(Theme.font(26, .bold, relativeTo: .title))
                    .foregroundStyle(Theme.ink)
                    .multilineTextAlignment(.center)
                Text("Bildschirm nach vorn, bis es im Sockel sitzt. Danach führt dich die Box durch das Aufstecken. Zurück zur Planung: lang auf das obere Fenster drücken.")
                    .font(Theme.font(17))
                    .foregroundStyle(Theme.secondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
            Button("Box-Ansicht starten", action: onContinue)
                .buttonStyle(PrimaryButtonStyle())
        }
        .padding(24)
        .background(Theme.background)
        .onAppear {
            withAnimation(.easeInOut(duration: 1.4).repeatForever(autoreverses: true)) { down = true }
        }
    }

    // Platzhalter-Grafik: Handy gleitet in eine Box
    private var illustration: some View {
        ZStack(alignment: .bottom) {
            RoundedRectangle(cornerRadius: 22)
                .stroke(Theme.ink, lineWidth: 2.5)
                .frame(width: 92, height: 180)
                .background(RoundedRectangle(cornerRadius: 22).fill(Theme.surface))
                .offset(y: down ? 10 : -50)
            RoundedRectangle(cornerRadius: 10)
                .fill(Theme.ink)
                .frame(width: 170, height: 90)
        }
        .frame(height: 260, alignment: .bottom)
        .clipped()
        .accessibilityHidden(true)
    }
}
