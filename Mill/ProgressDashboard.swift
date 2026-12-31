import SwiftUI
import SwiftData
import MillCore

struct ProgressDashboard: View {
    @Environment(\.modelContext) private var context
    @Query private var words: [Word]
    @Query private var logs: [ReviewLog]
    @Query private var decks: [Deck]
    @AppStorage("review.studyTimes.v1") private var studyTimes = Data()
    @State private var period = ReviewPeriod.week
    @State private var direction = ReviewDirection.forward
    @State private var now = Date()
    @State private var visibleLimit = 50
    @State private var cardSearch = ""
    @State private var correction: ReviewLog?
    @State private var showCorrection = false
    @State private var error: String?
    private var active: [Word] { words.filter { $0.deletedAt == nil && $0.stableID != nil } }
    private var activeIDs: Set<UUID> { Set(active.compactMap(\.stableID)) }
    private var history: [ReviewEntry] { logs.compactMap(\.entry) }
    private var today: [ReviewEntry] { history.filter { $0.reviewedAt <= now && Calendar.current.isDate($0.reviewedAt, inSameDayAs: now) } }
    private var days: [ReviewDay] { ReviewStatistics.days(history, period: period, now: now, calendar: .current) }
    private var minutes: Int {
        let ledger = try? JSONDecoder().decode(StudyTimeLedger.self, from: studyTimes)
        return (ledger?.recentSeconds(days: 7, now: now, calendar: .current) ?? 0) / 60
    }
    private var weakCards: [WeakCardStat] { ReviewStatistics.misses(ReviewStatistics.filtered(history, period: period, now: now, calendar: .current), activeIDs: activeIDs) }

    var body: some View {
        let latest = ReviewEngine.latestByKey(history)
        let query = DraftRules.normalizedQuestion(cardSearch)
        let matches = CardStore.ordered(active.filter { query.isEmpty || DraftRules.normalizedQuestion($0.question).contains(query) })
        let visible = Array(matches.prefix(visibleLimit))
        List {
            Section {
                LabeledContent("回答完了（方向別）", value: String(localized: "\(today.count)件"))
                    .accessibilityIdentifier("progressCompletedCount")
                LabeledContent("新規学習", value: String(localized: "\(ReviewEngine.newCountToday(history: history, now: now, calendar: .current))件"))
                LabeledContent("期限到来の復習", value: String(localized: "\(ReviewStatistics.dueCount(cardIDs: activeIDs, entries: history, now: now))件"))
                LabeledContent("連続学習", value: String(localized: "\(ReviewStatistics.streak(history, now: now, calendar: .current))日"))
                LabeledContent("直近7日の復習画面滞在", value: String(localized: "\(minutes)分"))
                Text("画面が開き、復習中でアプリが前面にある時間のみ。以前の未計測時間は含みません。")
                    .font(.caption).foregroundStyle(.secondary)
            } header: {
                Text("今日の学習").textCase(nil).accessibilityIdentifier("progressTodayHeading")
            }
            Section("回答履歴") {
                Picker("対象期間", selection: $period) {
                    Text("7日").tag(ReviewPeriod.week); Text("30日").tag(ReviewPeriod.month); Text("全期間").tag(ReviewPeriod.all)
                }.pickerStyle(.segmented)
                if days.isEmpty { Text("まだ評価がありません").foregroundStyle(.secondary) }
                ForEach(days) { day in
                    VStack(alignment: .leading, spacing: 6) {
                        HStack { Text(day.date, style: .date); Spacer(); Text("\(Int((day.correctRate ?? 0) * 100))% 正解").font(.subheadline.monospacedDigit()) }
                        ProgressView(value: day.correctRate ?? 0).accessibilityLabel("正解率")
                        Text("正解\(day.correct)・難しい\(day.hard)・不正解\(day.again) / 計\(day.total)").font(.caption).foregroundStyle(.secondary)
                    }
                }
            }
            Section("単語帳の定着度") {
                Picker("方向", selection: $direction) { Text("問題→答え").tag(ReviewDirection.forward); Text("答え→問題").tag(ReviewDirection.reverse) }.pickerStyle(.segmented)
                ForEach(decks) { deck in
                    let ids = Set(active.filter { $0.deckID == deck.id }.compactMap(\.stableID))
                    let learned = ReviewStatistics.establishedCount(cardIDs: ids, entries: history, direction: direction)
                    VStack(alignment: .leading) {
                        Label(deck.name, systemImage: DeckAppearance.icon(deck.iconName))
                        Text("定着済み \(learned) / \(ids.count)").font(.caption)
                        ProgressView(value: Double(learned), total: Double(max(1, ids.count)))
                    }
                }
                Text("直近の正解で復習間隔7日以上となったカードを定着済みと表示します。")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Section("つまずきが多いカード（最大10件）") {
                if weakCards.isEmpty { Text("不正解の履歴はまだありません").foregroundStyle(.secondary) }
                ForEach(weakCards) { pair in
                    if let word = active.first(where: { $0.stableID == pair.id }) {
                        VStack(alignment: .leading) { Text(word.question).font(.headline); Text("不正解 \(pair.count)回").font(.caption) }
                    }
                }
                NavigationLink("苦手カードの短い復習") { ReviewView(candidateIDs: activeIDs, initialWeakOnly: true) }
            }
            Section("カード別の直近評価・次回予定") {
                TextField("質問を検索", text: $cardSearch)
                if matches.isEmpty { Text("対象のカードがありません").foregroundStyle(.secondary) }
                else {
                    Text("\(visible.count) / \(matches.count)件を表示").font(.caption).foregroundStyle(.secondary)
                    if visible.count < matches.count {
                        Button("さらに\(min(50, matches.count - visible.count))件表示") { visibleLimit += 50 }
                    }
                }
                ForEach(visible) { word in
                    if let cardID = word.stableID {
                        VStack(alignment: .leading, spacing: 5) {
                            Text(word.question).font(.headline)
                            ratingRow(entry: latest[ReviewKey(cardID: cardID, direction: .forward)], direction: .forward)
                            ratingRow(entry: latest[ReviewKey(cardID: cardID, direction: .reverse)], direction: .reverse)
                        }
                    }
                }
            }
        }
        .navigationTitle("学習の記録")
        .onAppear { now = Date() }
        .onChange(of: cardSearch) { _, _ in visibleLimit = 50 }
        .confirmationDialog("直近の評価を修正", isPresented: $showCorrection, titleVisibility: .visible) {
            Button("思い出せた") { correct(.correct) }
            Button("難しかった") { correct(.hard) }
            Button("思い出せなかった") { correct(.again) }
            Button("キャンセル", role: .cancel) { correction = nil }
        } message: {
            Text("元の回答日時を保持して復習間隔と統計を再計算します。過去の評価全体は書き換えません。")
        }
        .alert("修正できませんでした", isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) {
            Button("OK", role: .cancel) { error = nil }
        } message: { Text(error ?? "") }
    }
    @ViewBuilder private func ratingRow(entry: ReviewEntry?, direction: ReviewDirection) -> some View {
        let name = direction == .forward ? String(localized: "問題→答え") : String(localized: "答え→問題")
        if let entry {
            HStack {
                VStack(alignment: .leading) {
                    Text("\(name)：\(ratingName(entry.rating))")
                    Text("次回：\(entry.dueAt.formatted(date: .abbreviated, time: .shortened))")
                }.font(.caption).foregroundStyle(.secondary)
                Spacer()
                Button("修正") { correction = logs.first { $0.id == entry.id }; showCorrection = correction != nil }.buttonStyle(.bordered)
                    .accessibilityLabel("\(name)の直近評価を修正")
            }
        } else { Text("\(name)：未学習").font(.caption).foregroundStyle(.secondary) }
    }
    private func ratingName(_ rating: ReviewRating) -> String {
        switch rating {
        case .correct: return String(localized: "正解")
        case .hard: return String(localized: "難しい")
        case .again: return String(localized: "不正解")
        }
    }
    private func correct(_ rating: ReviewRating) {
        guard let record = correction, let entry = record.entry, let replacement = ReviewStatistics.corrected(entry, rating: rating, history: history, calendar: .current) else { correction = nil; return }
        record.rating = replacement.rating.rawValue; record.intervalDays = replacement.intervalDays; record.dueAt = replacement.dueAt
        do { try context.save(); now = Date(); correction = nil }
        catch { context.rollback(); correction = nil; self.error = String(localized: "回答履歴は保持されています。") }
    }
}
