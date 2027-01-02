import SwiftUI
import SwiftData
import MillCore

struct ReviewView: View {
    let candidateIDs: Set<UUID>
    private let scopedSession: Bool
    private let scopeName: String?
    @Environment(\.modelContext) private var context
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Query private var words: [Word]
    @Query private var logs: [ReviewLog]
    @AppStorage("review.newLimit") private var newLimit = 10
    @AppStorage("review.direction") private var directionValue = ReviewDirection.forward.rawValue
    @AppStorage("review.session.v1") private var savedSession = Data()
    @AppStorage("review.studyTimes.v1") private var studyTimes = Data()
    @AppStorage("review.speech.language") private var speechLanguage = "system"
    @AppStorage("review.speech.speed") private var speechSpeed = 1.0
    @StateObject private var speech = ReviewSpeech()
    @State private var session: ReviewSession?
    @State private var justRated: Set<UUID> = []
    @State private var revealedID: UUID?
    @State private var now = Date()
    @State private var error: String?
    @State private var undoLogID: UUID?
    @State private var weakOnly: Bool
    @State private var activeSince: Date?
    @State private var activeUptime: TimeInterval?

    init(candidateIDs: Set<UUID>, initialWeakOnly: Bool = false, sessionStorageKey: String = "review.session.v1", scopeName: String? = nil) {
        self.candidateIDs = candidateIDs
        scopedSession = sessionStorageKey != "review.session.v1"
        self.scopeName = scopeName
        _savedSession = AppStorage(wrappedValue: Data(), sessionStorageKey)
        _weakOnly = State(initialValue: initialWeakOnly)
    }

    private var direction: ReviewDirection { ReviewDirection(rawValue: directionValue) ?? .forward }
    private var activeWords: [Word] { words.filter { $0.deletedAt == nil && $0.stableID != nil } }
    private var history: [ReviewEntry] { logs.compactMap(\.entry) }
    private var plan: [UUID] {
        let weak = ReviewStatistics.weakKeys(history, direction: direction)
        return ReviewEngine.plan(candidates: activeWords.compactMap { word in
            guard let id = word.stableID, candidateIDs.contains(id), !weakOnly || weak.contains(id) else { return nil }
            return ReviewCandidate(id: id, importance: word.importance ?? 0)
        }, direction: direction, history: history, now: now, calendar: .current, dailyNewLimit: weakOnly ? 0 : newLimit, sessionLimit: weakOnly ? 10 : 20)
    }
    private var pending: [UUID] {
        let activeIDs = Set(activeWords.compactMap(\.stableID))
        let available = scopedSession ? activeIDs.intersection(candidateIDs) : activeIDs
        return session?.pending(availableIDs: available, history: history)
            .filter { !justRated.contains($0) } ?? []
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                if let scopeName {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("対象").font(.caption).foregroundStyle(.secondary)
                        Text(scopeName).font(.headline)
                            .fixedSize(horizontal: false, vertical: true)
                            .accessibilityIdentifier("reminderReviewScope")
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(12)
                    .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12))
                }
                if let session {
                    if let id = pending.first, let card = activeWords.first(where: { $0.stableID == id }) {
                        study(card, id: id, session: session)
                    } else {
                        ContentUnavailableView("セッション完了", systemImage: "checkmark.circle", description: Text("回答済みのカードは次の復習時刻まで待機します。"))
                        undoButton(session)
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
        .accessibilityIdentifier("reviewScroll")
        .navigationTitle("今日の復習")
        .onAppear { now = Date(); restoreSession(); updateClock() }
        .onDisappear { speech.stop(); stopClock() }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { now = Date(); updateClock() } else { speech.stop(); stopClock() }
        }
        .onChange(of: pending.isEmpty) { _, _ in updateClock() }
        .onChange(of: pending.first) { _, _ in speech.stop() }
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
            DisclosureGroup("読み上げ設定（任意）") {
                Picker("発音する言語", selection: $speechLanguage) {
                    Text("端末の既定").tag("system")
                    Text("日本語").tag("ja-JP")
                    Text("英語（米国）").tag("en-US")
                    Text("英語（英国）").tag("en-GB")
                }
                Picker("速度", selection: $speechSpeed) {
                    Text("ゆっくり").tag(0.75)
                    Text("標準").tag(1.0)
                    Text("速め").tag(1.15)
                }
                Text("表示中の面だけを、端末の音声で読み上げます。自動再生はしません。")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Toggle("苦手のみ（期限到来・最大10件）", isOn: $weakOnly)
            Stepper("新規学習の上限：\(newLimit)件 / 日", value: $newLimit, in: 0...50)
                .disabled(weakOnly)
            Text("方向別の新規学習を合計して数えます。期限の来た復習は新規上限に含めません。")
                .font(.caption).foregroundStyle(.secondary)
            Text("今日の新規学習：\(ReviewEngine.newCountToday(history: history, now: now, calendar: .current))件")
                .font(.subheadline)
            LabeledContent("今回の対象", value: String(localized: "\(plan.count)件（最大\(weakOnly ? 10 : 20)件）"))
            if !plan.isEmpty { LabeledContent("所要時間の目安", value: String(localized: "約\(ReviewEngine.estimatedMinutes(cardCount: plan.count))分")) }
            Text("1枚15秒として計算した目安です。自分のペースで進められます。")
                .font(.caption).foregroundStyle(.secondary)
            Button("復習を始める") {
                now = Date()
                let ids = plan
                guard !ids.isEmpty else { return }
                let next = ReviewSession(direction: direction, cardIDs: ids)
                do { savedSession = try JSONEncoder().encode(next); session = next; justRated = []; revealedID = nil; undoLogID = nil; updateClock() }
                catch { self.error = String(localized: "セッションを開始できません。もう一度お試しください。") }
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
        let adaptive = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
            : AnyLayout(HStackLayout(spacing: 8))
        return VStack(alignment: .leading, spacing: 18) {
            adaptive {
                Text("残り \(pending.count) / \(session.cardIDs.count)").font(.subheadline.monospacedDigit())
                    .accessibilityIdentifier("reviewRemaining")
                if !dynamicTypeSize.isAccessibilitySize { Spacer() }
                Text(LocalizedStringKey(state == .new ? "未学習" : state == .learning ? "復習中" : "定着済み")).font(.caption.weight(.semibold))
            }.foregroundStyle(.secondary)
            ProgressView(value: Double(session.cardIDs.count - pending.count), total: Double(max(1, session.cardIDs.count)))
            VStack(alignment: .leading, spacing: 16) {
                // Keep the prompt in the same semantic/visual position after
                // reveal. Answer, optional details and ratings follow it,
                // rather than moving an enlarged answer ahead of the prompt.
                Label("表面・思い出す", systemImage: "questionmark.circle")
                    .foregroundStyle(.secondary).font(.caption.weight(.semibold))
                Text(reverse ? card.answer : card.question)
                    .font(revealedID == id ? .subheadline : .title2.weight(.semibold))
                    .textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("reviewFront")
                if revealedID == id {
                    Divider()
                    Label("裏面・答え", systemImage: "checkmark.circle")
                        .foregroundStyle(.secondary).font(.caption.weight(.semibold))
                    Text(reverse ? card.question : card.answer).font(.title2.weight(.semibold)).textSelection(.enabled)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityIdentifier("reviewBack")
                    if let reading = card.reading, !reading.isEmpty {
                        LabeledContent("読み・発音", value: reading)
                            .font(.subheadline)
                            .accessibilityIdentifier("reviewReading")
                    }
                    if let example = card.example, !example.isEmpty {
                        Text("例文：\(example)").foregroundStyle(.secondary)
                            .accessibilityIdentifier("reviewExample")
                    }
                }
            }.padding(20).frame(maxWidth: .infinity, alignment: .leading)
                .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 18))
                .simultaneousGesture(DragGesture(minimumDistance: 35).onEnded { value in
                    guard !voiceOver, revealedID == id, abs(value.translation.width) >= 90,
                          abs(value.translation.width) > abs(value.translation.height) * 1.5 else { return }
                    rate(value.translation.width > 0 ? .correct : .again, id: id, session: session)
                })
            // Pass only the text currently visible; reveal is the only way to reach the answer.
            adaptive {
                Button {
                    let front = reverse ? card.answer : card.question
                    let back = reverse ? card.question : card.answer
                    speech.speak(revealedID == id ? back : front, language: speechLanguage, speed: speechSpeed)
                } label: {
                    Label(LocalizedStringKey(revealedID == id ? "答えを読み上げる" : "問題を読み上げる"), systemImage: "speaker.wave.2")
                }.buttonStyle(.bordered)
                    .accessibilityIdentifier("reviewSpeak")
                Button("停止") { speech.stop() }.buttonStyle(.bordered)
            }
            if revealedID != id {
                Button("答えを確認する") {
                    speech.stop()
                    if reduceMotion { revealedID = id }
                    else { withAnimation(.easeInOut(duration: 0.18)) { revealedID = id } }
                }.buttonStyle(.borderedProminent).controlSize(.large)
                    .accessibilityIdentifier("reviewReveal")
                    .keyboardShortcut(.space, modifiers: [])
            } else {
                Text("答えを見る前に思い出せましたか？").font(.headline)
                ratingButton("思い出せなかった", detail: "数分後に再挑戦", rating: .again, id: id, session: session)
                ratingButton("難しかった", detail: "間隔を短めに", rating: .hard, id: id, session: session)
                ratingButton("思い出せた", detail: "次の復習間隔を延ばす", rating: .correct, id: id, session: session)
                if !voiceOver { Text("カードを左へスワイプ：思い出せなかった。右へ：思い出せた。ボタンでも評価できます。").font(.caption).foregroundStyle(.secondary) }
                Text("キーボード：← 思い出せなかった、↓ 難しかった、→ 思い出せた")
                    .font(.caption).foregroundStyle(.secondary)
            }
            undoButton(session)
            Label("回答は端末に保存済み・途中から再開できます", systemImage: "checkmark.circle").font(.caption).foregroundStyle(.secondary)
        }
    }

    private func ratingButton(_ title: LocalizedStringKey, detail: LocalizedStringKey, rating: ReviewRating, id: UUID, session: ReviewSession) -> some View {
        Button { rate(rating, id: id, session: session) } label: {
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.headline)
                Text(detail).font(.caption).foregroundStyle(.secondary)
            }.frame(maxWidth: .infinity, alignment: .leading)
        }.buttonStyle(.bordered).controlSize(.large)
            .keyboardShortcut(rating == .again ? .leftArrow : rating == .correct ? .rightArrow : .downArrow, modifiers: [])
            .accessibilityIdentifier("reviewRate_\(rating.rawValue)")
    }

    private func rate(_ rating: ReviewRating, id: UUID, session: ReviewSession) {
        guard pending.first == id, revealedID == id, !justRated.contains(id) else { return }
        let stamp = Date()
        let key = ReviewKey(cardID: id, direction: session.direction)
        let entry = ReviewEngine.rate(key: key, sessionID: session.id, rating: rating, history: history, now: stamp, calendar: .current)
        context.insert(ReviewLog(entry))
        do {
            try context.save()
            speech.stop()
            justRated.insert(id); revealedID = nil; now = stamp; undoLogID = entry.id
            stopClock(); updateClock()
        } catch {
            context.rollback(); self.error = String(localized: "回答を記録できなかったためカードは進めていません。再度お試しください。")
        }
    }

    @ViewBuilder
    private func undoButton(_ session: ReviewSession) -> some View {
        if let undoLogID, logs.contains(where: { $0.id == undoLogID && $0.sessionID == session.id }) {
            Button("直前の評価を取り消す") { undoLast(session) }
                .buttonStyle(.bordered).accessibilityIdentifier("undoReview")
        }
    }

    private func undoLast(_ session: ReviewSession) {
        guard let undoLogID, let record = logs.first(where: { $0.id == undoLogID && $0.sessionID == session.id }),
              activeWords.contains(where: { $0.stableID == record.cardID }) else { return }
        let cardID = record.cardID
        context.delete(record)
        do {
            try context.save()
            speech.stop(); justRated.remove(cardID); self.undoLogID = nil; revealedID = nil; now = Date()
        } catch {
            context.rollback(); self.error = String(localized: "評価を取り消せませんでした。回答記録は保持されています。")
        }
    }

    private func updateClock() {
        guard scenePhase == .active, session != nil, !pending.isEmpty else { stopClock(); return }
        if activeSince == nil { activeSince = Date(); activeUptime = ProcessInfo.processInfo.systemUptime }
    }
    private func stopClock() {
        guard let start = activeSince, let uptime = activeUptime else { return }
        activeSince = nil; activeUptime = nil
        let elapsed = max(0, ProcessInfo.processInfo.systemUptime - uptime)
        let end = min(Date(), start.addingTimeInterval(elapsed))
        // Preserve an unreadable stored ledger rather than replace it silently.
        let ledger = studyTimes.isEmpty ? StudyTimeLedger() : (try? JSONDecoder().decode(StudyTimeLedger.self, from: studyTimes))
        guard var value = ledger else { return }
        value.add(from: start, to: end, calendar: .current)
        if let encoded = try? JSONEncoder().encode(value) { studyTimes = encoded }
    }

    private func restoreSession() {
        guard session == nil, !savedSession.isEmpty else { return }
        // A non-decodable plan can be abandoned without touching review history.
        session = try? JSONDecoder().decode(ReviewSession.self, from: savedSession)
        if session == nil { savedSession = Data() }
    }

    private func clearSession() { speech.stop(); stopClock(); savedSession = Data(); session = nil; justRated = []; revealedID = nil; undoLogID = nil; now = Date() }
}
