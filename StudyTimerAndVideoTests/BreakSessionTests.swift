import Foundation
import SwiftData
import Testing
@testable import StudyTimerAndVideo

// 2.3：勉強時間に数えない「休憩」の記録
@MainActor
struct BreakSessionTests {
    private func makeContext() throws -> ModelContext {
        let container = try ModelContainer(
            for: StudySession.self, Tag.self,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true)
        )
        return ModelContext(container)
    }

    // 勉強時間を数える画面が使う絞り込みで、休憩は出てこない
    @Test func studyOnlyExcludesBreaks() throws {
        let context = try makeContext()
        context.insert(StudySession(duration: 3600, subject: "数学"))
        context.insert(StudySession(duration: 1800, subject: "休憩", isBreak: true))
        try context.save()

        let study = try context.fetch(FetchDescriptor<StudySession>(predicate: StudySession.studyOnly))
        #expect(study.count == 1)
        #expect(study.first?.subject == "数学")
        #expect(study.map(\.duration).reduce(0, +) == 3600)

        let all = try context.fetch(FetchDescriptor<StudySession>())
        #expect(all.count == 2)
    }

    // 何も指定しない記録（これまでの記録と同じ作り方）は勉強の記録
    @Test func defaultIsStudy() {
        let session = StudySession(duration: 60, subject: "英語")
        #expect(session.isBreak == false)
        #expect(session.startedAt == nil)
        #expect(session.endedAt == nil)
    }

    // 休憩を入れるのは1日ぶんの Vlog だけ
    @Test func onlyTodayVlogIncludesBreaks() {
        #expect(WeeklyVlogWeek.today.includesBreaks)
        for week in WeeklyVlogWeek.allCases where week != .today {
            #expect(!week.includesBreaks)
        }
    }
}
