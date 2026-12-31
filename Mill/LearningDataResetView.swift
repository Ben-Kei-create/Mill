import SwiftUI
import SwiftData
import UserNotifications
import MillCore

struct LearningDataResetView: View {
    @Environment(\.modelContext) private var context
    @EnvironmentObject private var reminders: ReviewReminderDelegate
    @State private var preview: LearningResetPreview?
    @State private var acknowledged = false
    @State private var finalConfirmation = false
    @State private var status: String?
    @State private var finished = false

    var body: some View {
        Form {
            Section("削除する学習データ") {
                if let preview {
                    LabeledContent("単語帳", value: String(preview.deckIDs.count))
                    LabeledContent("すべてのカード", value: String(preview.cardIDs.count))
                    LabeledContent("うちゴミ箱", value: String(preview.trashIDs.count))
                    LabeledContent("復習履歴", value: String(preview.ratingIDs.count))
                } else if !finished {
                    Button("件数を再確認", action: refresh)
                }
                Text("学習時間、途中の復習、復習通知もリセットします。読み上げなどの一般設定と、別の保存先に書き出したファイルは残ります。空の単語帳を1つ作成します。")
                    .font(.subheadline)
                Text("元に戻せません。必要なら先にJSONを書き出してください。バックアップファイルに含まれない学習時間などは復元できません。")
                    .font(.subheadline).foregroundStyle(.secondary)
            }
            if preview != nil && !finished {
                Section("確認") {
                    Button {
                        acknowledged.toggle()
                    } label: {
                        HStack(alignment: .center, spacing: 12) {
                            Image(systemName: acknowledged ? "checkmark.square.fill" : "square")
                                .foregroundStyle(acknowledged ? Color.accentColor : Color.secondary)
                            Text("削除範囲と復元できないことを確認しました")
                                .foregroundStyle(.primary)
                                .fixedSize(horizontal: false, vertical: true)
                            Spacer(minLength: 0)
                        }
                        .frame(minHeight: 44)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityValue(acknowledged ? Text("確認済み") : Text("未確認"))
                    .accessibilityAddTraits(acknowledged ? .isSelected : [])
                    .accessibilityIdentifier("resetAcknowledgement")
                    Button("最終確認へ", role: .destructive) { finalConfirmation = true }
                        .disabled(!acknowledged)
                        .accessibilityIdentifier("resetFinalReview")
                }
            }
            if let status { Section { Text(status).foregroundStyle(.secondary) } }
        }
        .navigationTitle("学習データを消去")
        .task { if preview == nil && !finished { refresh() } }
        .alert("学習データを完全に消去しますか？", isPresented: $finalConfirmation) {
            Button("キャンセル", role: .cancel) { acknowledged = false }
            Button("消去する", role: .destructive, action: erase)
        } message: {
            Text("端末にあるカード、単語帳、復習記録を消去します。元に戻すことはできません。")
        }
    }

    private func refresh() {
        acknowledged = false
        do { preview = try LearningDataReset.preview(context) }
        catch { preview = nil; status = String(localized: "学習データの件数を確認できませんでした。消去は実行していません。") }
    }

    private func erase() {
        guard acknowledged, let preview, !finished else { return }
        acknowledged = false
        do {
            guard try LearningDataReset.apply(preview, context: context) else {
                refresh()
                status = String(localized: "学習データが変わりました。件数を確認し直してください。消去は実行していません。")
                return
            }
            LearningDataReset.clearStudyPreferences(.standard)
            let center = UNUserNotificationCenter.current()
            center.removePendingNotificationRequests(withIdentifiers: [ReviewReminderPlan.identifier])
            center.removeDeliveredNotifications(withIdentifiers: [ReviewReminderPlan.identifier])
            reminders.pendingRoute = nil
            self.preview = nil
            finished = true
            status = String(localized: "学習データを消去しました。書き出したファイルは変更していません。")
        } catch {
            status = String(localized: "消去できませんでした。保存済み学習データは保持されています。")
        }
    }
}
