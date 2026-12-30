import SwiftUI
import SwiftData
import MillCore

struct ReviewView: View {
    let candidateIDs: Set<UUID>
    @Environment(\.modelContext) private var context
    @Environment(\.scenePhase) private var scenePhase
    @Query private var words: [Word]
    @Query private var logs: [ReviewLog]
    @AppStorage("review.newLimit") private var newLimit = 10
    @AppStorage("review.direction") private var directionValue = ReviewDirection.forward.rawValue
    @AppStorage("review.session.v1") private var savedSession = Data()
    @State private var session: ReviewSession?
    @State private var justRated: Set<UUID> = []
    @State private var revealedID: UUID?
    @State private var now = Date()
    @State private var error: String?

    private var direction: ReviewDirection { ReviewDirection(rawValue: directionValue) ?? .forward }
    private var activeWords: [Word] { words.filter { $0.deletedAt == nil && $0.stableID != nil } }
    private var history: [ReviewEntry] { logs.compactMap(\.entry) }
    private var plan: [UUID] {
        ReviewEngine.plan(candidates: activeWords.compactMap { word in
            guard let id = word.stableID, candidateIDs.contains(id) else { return nil }
            return ReviewCandidate(id: id, importance: word.importance ?? 0)
        }, direction: direction, history: history, now: now, calendar: .current, dailyNewLimit: newLimit)
    }
    private var pending: [UUID] {
        session?.pending(availableIDs: Set(activeWords.compactMap(\.stableID)), history: history)
            .filter { !justRated.contains($0) } ?? []
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                if let session {
                    if let id = pending.first, let card = activeWords.first(where: { $0.stableID == id }) {
                        study(card, id: id, session: session)
                    } else {
                        ContentUnavailableView("セッション完了", systemImage: "checkmark.circle", description: Text("回答済みのカードは次の復習時刻まで待機します。"))
                        Button("復習の設定に戻る", action: clearSession).buttonStyle(.borderedProminent)
                    }
                } else {
                    setup
                }
            }
            .padding(20)
            .frame(maxWidth: 650)
            .frame(maxWidth: .infinity)
        }
        .navigationTitle("今日の復習")
        .onAppear { now = Date(); restoreSession() }
        .onChange(of: scenePhase) { _, phase in if phase == .active { now = Date() } }
        .alert("保存できませんでした", isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) {
            Button("閉じる", role: .cancel) { error = nil }
        } message: { Text(error ?? "") }
    }

    private var setup: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("覚えているか、まず思い出してみる。答えを見たら、自分の手応えを記録しましょう。")
                .font(.body).foregroundStyle(.secondary)
            Picker("学習方向", selection: $directionValue) {
                Text("問題 → 答え").tag(ReviewDirection.forward.rawValue)
                Text("答え → 問題").tag(ReviewDirection.reverse.rawValue)
            }.pickerStyle(.segmented)
            Stepper("新規学習の上限：\(newLimit)件 / 日", value: $newLimit, in: 0...50)
            Text("方向別の新規学習を合計して数えます。期限の来た復習は新規上限に含めません。")
                .font(.caption).foregroundStyle(.secondary)
            Text("今日の新規学習：\(ReviewEngine.newCountToday(history: history, now: now, calendar: .current))件")
                .font(.subheadline)
            LabeledContent("今回の対象", value: "\(plan.count)件（最大20件）")
            Button("復習を始める") {
                now = Date()
                let ids = plan
                guard !ids.isEmpty else { return }
                let next = ReviewSession(direction: direction, cardIDs: ids)
                do { savedSession = try JSONEncoder().encode(next); session = next; justRated = []; revealedID = nil }
                catch { self.error = "セッションを開始できません。もう一度お試しください。" }
            }.buttonStyle(.borderedProminent).controlSize(.large).disabled(plan.isEmpty)
                .accessibilityIdentifier("startReview")
            if plan.isEmpty { Text("現在の絞り込み条件では期限が来たカードがありません。時刻を更新するか、条件を変えてください。").font(.subheadline).foregroundStyle(.secondary) }
            Button("対象を更新") { now = Date() }
        }
    }

    private func study(_ card: Word, id: UUID, session: ReviewSession) -> some View {
        let reverse = session.direction == .reverse
        let key = ReviewKey(cardID: id, direction: session.direction)
        let state = ReviewEngine.state(ReviewEngine.latest(history, for: key))
        return VStack(alignment: .leading, spacing: 18) {
            HStack {
                Text("残り \(pending.count) / \(session.cardIDs.count)").font(.subheadline.monospacedDigit())
                Spacer()
                Text(state == .new ? "未学習" : state == .learning ? "復習中" : "定着済み").font(.caption.weight(.semibold))
            }.foregroundStyle(.secondary)
            ProgressView(value: Double(session.cardIDs.count - pending.count), total: Double(max(1, session.cardIDs.count)))
            VStack(alignment: .leading, spacing: 16) {
                Text(reverse ? "答えから問題を思い出す" : "答えを思い出す").foregroundStyle(.secondary).font(.caption)
                Text(reverse ? card.answer : card.question).font(.title2.weight(.semibold)).textSelection(.enabled)
                if revealedID == id {
                    Divider()
                    Text(reverse ? card.question : card.answer).font(.title2).textSelection(.enabled)
                    if let example = card.example, !example.isEmpty { Text(example).foregroundStyle(.secondary) }
                }
            }.padding(20).frame(maxWidth: .infinity, alignment: .leading)
                .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 18))
            if revealedID != id {
                Button("答えを確認する") { revealedID = id }.buttonStyle(.borderedProminent).controlSize(.large)
                    .accessibilityIdentifier("reviewReveal")
            } else {
                Text("答えを見る前に思い出せましたか？").font(.headline)
                ratingButton("思い出せなかった", detail: "数分後に再挑戦", rating: .again, id: id, session: session)
                ratingButton("難しかった", detail: "間隔を短めに", rating: .hard, id: id, session: session)
                ratingButton("思い出せた", detail: "次の復習間隔を延ばす", rating: .correct, id: id, session: session)
            }
            Text("戻っても未回答カードから復習を再開できます。").font(.caption).foregroundStyle(.secondary)
        }
    }

    private func ratingButton(_ title: String, detail: String, rating: ReviewRating, id: UUID, session: ReviewSession) -> some View {
        Button { rate(rating, id: id, session: session) } label: {
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.headline)
                Text(detail).font(.caption).foregroundStyle(.secondary)
            }.frame(maxWidth: .infinity, alignment: .leading)
        }.buttonStyle(.bordered).controlSize(.large).accessibilityIdentifier("reviewRate_\(rating.rawValue)")
    }

    private func rate(_ rating: ReviewRating, id: UUID, session: ReviewSession) {
        guard pending.first == id, revealedID == id, !justRated.contains(id) else { return }
        let stamp = Date()
        let key = ReviewKey(cardID: id, direction: session.direction)
        let entry = ReviewEngine.rate(key: key, sessionID: session.id, rating: rating, history: history, now: stamp, calendar: .current)
        context.insert(ReviewLog(entry))
        do {
            try context.save()
            justRated.insert(id); revealedID = nil; now = stamp
        } catch {
            context.rollback(); self.error = "回答を記録できなかったためカードは進めていません。再度お試しください。"
        }
    }

    private func restoreSession() {
        guard session == nil, !savedSession.isEmpty else { return }
        // A non-decodable plan can be abandoned without touching review history.
        session = try? JSONDecoder().decode(ReviewSession.self, from: savedSession)
        if session == nil { savedSession = Data() }
    }

    private func clearSession() { savedSession = Data(); session = nil; justRated = []; revealedID = nil; now = Date() }
}
