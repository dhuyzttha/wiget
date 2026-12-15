import SwiftUI

struct ContentView: View {
    @EnvironmentObject private var store: VocabStore
    @State private var selectedTab: Int = 0

    var body: some View {
        ZStack(alignment: .top) {
            TabView(selection: $selectedTab) {
                VocabListView(onOpenAdd: { selectedTab = 1 })
                    .tabItem {
                        Label("Từ vựng", systemImage: "books.vertical")
                    }
                    .tag(0)

                AddVocabView()
                    .tabItem {
                        Label("Thêm từ", systemImage: "plus.circle")
                    }
                    .tag(1)

                SettingsView()
                    .tabItem {
                        Label("Widget", systemImage: "rectangle.grid.2x2")
                    }
                    .tag(2)
            }
            .tint(Color(red: 0.94, green: 0.72, blue: 0.18))

            if let toast = store.toastMessage {
                Text(toast)
                    .font(.footnote.weight(.semibold))
                    .foregroundColor(.white)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                    .background(Color.black.opacity(0.82), in: Capsule())
                    .shadow(color: .black.opacity(0.2), radius: 8, y: 4)
                    .padding(.top, 8)
                    .transition(.move(edge: .top).combined(with: .opacity))
                    .zIndex(99)
            }
        }
    }
}
