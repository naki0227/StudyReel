import Foundation
import Testing
@testable import StudyTimerAndVideo

// 3.0：記録の日時（StudySession.date）は「始めた時刻」にそろえる
struct SessionStartTests {
    private let start = Date(timeIntervalSince1970: 1_766_000_000)

    // 録画の保存：撮影を始めた時刻（終わった時刻・保存画面を開いた時刻ではない）
    @Test func recordingUsesStartTime() {
        let now = start.addingTimeInterval(7200)
        #expect(SessionStart.initialDate(explicit: nil, recordedFrom: start, duration: 3600, now: now) == start)
    }

    // 復元（渡された日時＝始めた時刻）はそのまま
    @Test func explicitDateWins() {
        let explicit = start.addingTimeInterval(-600)
        #expect(SessionStart.initialDate(explicit: explicit, recordedFrom: start, duration: 3600) == explicit)
    }

    // 始めた時刻が分からないときは、今から勉強時間を引いた時刻
    @Test func fallbackSubtractsDuration() {
        let now = start.addingTimeInterval(7200)
        #expect(SessionStart.initialDate(explicit: nil, recordedFrom: nil, duration: 1800, now: now) == now.addingTimeInterval(-1800))
    }

    // 区切って撮ったときは、区間の始まり
    @Test func segmentUsesItsStart() {
        let segment = RecordedSegment(subject: "数学", isBreak: false, startedAt: start, endedAt: start.addingTimeInterval(1800), seconds: 1500)
        #expect(SessionStart.date(of: segment) == start)
    }

    // 手入力と同じく、始めた時刻として重なりを調べられる（終わった時刻で保存すると、あとの時間帯と重なって見える）
    @Test func overlapCheckTreatsDateAsStart() {
        let recorded = StudySession(date: start, duration: 3600, subject: "数学")
        let later = start.addingTimeInterval(3600)
        #expect(StudyInsights.overlappingSession(in: [recorded], start: later, duration: 1800) == nil)
        #expect(StudyInsights.overlappingSession(in: [recorded], start: start.addingTimeInterval(1800), duration: 600) != nil)
    }
}
