import Foundation

// 3.0：記録の日時（StudySession.date）は「始めた時刻」にそろえる
// 2.3 までは、録画の保存が「保存画面を開いた時刻（≒終わった時刻）」、区切ったときは区間の終わりで保存していて、
// 手入力・復元（始めた時刻）と意味が逆だった。時間帯の集計や重なりのチェックは始めた時刻として数えるので、ここでそろえる。
// 今までの記録は移行しない（年の集計は 2027年1月1日から始めるので、古い録画の記録が終わった時刻のまま残るのは割り切る）
enum SessionStart {
    // 保存画面の日時の初期値。渡された日時（復元では始めた時刻）、撮影を始めた時刻、今から勉強時間を引いた時刻の順に使う
    static func initialDate(explicit: Date?, recordedFrom: Date?, duration: Int, now: Date = Date()) -> Date {
        explicit ?? recordedFrom ?? now.addingTimeInterval(-TimeInterval(max(duration, 0)))
    }

    // 区切って撮ったときは、区間ごとの記録の日時をその区間の始まりにする
    static func date(of segment: RecordedSegment) -> Date {
        segment.startedAt
    }
}
