import Foundation
import Testing
@testable import StudyTimerAndVideo

// 2.3：Vlog のクリップの左上（教科と時間帯）と、撮影前のカメラの切り替え
struct WeeklyVlogLabelTests {
    @Test func detailShowsSubjectAndDuration() {
        let detail = WeeklyVlogMaker.clipDetail(subject: "数学", studySeconds: 5400)
        #expect(detail == "数学 · \(WeeklyVlogMaker.durationText(5400))")
    }

    // 教科が空の古い記録や取り込んだ記録は、勉強時間だけ
    @Test func detailWithoutSubject() {
        #expect(WeeklyVlogMaker.clipDetail(subject: "", studySeconds: 600) == WeeklyVlogMaker.durationText(600))
    }

    // 1日ぶんは日付ではなく時刻を出す
    @Test func headlineForTodayIsTime() {
        let date = Date(timeIntervalSince1970: 1_765_000_000)
        let day = WeeklyVlogMaker.clipHeadline(date: date, showsTimeOfDay: false)
        let time = WeeklyVlogMaker.clipHeadline(date: date, showsTimeOfDay: true)
        #expect(day != time)
        let formatter = DateFormatter()
        formatter.locale = .autoupdatingCurrent
        formatter.setLocalizedDateFormatFromTemplate("jmm")
        #expect(time.contains(formatter.string(from: date)))
    }

    @Test func cameraToggles() {
        #expect(CameraPosition.front.toggled == .back)
        #expect(CameraPosition.back.toggled == .front)
    }
}
