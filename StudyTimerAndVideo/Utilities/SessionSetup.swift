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

    // 区切って撮った1回に、どの教科で残すか
    struct SegmentChoice {
        var subject: String
        var isBreak: Bool
        var note = ""
        var hidesSubject = false
    }

    // 教科を撮影中に1つしか選んでいなければ、区間を確かめなくてもそのまま保存できる
    static func needsReview(_ segments: [RecordedSegment]) -> Bool {
        Set(segments.filter { !$0.isBreak }.compactMap(\.subject)).count > 1
    }

    // 区間ごとに記録を作る。動画とサムネイルは区間ごとに切り分けたものを使う
    static func saveSegments(
        _ segments: [RecordedSegment],
        choices: [SegmentChoice],
        media: SessionMedia,
        title: String,
        memo: String,
        tags: [Tag],
        material: StudyMaterial?,
        existing: [StudySession],
        context: ModelContext,
        isPro: Bool
    ) -> StudySession? {
        let trimmedMemo = memo.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        let files = media.segments
        let firstStudy = choices.indices.first { !choices[$0].isBreak }
        // 教材は、その教材の教科の区間につける。なければ最初の勉強の区間
        let materialIndex = material.flatMap { material in
            choices.indices.first { !choices[$0].isBreak && choices[$0].subject == material.subject }
        } ?? firstStudy
        var studySeconds = 0
        var inserted: [StudySession] = []

        for (index, (segment, choice)) in zip(segments, choices).enumerated() {
            let seconds = SegmentText.seconds(segment, isBreak: choice.isBreak)
            var thumbnail = index < files.count ? files[index].thumbnailFileName : nil
            var video = index < files.count ? files[index].videoFileName : nil
            // 切り分けられなかったときは、元の1本を最初の区間（勉強の区間があればそこ）につける
            if files.isEmpty && index == (firstStudy ?? 0) {
                thumbnail = media.thumbnailFileName
                video = media.videoFileName
            }
            // 時間も動画もない区間は残さない
            guard seconds > 0 || video != nil else {
                MediaStore.delete(thumbnail)
                continue
            }
            let note = choice.note.trimmingCharacters(in: .whitespacesAndNewlines)
            let session = StudySession(
                date: SessionStart.date(of: segment),
                duration: seconds,
                subject: choice.isBreak ? L10n.string("休憩") : choice.subject,
                tags: choice.isBreak ? [] : tags,
                recordedAt: Date(),
                title: trimmedTitle,
                memo: trimmedMemo.isEmpty ? nil : trimmedMemo,
                thumbnailFileName: thumbnail,
                videoFileName: video,
                materialID: index == materialIndex ? material?.id : nil,
                awaySeconds: index == firstStudy ? media.awaySeconds : nil,
                isBreak: choice.isBreak,
                startedAt: segment.startedAt,
                endedAt: segment.endedAt,
                note: note.isEmpty ? nil : note,
                hidesSubject: !choice.isBreak && choice.hidesSubject
            )
            context.insert(session)
            inserted.append(session)
            if !choice.isBreak { studySeconds += seconds }
        }
        // 区間ごとのサムネイルを使ったときは、全体のサムネイルは要らない
        if !files.isEmpty {
            MediaStore.delete(media.thumbnailFileName)
        }
        StudySaveEffects.didSave(inserted: inserted, existing: existing, context: context, isPro: isPro)
        if studySeconds > 0 {
            ExamDrill.markSaved(seconds: studySeconds)
        }
        return inserted.last { !$0.isBreak }
    }
}
