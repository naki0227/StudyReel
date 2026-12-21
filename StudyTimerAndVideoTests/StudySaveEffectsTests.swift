import Foundation
import Testing
@testable import StudyTimerAndVideo

// 3.0：保存したあとの処理（バックアップ・通知の予約し直し）は StudySaveEffects の1か所。録画・復元・手入力・取り込みから呼ぶ
@MainActor
struct StudySaveEffectsTests {
    private let base = Date(timeIntervalSince1970: 1_766_000_000)

    // 通知に渡す記録には休憩を入れない
    @Test func excludesBreaks() {
        let study = StudySession(date: base, duration: 1800, subject: "数学")
        let rest = StudySession(date: base.addingTimeInterval(1800), duration: 600, subject: "休憩", isBreak: true)
        let result = StudySaveEffects.studySessions(inserted: [study, rest], existing: [])
        #expect(result.map(\.id) == [study.id])
    }

    // 保存した記録と前からの記録を合わせて、新しい順に並べる（手入力で過去の日を足しても、新しい記録が先）
    @Test func mergesAndSortsNewestFirst() {
        let old = StudySession(date: base.addingTimeInterval(-86_400 * 3), duration: 1800, subject: "英語")
        let recent = StudySession(date: base, duration: 1800, subject: "数学")
        let manual = StudySession(date: base.addingTimeInterval(-86_400), duration: 1200, subject: "国語")
        let result = StudySaveEffects.studySessions(inserted: [manual], existing: [recent, old])
        #expect(result.map(\.id) == [recent.id, manual.id, old.id])
    }

    // 保存した直後に前からの記録の一覧にも入っていても、1つに数える
    @Test func removesDuplicates() {
        let session = StudySession(date: base, duration: 1800, subject: "数学")
        let result = StudySaveEffects.studySessions(inserted: [session], existing: [session])
        #expect(result.count == 1)
    }

    // 取り込み：何件でもまとめて渡せる
    @Test func importsManyRows() {
        let rows = (0..<5).map { StudySession(date: base.addingTimeInterval(Double(-$0) * 3600), duration: 600, subject: "数学") }
        let result = StudySaveEffects.studySessions(inserted: rows, existing: [])
        #expect(result.count == 5)
        #expect(result.first?.date == base)
    }
}
