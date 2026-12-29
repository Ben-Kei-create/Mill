import SwiftUI
import SwiftData

@main
struct MillApp: App {
    @State private var container: ModelContainer?
    @State private var attemptedLoad = false

    var body: some Scene {
        WindowGroup {
            Group {
                if let container {
                    ContentView().modelContainer(container)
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
            let config = ModelConfiguration(isStoredInMemoryOnly: temporary)
            container = try ModelContainer(for: Word.self, configurations: config)
        } catch {
            container = nil
        }
        attemptedLoad = true
    }
}
