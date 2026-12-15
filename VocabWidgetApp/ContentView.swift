import SwiftUI

struct ContentView: View {
    @EnvironmentObject private var store: VocabStore
    @State private var selectedTab: Int = 0

    var body: some View {
        ZStack(alignment: .top) {
            TabView(selection: $selectedTab) {
                VocabListView(onOpenImport: { selectedTab = 1 })
                    .tabItem {
                        Label("Từ vựng", systemImage: "books.vertical.fill")
                    }
                    .tag(0)

                ImportVocabView()
                    .tabItem {
                        Label("Nhập từ", systemImage: "plus.circle.fill")
                    }
                    .tag(1)

                OnlineCEFRView()
                    .tabItem {
                        Label("Kho B1–C2", systemImage: "globe")
                    }
                    .tag(2)

                SettingsView()
                    .tabItem {
                        Label("Widget", systemImage: "rectangle.grid.2x2.fill")
                    }
                    .tag(3)
            }
            .tint(Color(red: 0.96, green: 0.76, blue: 0.22))

            if let toast = store.toastMessage {
                Text(toast)
                    .font(.subheadline.weight(.semibold))
                    .foregroundColor(.white)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                    .background(.ultraThinMaterial, in: Capsule())
                    .background(Color.black.opacity(0.75), in: Capsule())
                    .shadow(color: .black.opacity(0.25), radius: 10, y: 4)
                    .padding(.top, 10)
                    .transition(.move(edge: .top).combined(with: .opacity))
                    .zIndex(99)
            }
        }
    }
}
