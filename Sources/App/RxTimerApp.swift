import SwiftUI

@main
struct RxTimerApp: App {
    @Environment(\.scenePhase) private var scenePhase
    @StateObject private var persistenceController = PersistenceController.shared

    init() {
        // Configure app appearance
        configureAppearance()
    }

    var body: some Scene {
        WindowGroup {
            if persistenceController.storeUnavailable {
                ScrollView {
                    VStack(spacing: 20) {
                        Text("Can’t open workout history")
                            .font(.title2.bold())
                            .accessibilityAddTraits(.isHeader)
                        Text("RxTimer couldn’t open its saved data. Check your available storage and try again. If this continues, keep the app installed to protect your data.")
                        Button("Try Again", action: persistenceController.retryLoadingHistory)
                            .buttonStyle(.borderedProminent)
                            .controlSize(.large)
                    }
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 480)
                    .padding(32)
                    .frame(maxWidth: .infinity)
                }
                .preferredColorScheme(.dark)
            } else {
                MainContainerView()
                    .environment(\.managedObjectContext, persistenceController.container.viewContext)
                    .task(id: scenePhase) {
                        guard scenePhase == .active else { return }
                        while !Task.isCancelled {
                            persistenceController.retryPendingWorkouts()
                            do {
                                try await Task.sleep(nanoseconds: 15_000_000_000)
                            } catch {
                                return
                            }
                        }
                    }
            }
        }
    }

    private func configureAppearance() {
        // Customize navigation bar appearance for dark mode
        let appearance = UINavigationBarAppearance()
        appearance.configureWithOpaqueBackground()
        appearance.backgroundColor = UIColor(red: 0.078, green: 0.078, blue: 0.078, alpha: 1.0)
        appearance.titleTextAttributes = [.foregroundColor: UIColor.white]
        appearance.largeTitleTextAttributes = [.foregroundColor: UIColor.white]

        UINavigationBar.appearance().standardAppearance = appearance
        UINavigationBar.appearance().scrollEdgeAppearance = appearance
        UINavigationBar.appearance().compactAppearance = appearance

        // Customize tab bar appearance
        let tabBarAppearance = UITabBarAppearance()
        tabBarAppearance.configureWithOpaqueBackground()
        tabBarAppearance.backgroundColor = UIColor(red: 0.078, green: 0.078, blue: 0.078, alpha: 1.0)

        UITabBar.appearance().standardAppearance = tabBarAppearance
        UITabBar.appearance().scrollEdgeAppearance = tabBarAppearance
    }


}
