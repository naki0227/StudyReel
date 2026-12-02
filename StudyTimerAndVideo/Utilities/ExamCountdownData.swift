import Foundation
import WidgetKit

// ウィジェット「試験まであと◯日」（2.2、無料）に、いまの目標の名前と期日を渡す。App Group の UserDefaults に書く
enum ExamCountdownData {
    static let kind = "StudyReelExamCountdown"
    static let titleKey = "exam_widget_title"
    static let deadlineKey = "exam_widget_deadline"

    static func update(title: String?, deadline: Date?) {
        guard let defaults = UserDefaults(suiteName: TodayWidgetData.suiteName) else { return }
        let newTitle = title ?? ""
        let newDeadline = deadline?.timeIntervalSince1970 ?? 0
        if defaults.string(forKey: titleKey) ?? "" == newTitle, defaults.double(forKey: deadlineKey) == newDeadline {
            return
        }
        defaults.set(newTitle, forKey: titleKey)
        defaults.set(newDeadline, forKey: deadlineKey)
        WidgetCenter.shared.reloadTimelines(ofKind: kind)
    }
}
