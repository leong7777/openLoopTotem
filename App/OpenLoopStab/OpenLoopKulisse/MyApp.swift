import SwiftUI

// Open Loop Totem – App zum physischen Tagesplan.
// Die App plant den Tag (Handy in der Hand) und ist danach das Display in der Box.
@main struct MyApp: App {
    @StateObject private var store = StabStore()
    @StateObject private var box = BoxConnection()
    @AppStorage("olt.onboarded") private var onboarded = false
    @Environment(\.scenePhase) private var scenePhase

    init() {
        FontLoader.registerAll()
    }

    var body: some Scene {
        WindowGroup {
            Group {
                if onboarded {
                    PlanView()
                } else {
                    OnboardingView { onboarded = true }
                }
            }
            .environmentObject(store)
            .environmentObject(box)
            .tint(Theme.accent)
            .preferredColorScheme(.light)
            .onAppear {
                box.onStab = { text in store.receive(text) }
            }
            .onChange(of: scenePhase) { _, phase in
                if phase == .active { store.checkNewDay() }
            }
        }
    }
}
