import Foundation
import SwiftData

// 記録を保存したあとの処理。録画の保存（落ちたあとの復元も同じ保存画面）・手入力・取り込みから、ここだけを呼ぶ
// - iCloud のバックアップに「変わった」と印をつけて、必要ならバックアップする
// - 静かなリマインダーと、週の最後の日の夜の「今週の勉強」の通知を、いまの記録で予約し直す
// 重なりのチェック（StudyInsights.overlappingSession）は手入力だけなので、ここには入れない
@MainActor
enum StudySaveEffects {
    static func didSave(inserted: [StudySession], existing: [StudySession], context: ModelContext, isPro: Bool) {
        CloudBackup.markChanged()
        CloudBackup.backupIfNeeded(context: context)
        let sessions = studySessions(inserted: inserted, existing: existing)
        Task {
            await StudyNotificationManager.shared.scheduleQuietReminderIfNeeded(with: sessions)
            await StudyNotificationManager.shared.scheduleWeeklySummary(with: sessions, isPro: isPro)
        }
    }

    // 通知に渡す記録。休憩を除き、同じ記録は1つにして、新しい順に並べる（リマインダーは新しい記録から数えるので）
    static func studySessions(inserted: [StudySession], existing: [StudySession]) -> [StudySession] {
        var seen = Set<UUID>()
        return (inserted + existing)
            .filter { !$0.isBreak && seen.insert($0.id).inserted }
            .sorted { $0.date > $1.date }
    }
}
