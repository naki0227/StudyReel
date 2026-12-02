import Foundation

// 本番と同じ時間で過去問を解く（2.2）。共通テストの科目ごとの試験時間と満点。
// 新しい記録で選ぶとタイマーがその時間になり、保存したあとに点数の記録を開く
enum ExamDrill: String, CaseIterable, Identifiable {
    case englishReading, englishListening, japanese, mathIA, mathIIBC, informatics, science, socialStudies

    var id: String { rawValue }

    // 大学入学共通テスト（2025年度から）の試験時間
    var minutes: Int {
        switch self {
        case .englishReading: return 80
        case .englishListening: return 60
        case .japanese: return 90
        case .mathIA: return 70
        case .mathIIBC: return 70
        case .informatics: return 60
        case .science, .socialStudies: return 60
        }
    }

    var maxScore: Int {
        switch self {
        case .japanese: return 200
        default: return 100
        }
    }

    var title: String {
        switch self {
        case .englishReading: return L10n.string("英語リーディング")
        case .englishListening: return L10n.string("英語リスニング")
        case .japanese: return L10n.string("国語")
        case .mathIA: return L10n.string("数学Ⅰ・A")
        case .mathIIBC: return L10n.string("数学Ⅱ・B・C")
        case .informatics: return L10n.string("情報Ⅰ")
        case .science: return L10n.string("理科（1科目）")
        case .socialStudies: return L10n.string("地歴・公民（1科目）")
        }
    }

    // 過去問の記録の名前。同じ名前は同じ問題としてグラフにまとまる
    var paperName: String {
        L10n.format("共通テスト %@", title)
    }

    // MARK: - 選んだ科目と、点数をまだ記録していない回

    private static let pendingKey = "exam_drill_pending"
    private static let awaitingNameKey = "exam_drill_awaiting_name"
    private static let awaitingSecondsKey = "exam_drill_awaiting_seconds"
    private static let awaitingMaxKey = "exam_drill_awaiting_max"

    // 新しい記録で選んでいる科目（撮影を始めてから保存するまで）
    static var pending: ExamDrill? {
        get { UserDefaults.standard.string(forKey: pendingKey).flatMap(ExamDrill.init(rawValue:)) }
        set { UserDefaults.standard.set(newValue?.rawValue, forKey: pendingKey) }
    }

    struct Awaiting: Identifiable {
        let paperName: String
        let seconds: Int
        let maxScore: Int
        var id: String { paperName }
    }

    // 記録を保存したら、点数を入れてもらう回として覚える
    static func markSaved(seconds: Int) {
        guard let drill = pending else { return }
        let defaults = UserDefaults.standard
        defaults.set(drill.paperName, forKey: awaitingNameKey)
        defaults.set(seconds, forKey: awaitingSecondsKey)
        defaults.set(drill.maxScore, forKey: awaitingMaxKey)
        pending = nil
    }

    // ホームに戻ったら1回だけ取り出す。保存しなかったときは、選んだ科目も忘れる
    static func consumeAwaiting() -> Awaiting? {
        pending = nil
        let defaults = UserDefaults.standard
        guard let name = defaults.string(forKey: awaitingNameKey) else { return nil }
        let awaiting = Awaiting(
            paperName: name,
            seconds: defaults.integer(forKey: awaitingSecondsKey),
            maxScore: defaults.integer(forKey: awaitingMaxKey)
        )
        defaults.removeObject(forKey: awaitingNameKey)
        defaults.removeObject(forKey: awaitingSecondsKey)
        defaults.removeObject(forKey: awaitingMaxKey)
        return awaiting
    }
}
