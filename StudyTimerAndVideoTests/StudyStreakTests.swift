import Foundation
import Testing
@testable import StudyTimerAndVideo

// 3.0：連続日数は「1日も休まない」で数える。ホーム・クエスト・年の草で同じ数え方（StudyStreak）
struct StudyStreakTests {
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Tokyo")!
        return calendar
    }

    // 2026年12月20日 15時（東京）
    private var now: Date {
        calendar.date(from: DateComponents(year: 2026, month: 12, day: 20, hour: 15))!
    }

    private func days(_ offsets: [Int]) -> Set<Date> {
        let today = calendar.startOfDay(for: now)
        return Set(offsets.map { calendar.date(byAdding: .day, value: -$0, to: today)! })
    }

    @Test func countsConsecutiveDaysUpToToday() {
        #expect(StudyStreak.count(days: days([0, 1, 2]), now: now, calendar: calendar) == 3)
    }

    // 今日まだ勉強していなくても、昨日まで続いていれば途切れない
    @Test func todayNotYetKeepsYesterdaysStreak() {
        #expect(StudyStreak.count(days: days([1, 2, 3]), now: now, calendar: calendar) == 3)
        #expect(StudyStreak.count(days: days([2, 3]), now: now, calendar: calendar) == 0)
    }

    // 1日でも休むと途切れる（2.3 までは週に1日の休みなら続いたことにしていた）
    @Test func oneRestDayBreaksTheStreak() {
        #expect(StudyStreak.count(days: days([0, 1, 3, 4, 5]), now: now, calendar: calendar) == 2)
    }

    @Test func noDaysIsZero() {
        #expect(StudyStreak.count(days: [], now: now, calendar: calendar) == 0)
    }

    // 年の草の「いちばん長く続いたのは」も同じ数え方
    @Test func longestUsesTheSameRule() {
        let set = days([0, 1, 3, 4, 5, 9])
        let start = calendar.date(byAdding: .day, value: -30, to: now)!
        let end = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: now))!
        #expect(StudyStreak.longest(days: set, from: start, to: end, calendar: calendar) == 3)
    }

    @Test func yearLongestStreakMatchesStudyStreak() {
        let sessions = [0, 1, 3, 4, 5, 9].map { offset in
            StudySession(date: calendar.date(byAdding: .day, value: -offset, to: now)!, duration: 1800, subject: "数学")
        }
        let year = StudyYear(sessions: sessions, year: 2026, calendar: calendar)
        #expect(year.longestStreak == 3)
        // 今日から続いている分は、ホームの連続日数と同じ数になる
        let studyDays = Set(sessions.map { calendar.startOfDay(for: $0.date) })
        #expect(StudyStreak.count(days: studyDays, now: now, calendar: calendar) == 2)
    }

    // 目標カードだけは、目標を作った日から数える
    @Test func goalCardCountsFromGoalCreation() {
        let sessions = (0..<10).map { offset in
            StudySession(date: calendar.date(byAdding: .day, value: -offset, to: now)!, duration: 1800, subject: "数学")
        }
        let created = calendar.date(byAdding: .day, value: -3, to: now)!
        let goal = StudyGoal(title: "期末", deadline: calendar.date(byAdding: .day, value: 30, to: now)!, createdAt: created)
        let progress = GoalProgress(goal: goal, sessions: sessions, papers: [], now: now, calendar: calendar)
        #expect(progress.streakDays == 4)
        let all = Set(sessions.map { calendar.startOfDay(for: $0.date) })
        #expect(StudyStreak.count(days: all, now: now, calendar: calendar) == 10)
    }
}
