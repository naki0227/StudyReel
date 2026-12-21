import Foundation
import Testing
@testable import StudyTimerAndVideo

// 3.0：週の通知の「今週」は、ホーム・統計と同じ端末の週（Calendar の weekOfYear）
struct WeeklySummaryWindowTests {
    private func makeCalendar(firstWeekday: Int) -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Tokyo")!
        calendar.firstWeekday = firstWeekday
        return calendar
    }

    private func date(_ calendar: Calendar, _ day: Int, _ hour: Int = 12) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: 12, day: day, hour: hour))!
    }

    // 日曜はじまり（日本）：2026年12月16日（水）なら、12/13（日）〜12/19（土）を数えて、19日（土）の20時に出す
    @Test func sundayStartWeekFiresOnSaturday() throws {
        let calendar = makeCalendar(firstWeekday: 1)
        let now = date(calendar, 16)
        let window = try #require(WeeklySummaryWindow.next(after: now, calendar: calendar))
        #expect(window.thisWeek == calendar.dateInterval(of: .weekOfYear, for: now))
        #expect(window.thisWeek.start == calendar.date(from: DateComponents(year: 2026, month: 12, day: 13)))
        #expect(window.fire == date(calendar, 19, 20))
        #expect(window.lastWeek.end == window.thisWeek.start)
        #expect(window.lastWeek.start == calendar.date(from: DateComponents(year: 2026, month: 12, day: 6)))
    }

    // 月曜はじまりの地域なら、日曜の20時
    @Test func mondayStartWeekFiresOnSunday() throws {
        let calendar = makeCalendar(firstWeekday: 2)
        let now = date(calendar, 16)
        let window = try #require(WeeklySummaryWindow.next(after: now, calendar: calendar))
        #expect(window.thisWeek == calendar.dateInterval(of: .weekOfYear, for: now))
        #expect(window.fire == date(calendar, 20, 20))
    }

    // 最後の日の20時を過ぎていたら、次の週
    @Test func afterFireMovesToNextWeek() throws {
        let calendar = makeCalendar(firstWeekday: 1)
        let now = date(calendar, 19, 21)
        let window = try #require(WeeklySummaryWindow.next(after: now, calendar: calendar))
        #expect(window.fire == date(calendar, 26, 20))
        #expect(window.thisWeek.start == calendar.date(from: DateComponents(year: 2026, month: 12, day: 20)))
    }

    // ホームの「今週」と同じ記録を数える（日曜の朝の記録は、その日曜から始まる週に入る）
    @Test func countsTheSameSessionsAsHome() throws {
        let calendar = makeCalendar(firstWeekday: 1)
        let now = date(calendar, 16)
        let window = try #require(WeeklySummaryWindow.next(after: now, calendar: calendar))
        let home = try #require(calendar.dateInterval(of: .weekOfYear, for: now))
        let sessions = [12, 13, 16, 19, 20].map { day in
            StudySession(date: date(calendar, day, 9), duration: 3600, subject: "英語")
        }
        let inWindow = sessions.filter { window.thisWeek.contains($0.date) }.map(\.date)
        let inHome = sessions.filter { home.contains($0.date) }.map(\.date)
        #expect(inWindow == inHome)
        #expect(inWindow.count == 3)
        #expect(sessions.filter { window.lastWeek.contains($0.date) }.count == 1)
    }
}
