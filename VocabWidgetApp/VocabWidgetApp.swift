import AppIntents
import SwiftUI

@main
struct VocabWidgetApp: App {
    @StateObject private var store = VocabStore()
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(store)
                .onOpenURL { url in
                    store.handleURL(url)
                }
                .onChange(of: scenePhase) { newPhase in
                    if newPhase == .active {
                        store.handleAppBecameActive()
                    }
                }
        }
    }
}

@available(iOS 17.0, *)
struct VocabAppShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: NextVocabIntent(),
            phrases: [
                "Đổi từ vựng trong \(.applicationName)",
                "Từ tiếp theo trong \(.applicationName)"
            ],
            shortTitle: "Đổi từ vựng",
            systemImageName: "arrow.triangle.2.circlepath"
        )
    }
}
