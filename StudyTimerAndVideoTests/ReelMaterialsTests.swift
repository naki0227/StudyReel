import AVFoundation
import Foundation
import Testing
@testable import StudyTimerAndVideo

// 3.0：期間ごとの Reel の素材（日ごとにコマを取っておく）
@Suite(.serialized)
struct ReelMaterialsTests {
    // 1日のコマを勉強時間の割合で配る。合計はいつも決まったコマ数
    @Test func allocateKeepsTotal() {
        #expect(ReelMaterialPlan.allocate(frames: 120, weights: [3600, 1800, 600]).reduce(0, +) == 120)
        #expect(ReelMaterialPlan.allocate(frames: 30, weights: [100]).first == 30)
        // 長い記録ほど多い
        let counts = ReelMaterialPlan.allocate(frames: 120, weights: [3600, 600])
        #expect(counts[0] > counts[1])
        // コマが記録より少ないときは、長い記録から1コマずつ
        #expect(ReelMaterialPlan.allocate(frames: 2, weights: [60, 3600, 1800]) == [0, 1, 1])
        #expect(ReelMaterialPlan.allocate(frames: 5, weights: []) == [])
    }

    // 記録が変わると版が変わる。順番には左右されない
    @Test func revisionChangesWithRecords() {
        let a = ReelSource(sessionID: UUID(), date: Date(), studySeconds: 600, subject: "数学", videoFileName: "a.mov")
        let b = ReelSource(sessionID: UUID(), date: Date(), studySeconds: 900, subject: "英語", videoFileName: "b.mov")
        #expect(ReelMaterialPlan.revision([a, b]) == ReelMaterialPlan.revision([b, a]))
        let edited = ReelSource(sessionID: a.sessionID, date: a.date, studySeconds: 700, subject: "数学", videoFileName: "a.mov")
        #expect(ReelMaterialPlan.revision([a, b]) != ReelMaterialPlan.revision([edited, b]))
    }

    // 続いたコマ：真ん中あたりから1コマずつ。動画が短ければ全体から均等に
    @Test func contiguousTimes() {
        let times = ReelMaterialPlan.contiguousTimes(count: 3, duration: 10, frameRate: 10)
        #expect(times.count == 3)
        #expect(abs(times[1] - times[0] - 0.1) < 0.0001)
        #expect(abs((times[0] + times[2]) / 2 - 5) < 0.06)
        #expect(ReelMaterialPlan.contiguousTimes(count: 4, duration: 0.2, frameRate: 10) == ReelMaterialPlan.sampleTimes(count: 4, duration: 0.2))
    }

    // 長さを決めて日数で分ける。1日の最低を下回るときは、月ごとに偏らないよう勉強時間の長い日を選ぶ
    @Test func plannerSplitsFixedLength() {
        let url = URL(fileURLWithPath: "/tmp/x.mov")
        func day(_ key: String, _ study: Int, frames: Int = 15, originals: Bool = true) -> ReelDay {
            let date = ISO8601DateFormatter().date(from: "\(key)T12:00:00Z") ?? Date()
            let clip = WeeklyVlogClip(videoURL: url, date: date, studySeconds: study, subject: "数学")
            return ReelDay(day: key, studySeconds: study, materialClips: [clip], materialFrames: frames, originalClips: originals ? [clip] : [])
        }
        // 1日だけ：その日で全部
        let one = ReelPlanner.plan(days: [day("2027-01-01", 3600)], length: 90, minPerDay: 0.5)
        #expect(one.clips.count == 1)
        #expect(abs(one.seconds.reduce(0, +) - (90 - WeeklyVlogMaker.titleSeconds)) < 0.001)
        // 2日：半分ずつ
        let two = ReelPlanner.plan(days: [day("2027-01-01", 3600), day("2027-01-02", 600)], length: 60 + WeeklyVlogMaker.titleSeconds, minPerDay: 0.5)
        #expect(two.seconds == [30, 30])
        // 最低 1秒・使える長さ 3秒に 6日 → 3日だけ。1月から2日、2月から1日（日数の割合）、勉強時間の長い日
        let days = [day("2027-01-01", 100), day("2027-01-02", 900), day("2027-01-03", 500), day("2027-01-04", 300),
                    day("2027-02-01", 50), day("2027-02-02", 700)]
        let picked = ReelPlanner.selectDays(days, available: 3, minPerDay: 1)
        #expect(picked.map(\.day) == ["2027-01-02", "2027-01-03", "2027-02-02"])

        // 1年で80日撮った：1日あたり約1秒なので、年間用の素材（30コマ）を使う。元の動画は開かない
        let original = URL(fileURLWithPath: "/tmp/original.mov")
        let many = (0..<80).map { index -> ReelDay in
            let date = Date(timeIntervalSince1970: 1_798_761_600 + Double(index) * 86_400 * 4)
            let key = ReelMaterialPlan.dayKey(date)
            let material = WeeklyVlogClip(videoURL: url, date: date, studySeconds: 3600, subject: "")
            let source = WeeklyVlogClip(videoURL: original, date: date, studySeconds: 3600, subject: "")
            return ReelDay(day: key, studySeconds: 3600, materialClips: [material], materialFrames: ReelTier.year.framesPerDay, originalClips: [source])
        }
        let year = ReelPlanner.plan(days: many, length: 90, minPerDay: 0.5)
        #expect(year.clips.count == 80)
        #expect(year.clips.allSatisfy { $0.videoURL == url })
    }

    @Test func sampleTimesAreInside() {
        let times = ReelMaterialPlan.sampleTimes(count: 4, duration: 8)
        #expect(times == [1, 3, 5, 7])
        #expect(ReelMaterialPlan.sampleTimes(count: 0, duration: 8).isEmpty)
    }

    // 前もって作るのは今日より前の日。週間用は2週間、月間用は今月と先月、年間用は今年
    @Test func preparePlan() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Tokyo")!
        let now = calendar.date(from: DateComponents(year: 2027, month: 3, day: 20, hour: 12))!
        let days: Set<String> = ["2027-03-20", "2027-03-19", "2027-03-01", "2027-02-10", "2027-01-05", "2026-12-31"]
        let jobs = ReelMaterialPreparer.plan(days: days, now: now, calendar: calendar)
        let byDay = Dictionary(grouping: jobs, by: { $0.1 }).mapValues { Set($0.map { $0.0 }) }
        #expect(byDay["2027-03-20"] == nil)
        #expect(byDay["2027-03-19"] == [.week, .month, .year])
        #expect(byDay["2027-03-01"] == [.month, .year])
        #expect(byDay["2027-02-10"] == [.month, .year])
        #expect(byDay["2027-01-05"] == [.year])
        #expect(byDay["2026-12-31"] == nil)
        // 新しい日から
        #expect(jobs.first?.1 == "2027-03-19")
    }

    // 素材をそのまま使い、長さを選んだときは同じ割合で縮める
    @Test func wholeClipPlan() {
        #expect(WeeklyVlogMaker.wholeClipPlan(sourceDurations: [4, 4], length: nil) == [4, 4])
        let shrunk = WeeklyVlogMaker.wholeClipPlan(sourceDurations: [4, 4], length: 4 + WeeklyVlogMaker.titleSeconds)
        #expect(abs(shrunk.reduce(0, +) - 4) < 0.001)
        #expect(WeeklyVlogMaker.wholeClipPlan(sourceDurations: [1, 1], length: 60) == [1, 1])
    }

    // 縦横が混ざったとき：向きの初期値は多いほう。Vlog と向きが逆の動画は切り抜く（正方形に近いものはそのまま）
    @Test func orientationRules() {
        let portrait = CGSize(width: 1080, height: 1920)
        let landscape = CGSize(width: 1920, height: 1080)
        #expect(WeeklyVlogMaker.majorityOrientation([portrait, landscape, landscape]) == .landscape)
        #expect(WeeklyVlogMaker.majorityOrientation([portrait, landscape]) == .portrait)
        #expect(WeeklyVlogMaker.majorityOrientation([]) == .portrait)
        #expect(WeeklyVlogMaker.isOtherOrientation(landscape, canvasSize: portrait))
        #expect(!WeeklyVlogMaker.isOtherOrientation(portrait, canvasSize: portrait))
        #expect(!WeeklyVlogMaker.isOtherOrientation(CGSize(width: 1000, height: 1050), canvasSize: portrait))
    }

    // 実際の動画から素材を作る（AVFoundation で書けるか、コマ数と長さが合うか、消せるか）
    @Test func buildsMaterialFromVideo() async throws {
        let name = "reel-test-\(UUID().uuidString).mov"
        let url = MediaStore.url(for: name)
        try await Self.writeTestVideo(to: url, seconds: 3)
        defer { MediaStore.delete(name) }
        let id = UUID()
        // ほかの記録と重ならない昔の日
        let date = Date(timeIntervalSince1970: 978_307_200 + Double(Int.random(in: 0...300)) * 86_400)
        let day = ReelMaterialPlan.dayKey(date)
        let source = ReelSource(sessionID: id, date: date, studySeconds: 1800, subject: "数学", videoFileName: name)

        let week = await ReelMaterialStore.shared.material(.week, day: day, sources: [source])
        #expect(week?.items.count == 1)
        #expect(week?.items.first?.frames == 120)
        if let week, let item = week.items.first {
            let duration = try await AVURLAsset(url: ReelMaterialStore.fileURL(.week, item: item, day: day)).load(.duration).seconds
            #expect(abs(duration - 4) < 0.1)
        }
        // 同じ記録なら作り直さない（版が同じ）
        let again = await ReelMaterialStore.shared.material(.week, day: day, sources: [source])
        #expect(again == week)

        let year = await ReelMaterialStore.shared.material(.year, day: day, sources: [source])
        #expect(year?.items.first?.frames == 30)
        if let year, let item = year.items.first {
            let duration = try await AVURLAsset(url: ReelMaterialStore.fileURL(.year, item: item, day: day)).load(.duration).seconds
            #expect(abs(duration - 1) < 0.04)
        }

        // 元の動画を消しても、作った素材は使える
        MediaStore.delete(name)
        let kept = await ReelMaterialStore.shared.material(.year, day: day, sources: [source])
        #expect(kept?.items.count == 1)

        // 記録を消すと、素材も消える
        await ReelMaterialStore.shared.forget(sessionID: id, date: source.date)
        #expect(ReelMaterialStore.stored(.week, day: day) == nil)
        #expect(ReelMaterialStore.stored(.year, day: day) == nil)
        for tier in ReelTier.allCases {
            try? FileManager.default.removeItem(at: ReelMaterialStore.folder(tier, day: day))
        }
    }

    // 3秒・30fps・色が少しずつ変わる動画
    static func writeTestVideo(to url: URL, seconds: Int) async throws {
        try? FileManager.default.removeItem(at: url)
        let size = CGSize(width: 320, height: 180)
        let writer = try AVAssetWriter(outputURL: url, fileType: .mov)
        let input = AVAssetWriterInput(mediaType: .video, outputSettings: [
            AVVideoCodecKey: AVVideoCodecType.h264,
            AVVideoWidthKey: Int(size.width),
            AVVideoHeightKey: Int(size.height)
        ])
        let adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: input, sourcePixelBufferAttributes: [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
            kCVPixelBufferWidthKey as String: Int(size.width),
            kCVPixelBufferHeightKey as String: Int(size.height)
        ])
        writer.add(input)
        writer.startWriting()
        writer.startSession(atSourceTime: .zero)
        for frame in 0..<(seconds * 30) {
            while !input.isReadyForMoreMediaData { try await Task.sleep(nanoseconds: 1_000_000) }
            var buffer: CVPixelBuffer?
            CVPixelBufferPoolCreatePixelBuffer(nil, adaptor.pixelBufferPool!, &buffer)
            guard let buffer else { continue }
            CVPixelBufferLockBaseAddress(buffer, [])
            if let base = CVPixelBufferGetBaseAddress(buffer) {
                memset(base, Int32(frame * 2 % 255), CVPixelBufferGetDataSize(buffer))
            }
            CVPixelBufferUnlockBaseAddress(buffer, [])
            adaptor.append(buffer, withPresentationTime: CMTime(value: Int64(frame), timescale: 30))
        }
        input.markAsFinished()
        await writer.finishWriting()
    }
}
