import SwiftUI
import SwiftData
import MillCore

struct ContentView: View {
    @Query(sort: \Word.createdAt, order: .reverse) private var words: [Word]
    @Query(sort: \Deck.createdAt) private var decks: [Deck]
    @State private var selectedDeckID: UUID?
    @State private var selectedTag: String?
    @State private var importantOnly = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.modelContext) private var context
    @EnvironmentObject private var reminderDelegate: ReviewReminderDelegate
    @State private var showReminderSettings = false
    @State private var reminderRoute: String?
    @State private var showReminderReview = false
    @State private var missingReminderDeck = false
    @State private var session = CardSession<PersistentIdentifier>()
    @State private var isShowingSettings = false
    @State private var showCSV = false
    @State private var showDataExport = false
    @State private var sampleError = false

    private var allTags: [String] {
        Array(Set(words.filter { $0.deletedAt == nil }.flatMap { DraftRules.normalizedTags($0.tags ?? "") })).sorted()
    }
    private var studyWords: [Word] {
        CardStore.ordered(words.filter { word in
            word.deletedAt == nil && (selectedDeckID == nil || word.deckID == selectedDeckID) &&
            (!importantOnly || (word.importance ?? 0) > 0) &&
            (selectedTag == nil || DraftRules.normalizedTags(word.tags ?? "").contains(selectedTag ?? ""))
        })
    }
    private var ids: [PersistentIdentifier] { studyWords.map(\.persistentModelID) }
    private var currentWord: Word? {
        studyWords.first { $0.persistentModelID == session.currentID }
    }

    var body: some View {
        observeHome
    }

    private var homeContent: some View {
        VStack(spacing: 24) {
            Picker("単語帳", selection: $selectedDeckID) {
                Text("すべてのカード").tag(UUID?.none)
                ForEach(decks) { deck in Label(deck.name, systemImage: DeckAppearance.icon(deck.iconName)).tag(Optional(deck.id)) }
            }
            .pickerStyle(.menu)
            .accessibilityIdentifier("studyDeckPicker")
            if dynamicTypeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 12) { filters }
            } else {
                HStack { filters }
            }
            NavigationLink {
                ReviewView(candidateIDs: Set(studyWords.compactMap(\.stableID)))
            } label: {
                Label("今日の復習", systemImage: "calendar.badge.clock")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)
            .accessibilityIdentifier("reviewHome")
            NavigationLink {
                ProgressDashboard()
            } label: { Label("学習の記録", systemImage: "chart.bar.xaxis").frame(maxWidth: .infinity) }
                .buttonStyle(.bordered).accessibilityIdentifier("progressHome")
            if let word = currentWord {
                Text("\((ids.firstIndex(of: word.persistentModelID) ?? 0) + 1) / \(studyWords.count)")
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
                    Label("対象のカードがありません", systemImage: "rectangle.on.rectangle")
                } description: {
                    if words.isEmpty {
                        Text("まず覚えたいことを3枚のカードにして、最初の復習を始めてみましょう。1枚からでも始められます。")
                    } else {
                        Text("フィルタを解除するか、質問と答えを登録して学習を始めましょう。")
                    }
                } actions: {
                    Button("単語を追加") { isShowingSettings = true }
                        .buttonStyle(.borderedProminent)
                        .accessibilityIdentifier("addFirstCard")
                    if words.allSatisfy({ $0.deletedAt != nil }), !decks.isEmpty {
                        Button("サンプルカードを作る", action: addSample).buttonStyle(.bordered)
                            .accessibilityIdentifier("addSampleCard")
                        Button("CSVから取り込む") { showCSV = true }.buttonStyle(.bordered)
                    }
                }
            }
        }
    }

    @ViewBuilder
    private var filters: some View {
        if !allTags.isEmpty {
            Picker("タグ", selection: $selectedTag) {
                Text("すべてのタグ").tag(String?.none)
                ForEach(allTags, id: \.self) { tag in Text(tag).tag(Optional(tag)) }
            }
            .pickerStyle(.menu)
            .font(.subheadline)
        }
        Toggle("重要のみ", isOn: $importantOnly)
            .toggleStyle(.switch)
            .font(.subheadline)
    }

    // At accessibility sizes use one vertical viewport. The card itself is
    // not a nested scroll view, so long content and the actions stay reachable.
    @ViewBuilder
    private var homeLayout: some View {
        if dynamicTypeSize.isAccessibilitySize {
            ScrollView {
                homeContent.padding().frame(maxWidth: 640).frame(maxWidth: .infinity)
            }.accessibilityIdentifier("accessibleHomeScroll")
        } else {
            homeContent.padding().frame(maxWidth: 640)
        }
    }

    private var navigationHome: some View {
        homeLayout
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(uiColor: .systemGroupedBackground))
        .navigationTitle("Mill")
        .toolbar {
            ToolbarItemGroup(placement: .topBarLeading) {
                Button { showReminderSettings = true } label: {
                    Label("復習通知", systemImage: "bell")
                }.accessibilityIdentifier("reviewReminderSettings")
                Button { showDataExport = true } label: {
                    Label("データ保存", systemImage: "square.and.arrow.up")
                }.accessibilityIdentifier("dataExport")
            }
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    isShowingSettings = true
                } label: {
                    Label("単語管理", systemImage: "list.bullet.rectangle")
                }
                .accessibilityIdentifier("manageCards")
            }
        }
    }

    private var sheetHome: some View {
        NavigationStack { navigationHome }
            .sheet(isPresented: $showReminderSettings, onDismiss: consumeReminder) { ReviewReminderView() }
            .sheet(isPresented: $showReminderReview, onDismiss: { reminderRoute = nil; consumeReminder() }) {
                reminderReview
            }
                .sheet(isPresented: $isShowingSettings, onDismiss: consumeReminder) { SettingsView(firstRun: words.isEmpty) }
            .sheet(isPresented: $showCSV, onDismiss: consumeReminder) {
                if let deck = decks.first { CSVImportView(deckID: deck.id, deckName: deck.name) }
            }
            .sheet(isPresented: $showDataExport, onDismiss: consumeReminder) { DataExportView() }
    }

    @ViewBuilder
    private var reminderReview: some View {
        if let route = reminderRoute {
            NavigationStack {
                ReviewView(candidateIDs: reminderIDs(route),
                           sessionStorageKey: ReviewReminderPlan.sessionStorageKey(route),
                           scopeName: route == "all" ? String(localized: "すべてのカード") :
                               decks.first(where: { $0.id == UUID(uuidString: route) })?.name ??
                               String(localized: "単語帳が見つかりません"))
                    .toolbar { ToolbarItem(placement: .cancellationAction) { Button("閉じる") { showReminderReview = false } } }
            }
        }
    }

    private var observeHome: some View {
        sheetHome
        .onAppear(perform: consumeReminder)
        .onChange(of: reminderDelegate.pendingRoute) { _, _ in consumeReminder() }
        .alert("通知の単語帳が見つかりません", isPresented: $missingReminderDeck) {
            Button("閉じる", role: .cancel) {}
        } message: { Text("別の単語帳を選んで通知設定を更新してください。") }
        .alert("サンプルを保存できませんでした", isPresented: $sampleError) { Button("OK", role: .cancel) {} }
        .onChange(of: decks.map(\.id)) { _, ids in
            if let selectedDeckID, !ids.contains(selectedDeckID) { self.selectedDeckID = nil }
        }
        .onChange(of: allTags) { _, tags in
            if let selectedTag, !tags.contains(selectedTag) { self.selectedTag = nil }
        }
        .onChange(of: ids, initial: true) { _, newIDs in
            session.reconcile(with: newIDs)
        }
    }

    private func reminderIDs(_ route: String) -> Set<UUID> {
        let deck = UUID(uuidString: route)
        return Set(words.filter { $0.deletedAt == nil && (route == "all" || $0.deckID == deck) }.compactMap(\.stableID))
    }

    private func consumeReminder() {
        guard !showReminderSettings, !isShowingSettings, !showCSV, !showDataExport, !showReminderReview,
              let route = reminderDelegate.pendingRoute else { return }
        reminderDelegate.pendingRoute = nil
        guard route == "all" || decks.contains(where: { $0.id == UUID(uuidString: route) }) else {
            missingReminderDeck = true; return
        }
        reminderRoute = route
        showReminderReview = true
    }

    private func addSample() {
        guard words.allSatisfy({ $0.deletedAt != nil }), let deck = decks.first else { return }
        context.insert(Word(question: String(localized: "日本の首都は？"), answer: String(localized: "東京"), deckID: deck.id,
                            sortOrder: CardStore.nextOrder(in: words, deckID: deck.id)))
        do { try context.save(); selectedDeckID = nil; selectedTag = nil; importantOnly = false }
        catch { context.rollback(); sampleError = true }
    }

    private func studyCard(_ word: Word) -> some View {
        Group {
            if dynamicTypeSize.isAccessibilitySize {
                studyCardContent(word)
            } else {
                ScrollView { studyCardContent(word) }
                    .frame(maxHeight: .infinity)
            }
        }
        .background(.background, in: RoundedRectangle(cornerRadius: 24))
        .shadow(color: .primary.opacity(0.07), radius: 12, y: 4)
    }

    private func studyCardContent(_ word: Word) -> some View {
        VStack(spacing: 24) {
            Text("問題")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
            Text(word.question)
                .font(.title.weight(.semibold))
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("cardQuestion")
            if session.isAnswerVisible {
                Divider()
                Text("答え").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                Text(word.answer)
                    .font(.title2)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("cardAnswer")
                // Extra metadata may itself reveal the correct answer.
                if let reading = word.reading, !reading.isEmpty {
                    Text(reading).font(.subheadline).foregroundStyle(.secondary)
                        .accessibilityIdentifier("cardReading")
                }
                if let example = word.example, !example.isEmpty {
                    Text(example).font(.body).foregroundStyle(.secondary)
                        .accessibilityIdentifier("cardExample")
                }
            }
        }
        .frame(maxWidth: .infinity)
        .padding(dynamicTypeSize.isAccessibilitySize ? 16 : 28)
    }

    private func animate(_ updates: () -> Void) {
        if reduceMotion { updates() }
        else { withAnimation(.easeInOut(duration: 0.2), updates) }
    }
}

#Preview {
    ContentView()
        .modelContainer(for: [Word.self, Deck.self, ReviewLog.self], inMemory: true)
        .environmentObject(ReviewReminderDelegate())
}
