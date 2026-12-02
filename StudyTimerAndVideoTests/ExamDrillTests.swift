import Foundation
import Testing
@testable import StudyTimerAndVideo

// 本番の時間で解く（共通テスト）
@Suite(.serialized)
struct ExamDrillTests {
    @Test func officialTimes() {
        #expect(ExamDrill.englishReading.minutes == 80)
        #expect(ExamDrill.japanese.minutes == 90)
        #expect(ExamDrill.japanese.maxScore == 200)
        #expect(ExamDrill.mathIA.minutes == 70)
        #expect(ExamDrill.informatics.maxScore == 100)
    }

    // 選んで保存した回だけ、ホームに戻ったときに1回だけ点数の記録を開く
    @Test func savedOnceThenConsumed() {
        _ = ExamDrill.consumeAwaiting()
        ExamDrill.pending = .mathIA
        ExamDrill.markSaved(seconds: 4200)
        #expect(ExamDrill.pending == nil)
        let awaiting = ExamDrill.consumeAwaiting()
        #expect(awaiting?.paperName == ExamDrill.mathIA.paperName)
        #expect(awaiting?.seconds == 4200)
        #expect(awaiting?.maxScore == 100)
        #expect(ExamDrill.consumeAwaiting() == nil)
    }

    // 保存しなかったときは、点数の記録を開かず、選んだ科目も忘れる
    @Test func notSavedForgets() {
        _ = ExamDrill.consumeAwaiting()
        ExamDrill.pending = .englishReading
        #expect(ExamDrill.consumeAwaiting() == nil)
        #expect(ExamDrill.pending == nil)
    }
}
