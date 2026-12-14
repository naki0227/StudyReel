import Foundation
import Testing
@testable import StudyTimerAndVideo

// 2.3：撮影中の区間（教科の切り替え・休憩ボタン）
struct RecordingSegmentsTests {
    private let start = Date(timeIntervalSince1970: 1_765_000_000)

    private func mark(_ subject: String?, isBreak: Bool = false, at seconds: TimeInterval, elapsed: Int, video: Double? = nil) -> SegmentMark {
        SegmentMark(subject: subject, isBreak: isBreak, startedAt: start.addingTimeInterval(seconds), elapsedAtStart: elapsed, videoTime: video)
    }

    // 数学 30分 → 休憩 20分 → 英語 40分。休憩の間はタイマーが止まるので勉強時間は進まない
    @Test func buildsSegments() {
        var marks = [mark(nil, at: 0, elapsed: 0, video: 0)]
        marks = RecordingSegments.appending(mark("数学", at: 5, elapsed: 5, video: 0.1), to: marks)
        marks = RecordingSegments.appending(mark(nil, isBreak: true, at: 1800, elapsed: 1800, video: 36), to: marks)
        marks = RecordingSegments.appending(mark("英語", at: 3000, elapsed: 1800, video: 60), to: marks)
        #expect(marks.count == 3)
        // 撮り始めてすぐ選んだ教科は、最初の区間を置き換える
        #expect(marks[0].subject == "数学")
        #expect(marks[0].startedAt == start)

        let segments = RecordingSegments.segments(from: marks, endedAt: start.addingTimeInterval(5400), finalElapsed: 4200)
        #expect(segments.map(\.seconds) == [1800, 1200, 2400])
        #expect(segments.map(\.isBreak) == [false, true, false])
        #expect(segments[1].startedAt == start.addingTimeInterval(1800))
        #expect(segments[1].endedAt == start.addingTimeInterval(3000))
        #expect(RecordingSegments.videoBoundaries(from: marks) == [36, 60])
    }

    // 同じ区間をもう一度選んでも区切らない
    @Test func sameSegmentIsIgnored() {
        var marks = [mark("数学", at: 0, elapsed: 0)]
        marks = RecordingSegments.appending(mark("数学", at: 600, elapsed: 600), to: marks)
        #expect(marks.count == 1)
    }

    // 休憩を押してすぐやめたときは、休憩の区間を残さない
    @Test func quickBreakIsUndone() {
        var marks = [mark("数学", at: 0, elapsed: 0)]
        marks = RecordingSegments.appending(mark(nil, isBreak: true, at: 600, elapsed: 600), to: marks)
        marks = RecordingSegments.appending(mark("数学", at: 603, elapsed: 600), to: marks)
        #expect(marks.count == 1)
        #expect(marks[0].isBreak == false)
    }

    // 録画なしのときは動画の境目はない
    @Test func noVideoNoBoundaries() {
        let marks = [mark("数学", at: 0, elapsed: 0), mark("英語", at: 600, elapsed: 600)]
        #expect(RecordingSegments.videoBoundaries(from: marks).isEmpty)
    }

    // カットした範囲に合わせて、書き出した動画を切る位置を出す
    @Test func outputRangesFollowTrim() {
        let map = VideoTimeMap(trim: 10...100, speed: nil)
        let ranges = map.outputRanges(boundaries: [40, 70], outputDuration: 90)
        #expect(ranges.count == 3)
        #expect(ranges[0] == 0...30)
        #expect(ranges[1] == 30...60)
        #expect(ranges[2] == 60...90)
        // カットで外れた区間は動画にしない
        let cut = VideoTimeMap(trim: 50...100, speed: nil).outputRanges(boundaries: [40, 70], outputDuration: 50)
        #expect(cut[0] == nil)
        #expect(cut[1] == 0...20)
        #expect(cut[2] == 20...50)
    }

    // 確認画面で勉強と休憩を入れ替えたときは、時計の時間にする（休憩の間はタイマーが止まっていたので）
    @Test func switchingKindUsesClockTime() {
        let segment = RecordedSegment(subject: nil, isBreak: true, startedAt: start, endedAt: start.addingTimeInterval(1200), seconds: 1200)
        #expect(SegmentText.seconds(segment, isBreak: true) == 1200)
        #expect(SegmentText.seconds(segment, isBreak: false) == 1200)
        let study = RecordedSegment(subject: "数学", isBreak: false, startedAt: start, endedAt: start.addingTimeInterval(1800), seconds: 1500)
        #expect(SegmentText.seconds(study, isBreak: false) == 1500)
        #expect(SegmentText.seconds(study, isBreak: true) == 1800)
    }

    // 落ちたあとの控えから区間を戻せる（古い控えには区間がない）
    @Test func recoveryInfoKeepsSegments() throws {
        let marks = [mark("数学", at: 0, elapsed: 0, video: 0), mark(nil, isBreak: true, at: 600, elapsed: 600, video: 12)]
        let info = SessionRecoveryInfo(startedAt: start, elapsedSeconds: 600, isTimer: false, updatedAt: start.addingTimeInterval(900), segments: marks)
        let decoded = try JSONDecoder().decode(SessionRecoveryInfo.self, from: JSONEncoder().encode(info))
        #expect(decoded.segments == marks)
        let old = #"{"startedAt":0,"elapsedSeconds":60,"isTimer":false,"updatedAt":0}"#
        let legacy = try JSONDecoder().decode(SessionRecoveryInfo.self, from: Data(old.utf8))
        #expect(legacy.segments == nil)
    }

    // 速さを変えたときは、書き出した長さに合わせる
    @Test func outputTimeFollowsSpeed() {
        var plan = SpeedPlan()
        plan.base = 10
        let map = VideoTimeMap(trim: 0...100, speed: plan)
        #expect(abs(map.outputTime(sourceTime: 50) - 5) < 0.001)
    }
}
