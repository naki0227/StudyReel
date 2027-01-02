import Foundation
import SwiftData
import SwiftUI

// 3.1：前回の計り方と時間。撮影ボタンを押したら、これでカメラをすぐ開く（撮影の画面で変えられる）
enum SessionSetup {
    private static let stopwatchKey = "session_setup_stopwatch"
    private static let secondsKey = "session_setup_seconds"
    static let defaultSeconds = 25 * 60

    static var mode: Mode {
        UserDefaults.standard.bool(forKey: stopwatchKey) ? .stopwatch : .timer
    }

    static var seconds: Int {
        let saved = UserDefaults.standard.integer(forKey: secondsKey)
        return saved > 0 ? saved : defaultSeconds
    }

    static func remember(mode: Mode, seconds: Int) {
        // 本番の時間（共通テスト）はその回だけのもの。いつもの時間としては覚えない
        guard ExamDrill.pending == nil else { return }
        UserDefaults.standard.set(mode == .stopwatch, forKey: stopwatchKey)
        if mode == .timer, seconds > 0 {
            UserDefaults.standard.set(seconds, forKey: secondsKey)
        }
    }
}

// 3.1：確認画面の「保存」だけで記録まで残す。メモやタグを書くときは、これまでどおり保存画面（SessionSaveView）を使う
@MainActor
enum SessionQuickSave {
    // 教材の教科 → 撮影中に選んだ教科 → 直前の記録の教科 → 一覧の先頭
    static func subject(material: StudyMaterial?, segment: RecordedSegment?, sessions: [StudySession], subjects: [String]) -> String {
        if let material { return material.subject }
        if let chosen = segment?.subject, subjects.contains(chosen) { return chosen }
        if let recent = sessions.first?.subject, subjects.contains(recent) { return recent }
        return subjects.first ?? ""
    }

    static func save(
        duration: Int,
        subject: String,
        isBreak: Bool,
        media: SessionMedia,
        materialID: UUID?,
        startedAt: Date?,
        endedAt: Date?,
        existing: [StudySession],
        context: ModelContext,
        isPro: Bool
    ) -> StudySession {
        let session = StudySession(
            date: SessionStart.initialDate(explicit: nil, recordedFrom: startedAt, duration: duration),
            duration: duration,
            subject: isBreak ? L10n.string("休憩") : subject,
            tags: [],
            recordedAt: Date(),
            title: isBreak ? "" : (ExamDrill.pending?.paperName ?? ""),
            memo: nil,
            thumbnailFileName: media.thumbnailFileName,
            videoFileName: media.videoFileName,
            materialID: isBreak ? nil : materialID,
            awaySeconds: media.awaySeconds,
            isBreak: isBreak,
            startedAt: startedAt,
            endedAt: endedAt
        )
        context.insert(session)
        StudySaveEffects.didSave(inserted: [session], existing: existing, context: context, isPro: isPro)
        if !isBreak {
            ExamDrill.markSaved(seconds: duration)
        }
        return session
    }
}
