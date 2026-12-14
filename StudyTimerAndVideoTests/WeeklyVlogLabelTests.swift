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

    // 1日ぶんは日付ではなく時刻を出す（撮影した時刻がない古い記録）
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

    // 撮影した時刻があれば「14:00–15:30」
    @Test func headlineShowsRecordedRange() {
        let start = Date(timeIntervalSince1970: 1_765_000_000)
        let end = start.addingTimeInterval(5400)
        let formatter = DateFormatter()
        formatter.locale = .autoupdatingCurrent
        formatter.setLocalizedDateFormatFromTemplate("jmm")
        let headline = WeeklyVlogMaker.clipHeadline(date: end, startedAt: start, endedAt: end, showsTimeOfDay: true)
        #expect(headline == "\(formatter.string(from: start))–\(formatter.string(from: end))")
        // 週・月の Vlog では日付のまま
        #expect(WeeklyVlogMaker.clipHeadline(date: end, startedAt: start, endedAt: end, showsTimeOfDay: false)
            == WeeklyVlogMaker.clipHeadline(date: end, showsTimeOfDay: false))
    }

    // 出すものを選べる。どちらも出さないなら2行目は描かない
    @Test func detailFollowsChoices() {
        var labels = VlogClipLabels()
        labels.showsSubject = false
        #expect(WeeklyVlogMaker.clipDetail(subject: "数学", studySeconds: 600, labels: labels) == WeeklyVlogMaker.durationText(600))
        labels.showsDuration = false
        #expect(WeeklyVlogMaker.clipDetail(subject: "数学", studySeconds: 600, labels: labels) == nil)
        labels.showsSubject = true
        #expect(WeeklyVlogMaker.clipDetail(subject: "数学", studySeconds: 600, labels: labels) == "数学")
    }

    // 「休憩」は教科とは別に選べる。教科を消して休憩だけ出すこともできる
    @Test func breakNameIsSeparateChoice() {
        var labels = VlogClipLabels()
        labels.showsSubject = false
        labels.showsDuration = false
        #expect(WeeklyVlogMaker.clipDetail(subject: "休憩", studySeconds: 1800, isBreak: true, labels: labels) == "休憩")
        #expect(WeeklyVlogMaker.clipDetail(subject: "数学", studySeconds: 1800, labels: labels) == nil)
        labels.showsBreak = false
        labels.showsSubject = true
        #expect(WeeklyVlogMaker.clipDetail(subject: "休憩", studySeconds: 1800, isBreak: true, labels: labels) == nil)
        #expect(WeeklyVlogMaker.clipDetail(subject: "数学", studySeconds: 1800, labels: labels) == "数学")
    }

    @Test func cameraToggles() {
        #expect(CameraPosition.front.toggled == .back)
        #expect(CameraPosition.back.toggled == .front)
    }
}
