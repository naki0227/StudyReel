import Foundation
import SwiftData
import Testing
@testable import StudyTimerAndVideo

// 3.1：目標の Vlog・場面ごとのひとこと・区切った記録のそのまま保存
struct GoalVlogTests {
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Tokyo")!
        return calendar
    }

    private func day(_ month: Int, _ day: Int, hour: Int = 12) -> Date {
        calendar.date(from: DateComponents(year: 2027, month: month, day: day, hour: hour))!
    }

    @Test func rangeEndsAtEarliestOfTodayDeadlineAndAchievement() {
        let all = GoalVlogRange.all
        let now = day(3, 20)
        #expect(all.interval(createdAt: day(1, 5), deadline: day(6, 1), achievedAt: nil, now: now, calendar: calendar)
            == DateInterval(start: day(1, 5, hour: 0), end: day(3, 21, hour: 0)))
        #expect(all.interval(createdAt: day(1, 5), deadline: day(3, 1), achievedAt: nil, now: now, calendar: calendar).end == day(3, 2, hour: 0))
        #expect(all.interval(createdAt: day(1, 5), deadline: day(6, 1), achievedAt: day(2, 10), now: now, calendar: calendar).end == day(2, 11, hour: 0))
        // 短い期間は終わりから数える。目標を作る前にはさかのぼらない
        let week = GoalVlogRange.week.interval(createdAt: day(1, 5), deadline: day(3, 1), achievedAt: nil, now: now, calendar: calendar)
        #expect(week == DateInterval(start: day(2, 23, hour: 0), end: day(3, 2, hour: 0)))
        #expect(GoalVlogRange.month.interval(createdAt: day(3, 18), deadline: day(6, 1), achievedAt: nil, now: now, calendar: calendar).start == day(3, 18, hour: 0))
        #expect(GoalVlogPlan.tier(week, calendar: calendar) == .week)
        #expect(GoalVlogPlan.period(week, calendar: calendar) == "2.23 – 3.1")
        #expect(GoalVlogPlan.tier(DateInterval(start: day(1, 1, hour: 0), end: day(2, 1, hour: 0)), calendar: calendar) == .month)
        #expect(GoalVlogPlan.tier(DateInterval(start: day(1, 1, hour: 0), end: day(4, 1, hour: 0)), calendar: calendar) == .year)
    }

    @Test func subjectsComeFromGoalMaterials() {
        let english = UUID(), math = UUID()
        let materials = [(id: english, subject: "英語"), (id: math, subject: "数学")]
        #expect(GoalVlogPlan.initialSubjects(materials: materials, goalMaterials: [english], studied: ["数学", "英語"]) == ["英語"])
        #expect(GoalVlogPlan.initialSubjects(materials: materials, goalMaterials: [], studied: ["数学", "英語"]) == ["数学", "英語"])
        // 登録した教材をまだ勉強していなければ、全部
        #expect(GoalVlogPlan.initialSubjects(materials: materials, goalMaterials: [english], studied: ["数学"]) == ["数学"])
    }

    @Test func wordsFollowTheRecord() {
        let study = UUID(), rest = UUID()
        func clip(_ id: UUID, isBreak: Bool) -> WeeklyVlogClip {
            WeeklyVlogClip(videoURL: URL(fileURLWithPath: "/a.mov"), date: Date(), studySeconds: 60, subject: isBreak ? "休憩" : "数学", isBreak: isBreak, sessionID: id)
        }
        var options = WeeklyVlogOptions(orientation: .portrait, bgm: .none, font: .mincho, showsWatermark: false, headline: "")
        func words(_ clip: WeeklyVlogClip) -> [String?] {
            let result = WeeklyVlogMaker.clipWords(clip, options: options)
            return [result.subject, result.note]
        }
        #expect(words(clip(study, isBreak: false)) == ["数学", nil])
        options.notes = [study: " 1次関数 ", rest: "コーヒータイム"]
        #expect(words(clip(study, isBreak: false)) == ["数学", "1次関数"])
        #expect(words(clip(rest, isBreak: true)) == ["コーヒータイム", nil])
        options.hidesSubjectOf = [study]
        #expect(words(clip(study, isBreak: false)) == ["", "1次関数"])
    }

    @Test func breakCameraRestsWhenLowOrHot() {
        #expect(PomodoroPlan.recordsBreak(batteryLevel: 0.8, isCharging: false, thermalState: .nominal))
        #expect(!PomodoroPlan.recordsBreak(batteryLevel: 0.1, isCharging: false, thermalState: .nominal))
        #expect(PomodoroPlan.recordsBreak(batteryLevel: 0.1, isCharging: true, thermalState: .fair))
        #expect(!PomodoroPlan.recordsBreak(batteryLevel: 0.8, isCharging: true, thermalState: .serious))
        #expect(PomodoroPlan.recordsBreak(batteryLevel: -1, isCharging: false, thermalState: .nominal))
    }

    @MainActor
    @Test func pomodoroTakeIsSavedWithoutReview() throws {
        let container = try ModelContainer(
            for: StudySession.self, Tag.self, DailyGoal.self, StudyMaterial.self, StudyGoal.self, PastPaperResult.self,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        )
        let start = day(1, 2)
        func segment(_ from: Int, _ to: Int, subject: String? = nil, isBreak: Bool = false) -> RecordedSegment {
            RecordedSegment(subject: subject, isBreak: isBreak, startedAt: start.addingTimeInterval(Double(from)), endedAt: start.addingTimeInterval(Double(to)), seconds: to - from)
        }
        let segments = [segment(0, 1500), segment(1500, 1800, isBreak: true), segment(1800, 3300)]
        #expect(!SessionQuickSave.needsReview(segments))
        #expect(SessionQuickSave.needsReview([segment(0, 10, subject: "数学"), segment(10, 20, subject: "英語")]))

        let saved = SessionQuickSave.saveSegments(
            segments,
            choices: segments.map { .init(subject: "数学", isBreak: $0.isBreak, note: $0.isBreak ? "コーヒータイム" : "", hidesSubject: true) },
            media: SessionMedia(), title: "", memo: "", tags: [], material: nil, existing: [],
            context: container.mainContext, isPro: false
        )
        let all = try container.mainContext.fetch(FetchDescriptor<StudySession>(sortBy: [SortDescriptor(\.date)]))
        #expect(all.map(\.duration) == [1500, 300, 1500])
        #expect(all.map(\.isBreak) == [false, true, false])
        #expect(all.map(\.note) == [nil, "コーヒータイム", nil])
        #expect(all.map(\.hidesSubject) == [true, false, true])
        #expect(saved?.id == all.last?.id)
    }
}
