import SwiftUI
import SwiftData

@main
struct MillApp: App {
    @UIApplicationDelegateAdaptor(ReviewReminderDelegate.self) private var reminderDelegate
    @State private var container: ModelContainer?
    @State private var attemptedLoad = false

    var body: some Scene {
        WindowGroup {
            Group {
                if let container {
                    ContentView().modelContainer(container).environmentObject(reminderDelegate)
                } else if !attemptedLoad {
                    ProgressView("カードを読み込んでいます")
                } else {
                    ContentUnavailableView {
                        Label("データを開けません", systemImage: "exclamationmark.triangle")
                    } description: {
                        Text("保存済みデータは削除していません。端末の空き容量などを確認して、もう一度試してください。")
                    } actions: {
                        Button("再試行", action: loadContainer)
                            .buttonStyle(.borderedProminent)
                    }
                }
            }
            .task {
                if !attemptedLoad { loadContainer() }
            }
        }
    }

    @MainActor
    private func loadContainer() {
        do {
            let temporary = ProcessInfo.processInfo.arguments.contains("--ui-testing")
            if temporary {
                UserDefaults.standard.removeObject(forKey: "review.session.v1")
                UserDefaults.standard.removeObject(forKey: "review.direction")
                UserDefaults.standard.removeObject(forKey: "review.newLimit")
            }
            let config = ModelConfiguration(isStoredInMemoryOnly: temporary)
            let loaded = try ModelContainer(for: Word.self, Deck.self, ReviewLog.self, configurations: config)
            try CardStore.prepare(loaded.mainContext)
            container = loaded
        } catch {
            container = nil
        }
        attemptedLoad = true
    }
}
