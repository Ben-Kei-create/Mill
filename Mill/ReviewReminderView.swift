import SwiftUI
import SwiftData
import UserNotifications
import MillCore

struct ReviewReminderView: View {
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \Deck.createdAt) private var decks: [Deck]
    @State private var selectedDeckID: UUID?
    @State private var time = Calendar.current.date(bySettingHour: 19, minute: 0, second: 0, of: Date()) ?? Date()
    @State private var pendingPlan: ReviewReminderPlan?
    @State private var busy = false
    @State private var status = String(localized: "設定を確認中")
    @State private var initialized = false

    var body: some View {
        NavigationStack {
            Form {
                Section("復習通知") {
                    Text("希望した時刻にだけ、端末から復習をお知らせします。問題・答えなどは通知に含めません。")
                        .font(.subheadline)
                    Text(status).foregroundStyle(.secondary)
                    if let plan = pendingPlan {
                        LabeledContent("現在の時刻", value: String(format: "%02d:%02d", plan.hour, plan.minute))
                        LabeledContent("対象", value: decks.first { $0.id == plan.deckID }?.name ?? (plan.deckID == nil ? String(localized: "すべてのカード") : String(localized: "単語帳が見つかりません")))
                    }
                }
                Section("通知する時刻・対象") {
                    DatePicker("毎日", selection: $time, displayedComponents: .hourAndMinute)
                    Picker("単語帳", selection: $selectedDeckID) {
                        Text("すべてのカード").tag(UUID?.none)
                        ForEach(decks) { deck in Text(deck.name).tag(Optional(deck.id)) }
                    }
                    Button(LocalizedStringKey(pendingPlan == nil ? "通知を有効にする" : "設定を更新")) {
                        Task { await schedule() }
                    }.disabled(busy || !initialized)
                    if pendingPlan != nil {
                        Button("復習通知を停止", role: .destructive) {
                            UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [ReviewReminderPlan.identifier])
                            Task { await refresh(loadDraft: false) }
                        }.disabled(busy)
                    }
                }
            }
            .navigationTitle("復習のリマインダー")
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("閉じる") { dismiss() }.disabled(busy) } }
            .task { await refresh(loadDraft: true) }
        }
    }

    @MainActor
    private func refresh(loadDraft: Bool) async {
        let center = UNUserNotificationCenter.current()
        let settings = await center.notificationSettings()
        let requests = await center.pendingNotificationRequests()
        let request = requests.first { $0.identifier == ReviewReminderPlan.identifier }
        var plan: ReviewReminderPlan?
        if let request, let trigger = request.trigger as? UNCalendarNotificationTrigger,
           let hour = trigger.dateComponents.hour, let minute = trigger.dateComponents.minute,
           let route = request.content.userInfo["deck"] as? String, ReviewReminderPlan.validRoute(route) {
            plan = ReviewReminderPlan(hour: hour, minute: minute, deckID: UUID(uuidString: route))
        }
        pendingPlan = plan
        if loadDraft, let plan {
            selectedDeckID = decks.contains(where: { $0.id == plan.deckID }) ? plan.deckID : nil
            time = Calendar.current.date(bySettingHour: plan.hour, minute: plan.minute, second: 0, of: Date()) ?? Date()
        }
        if settings.authorizationStatus == .denied {
            status = String(localized: "端末の設定で通知が許可されていません。設定アプリで変更できます。")
        } else if plan != nil {
            status = String(localized: "毎日の通知を登録済みです。")
        } else {
            status = String(localized: "復習通知は設定されていません。")
        }
        initialized = true
    }

    @MainActor
    private func schedule() async {
        guard !busy else { return }
        busy = true
        defer { busy = false }
        let components = Calendar.current.dateComponents([.hour, .minute], from: time)
        guard let hour = components.hour, let minute = components.minute,
              let plan = ReviewReminderPlan(hour: hour, minute: minute, deckID: selectedDeckID) else { return }
        let center = UNUserNotificationCenter.current()
        do {
            let settings = await center.notificationSettings()
            if settings.authorizationStatus == .notDetermined {
                guard try await center.requestAuthorization(options: [.alert, .sound]) else {
                    await refresh(loadDraft: false); return
                }
            } else if settings.authorizationStatus == .denied {
                await refresh(loadDraft: false); return
            }
            let content = UNMutableNotificationContent()
            content.title = "Mill"
            content.body = String(localized: "今日の復習を始めませんか？")
            content.sound = .default
            content.userInfo = ["deck": plan.route]
            let trigger = UNCalendarNotificationTrigger(dateMatching: plan.dateComponents, repeats: true)
            try await center.add(UNNotificationRequest(identifier: ReviewReminderPlan.identifier, content: content, trigger: trigger))
            await refresh(loadDraft: false)
        } catch {
            await refresh(loadDraft: false)
            status = String(localized: "通知を登録できませんでした。既存の通知設定を確認して、もう一度お試しください。")
        }
    }
}
