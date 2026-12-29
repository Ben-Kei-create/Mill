import SwiftUI
import SwiftData
import MillCore

struct ContentView: View {
    @Query(sort: \.createdAt, order: .reverse) private var words: [Word]
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var session = CardSession<PersistentIdentifier>()
    @State private var isShowingSettings = false

    private var ids: [PersistentIdentifier] { words.map(\.persistentModelID) }
    private var currentWord: Word? {
        words.first { $0.persistentModelID == session.currentID }
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 24) {
                if let word = currentWord {
                    Text("\((ids.firstIndex(of: word.persistentModelID) ?? 0) + 1) / \(words.count)")
                        .font(.subheadline.monospacedDigit())
                        .foregroundStyle(.secondary)
                    studyCard(word)
                    if session.isAnswerVisible {
                        Button("次のカード") {
                            animate { _ = session.advance(from: word.persistentModelID, in: ids) }
                        }
                        .accessibilityIdentifier("nextCard")
                        .buttonStyle(.borderedProminent)
                        .controlSize(.large)
                    } else {
                        Button("答えを見る") {
                            animate { _ = session.reveal(id: word.persistentModelID) }
                        }
                        .accessibilityIdentifier("revealAnswer")
                        .buttonStyle(.borderedProminent)
                        .controlSize(.large)
                    }
                } else {
                    ContentUnavailableView {
                        Label("カードがありません", systemImage: "rectangle.on.rectangle")
                    } description: {
                        Text("質問と答えを登録して学習を始めましょう。")
                    } actions: {
                        Button("単語を追加") { isShowingSettings = true }
                            .buttonStyle(.borderedProminent)
                            .accessibilityIdentifier("addFirstCard")
                    }
                }
            }
            .padding()
            .frame(maxWidth: 640)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color(uiColor: .systemGroupedBackground))
            .navigationTitle("Mill")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        isShowingSettings = true
                    } label: {
                        Label("単語管理", systemImage: "list.bullet.rectangle")
                    }
                    .accessibilityIdentifier("manageCards")
                }
            }
            .sheet(isPresented: $isShowingSettings) { SettingsView() }
            .onChange(of: ids, initial: true) { _, newIDs in
                session.reconcile(with: newIDs)
            }
        }
    }

    private func studyCard(_ word: Word) -> some View {
        ScrollView {
            VStack(spacing: 24) {
                Text("問題")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                Text(word.question)
                    .font(.title.weight(.semibold))
                    .multilineTextAlignment(.center)
                    .accessibilityIdentifier("cardQuestion")
                if session.isAnswerVisible {
                    Divider()
                    Text("答え").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                    Text(word.answer)
                        .font(.title2)
                        .multilineTextAlignment(.center)
                        .accessibilityIdentifier("cardAnswer")
                }
            }
            .frame(maxWidth: .infinity)
            .padding(28)
        }
        .frame(maxHeight: .infinity)
        .background(.background, in: RoundedRectangle(cornerRadius: 24))
        .shadow(color: .primary.opacity(0.07), radius: 12, y: 4)
    }

    private func animate(_ updates: () -> Void) {
        if reduceMotion { updates() }
        else { withAnimation(.easeInOut(duration: 0.2), updates) }
    }
}

#Preview {
    ContentView()
        .modelContainer(for: Word.self, inMemory: true)
}
