import AVFoundation
import Foundation
import Testing
@testable import StudyTimerAndVideo

// 確認画面で動画を分けて、消す・モザイクを外す・速さを変える
struct EditPiecesTests {
    @Test func splitsAtPlayhead() {
        var cuts = EditPieces(duration: 60)
        cuts.split(at: 20)
        cuts.split(at: 40)
        #expect(cuts.items.map(\.range) == [0...20, 20...40, 40...60])
        #expect(cuts.index(at: 20) == 1)
        // 端に近すぎるところでは分けない
        #expect(!cuts.canSplit(at: 20.2))
        cuts.split(at: 20.2)
        #expect(cuts.items.count == 3)
    }

    @Test func removedMiddleIsSkipped() {
        var cuts = EditPieces(duration: 60)
        cuts.split(at: 20)
        cuts.split(at: 40)
        cuts.toggleRemoved(at: 1)
        cuts.setTrim(10...55)
        #expect(cuts.keptRanges == [10...20, 40...55])
        let map = VideoTimeMap(trim: cuts.trim, speed: nil, removed: cuts.removedRanges)
        #expect(map.outputTime(sourceTime: 15) == 5)
        #expect(map.outputTime(sourceTime: 30) == 10)
        #expect(map.outputTime(sourceTime: 45) == 15)
        #expect(map.outputTime(sourceTime: 60) == 25)
        #expect(map.isRemoved(20) && !map.isRemoved(40))
        // 区切って撮った動画の切り分けも、消した分だけずれる
        let ranges = map.outputRanges(boundaries: [20, 40], outputDuration: 25)
        #expect(ranges == [0...10, nil, 10...25])
        #expect(map.sourceMidpoint(boundaries: [20, 40], index: 1, sourceDuration: 60) == nil)
        #expect(map.sourceMidpoint(boundaries: [], index: 0, sourceDuration: 60) == 47.5)
    }

    @Test func cannotRemoveEverything() {
        var cuts = EditPieces(duration: 10)
        #expect(!cuts.canRemove(at: 0))
        cuts.split(at: 5)
        cuts.toggleRemoved(at: 0)
        cuts.toggleRemoved(at: 1)
        #expect(cuts.items.map(\.isRemoved) == [true, false])
        // 残る部分がなくなるところまでは、端も動かせない
        cuts.setTrim(0...4)
        #expect(cuts.trim == 0...10)
    }

    @Test func plainAndSpeedFollowPieces() {
        var cuts = EditPieces(duration: 30)
        cuts.split(at: 10)
        cuts.split(at: 20)
        cuts.setPlain(true, at: 0)
        cuts.setPlain(true, at: 1)
        #expect(cuts.plainRanges == [0...20])
        cuts.setRate(10, at: 2)
        let map = VideoTimeMap(trim: cuts.trim, speed: cuts.speedPlan, removed: [])
        #expect(abs(map.outputTime(sourceTime: 30) - 21) < 0.001)
    }

    // プレビューで取り出すコマは、書き出しと同じ時刻になる
    @Test func paceCanBeReversed() {
        let pace = VlogPace(sourceDuration: 100, outputDuration: 20, moments: [40...46])
        for source in [0.0, 10, 39, 43, 46, 80, 99] {
            #expect(abs(pace.source(at: pace.output(at: source)) - source) < 0.001)
        }
    }

    // 同じ動画が2回出ても、場面は別のものとして数える
    @Test func scenesHaveUniqueIDs() {
        let clip = WeeklyVlogClip(videoURL: URL(fileURLWithPath: "/a.mov"), date: Date(timeIntervalSince1970: 0), studySeconds: 60, subject: "数学")
        let scenes = VlogScene.make(clips: [clip, clip, clip], seconds: [3, 4, 0])
        #expect(scenes.count == 2)
        #expect(Set(scenes.map(\.id)).count == 2)
    }

    // 途中を消して書き出すと、その分だけ短い1本になる
    @Test @MainActor func exportSkipsRemovedMiddle() async throws {
        let result = try #require(DemoSeeder.recordingResult(sessionStart: Date(timeIntervalSince1970: 0)))
        defer { try? FileManager.default.removeItem(at: result.url) }
        var cuts = EditPieces(duration: 8)
        cuts.split(at: 3)
        cuts.split(at: 6)
        cuts.toggleRemoved(at: 1)
        var options = VideoExportOptions(
            hidesFaces: false, hideStyle: .mosaic, stamp: FaceStamp.defaultStamp,
            overlay: VideoOverlayStyle(font: .mincho, showsWatermark: false, decor: OverlayDecor.current(isPro: false))
        )
        options.trim = 1...8
        options.removed = cuts.removedRanges
        let exported = await withCheckedContinuation { continuation in
            VideoExporter.export(result: result, options: options, progress: { _ in }, completion: { continuation.resume(returning: $0) })
        }
        let url = try #require(exported)
        defer { try? FileManager.default.removeItem(at: url) }
        let seconds = try await AVURLAsset(url: url).load(.duration).seconds
        #expect(abs(seconds - 4) < 0.25)
    }
}
