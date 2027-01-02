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
                    #if DEBUG
                    if ProcessInfo.processInfo.arguments.contains("--ui-testing") &&
                        ProcessInfo.processInfo.arguments.contains("--max-text") {
                        ContentView().modelContainer(container).environmentObject(reminderDelegate)
                            .environment(\.dynamicTypeSize, .accessibility5)
                    } else {
                        ContentView().modelContainer(container).environmentObject(reminderDelegate)
                    }
                    #else
                    ContentView().modelContainer(container).environmentObject(reminderDelegate)
                    #endif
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
            #if DEBUG
            if temporary && ProcessInfo.processInfo.arguments.contains("--large-fixture") {
                let context = loaded.mainContext
                if let deck = try context.fetch(FetchDescriptor<Deck>()).first {
                    for i in 0..<1_000 {
                        let word = Word(question: "Fixture \(i)", answer: "Answer \(i)", deckID: deck.id, sortOrder: i)
                        // Stable synthetic identities for row-specific UI assertions.
                        word.stableID = UUID(uuidString: String(format: "00000000-0000-4000-8000-%012d", i))
                        context.insert(word)
                    }
                    try context.save()
                }
            }
            if temporary && ProcessInfo.processInfo.arguments.contains("--recall-details-fixture") {
                let context = loaded.mainContext
                if let deck = try context.fetch(FetchDescriptor<Deck>()).first {
                    context.insert(Word(question: "Front fixture", answer: "Back fixture",
                                        deckID: deck.id, sortOrder: 0,
                                        reading: "Reading fixture", example: "Example fixture"))
                    try context.save()
                }
            }
            if temporary && ProcessInfo.processInfo.arguments.contains("--reminder-fixture") {
                let context = loaded.mainContext
                let target = Deck(name: "Target fixture deck")
                let other = Deck(name: "Other fixture deck")
                context.insert(target)
                context.insert(other)
                context.insert(Word(question: "Target question", answer: "Target answer", deckID: target.id, sortOrder: 0))
                context.insert(Word(question: "Other question", answer: "Other answer", deckID: other.id, sortOrder: 0))
                let trashed = Word(question: "Trashed question", answer: "Trashed answer", deckID: target.id, sortOrder: 1)
                trashed.deletedAt = Date()
                context.insert(trashed)
                try context.save()
                // Inject the same route consumed by the real notification delegate.
                // No OS permission, delivered notification, or real store is used.
                reminderDelegate.pendingRoute = ProcessInfo.processInfo.arguments.contains("--missing-reminder")
                    ? UUID().uuidString : target.id.uuidString
            }
            if temporary && ProcessInfo.processInfo.arguments.contains("--backup-fixture") {
                let context = loaded.mainContext
                if let original = try context.fetch(FetchDescriptor<Deck>()).first {
                    original.name = "Original restore fixture"
                    let conflict = Deck(name: "Conflicting restore fixture")
                    context.insert(conflict)
                    let conflictingCard = Word(question: "Original question", answer: "Keep original answer",
                                               deckID: original.id, sortOrder: 0)
                    conflictingCard.stableID = UUID(uuidString: "00000000-0000-4000-8000-000000009001")
                    context.insert(conflictingCard)
                    let identicalCard = Word(question: "Identical question", answer: "Identical answer",
                                             deckID: original.id, sortOrder: 1)
                    context.insert(identicalCard)
                    try context.save()
                }
            }
            if temporary && ProcessInfo.processInfo.arguments.contains("--max-text") {
                let context = loaded.mainContext
                if let deck = try context.fetch(FetchDescriptor<Deck>()).first {
                    context.insert(Word(question: "Long question: " + String(repeating: "Read each word carefully. ", count: 5),
                                        answer: "Long answer: " + String(repeating: "Recall the meaning carefully. ", count: 5),
                                        deckID: deck.id, sortOrder: 0))
                    try context.save()
                }
            }
            #endif
            container = loaded
        } catch {
            container = nil
        }
        attemptedLoad = true
    }
}
