import Foundation
import Testing
@testable import StudyTimerAndVideo

// 3.1：確認画面で最初に選んでおく教科と、覚えておく時間
@MainActor
struct SessionQuickSaveTests {
    private func segment(_ subject: String?) -> RecordedSegment {
        RecordedSegment(subject: subject, isBreak: false, startedAt: Date(), endedAt: Date(), seconds: 60)
    }

    @Test func usesSubjectChosenWhileRecording() {
        #expect(SessionQuickSave.subject(material: nil, segment: segment("英語"), sessions: [], subjects: ["数学", "英語"]) == "英語")
    }

    @Test func fallsBackToFirstSubject() {
        #expect(SessionQuickSave.subject(material: nil, segment: segment(nil), sessions: [], subjects: ["数学", "英語"]) == "数学")
        // 一覧から消した教科は使わない
        #expect(SessionQuickSave.subject(material: nil, segment: segment("化学"), sessions: [], subjects: ["数学"]) == "数学")
        #expect(SessionQuickSave.subject(material: nil, segment: nil, sessions: [], subjects: []).isEmpty)
    }

    @Test func examTimeIsNotRemembered() {
        let before = (SessionSetup.mode, SessionSetup.seconds)
        ExamDrill.pending = .englishReading
        SessionSetup.remember(mode: .timer, seconds: 80 * 60)
        #expect(SessionSetup.seconds == before.1)
        ExamDrill.pending = nil
        SessionSetup.remember(mode: .timer, seconds: 50 * 60)
        #expect(SessionSetup.seconds == 50 * 60)
        SessionSetup.remember(mode: before.0, seconds: before.1)
    }
}
