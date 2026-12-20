import AVFoundation
import CoreImage
import UIKit

// Vlogで使う期間（週か月）
enum WeeklyVlogWeek: String, CaseIterable, Identifiable {
    // 2.1 で追加。今日の記録だけで SNS 用の短い縦動画を作る
    case today
    case thisWeek
    case lastWeek
    case thisMonth
    case lastMonth
    // 1年分。3.0 から無料（Vlog は価値を感じてもらうための入口なので、全部開ける）
    case thisYear

    var isMonth: Bool { self == .thisMonth || self == .lastMonth }
    // 休憩の記録を入れるのは1日ぶんだけ（週・月・年は勉強の記録を見せる動画なので）
    var includesBreaks: Bool { self == .today }
    var isYear: Bool { self == .thisYear }
    // 3.0 から Vlog はすべて無料
    var isPro: Bool { false }

    // 3.0：今日以外は、日ごとに作っておいた素材（ReelMaterials）から作る。今日は記録が少なく、休憩も入るので元の動画から
    var materialTier: ReelTier? {
        switch self {
        case .today: return nil
        case .thisWeek, .lastWeek: return .week
        case .thisMonth, .lastMonth: return .month
        case .thisYear: return .year
        }
    }

    var id: String { rawValue }

    var title: String {
        switch self {
        case .today: return L10n.string("今日")
        case .thisWeek: return L10n.string("今週")
        case .lastWeek: return L10n.string("先週")
        case .thisMonth: return L10n.string("今月")
        case .lastMonth: return L10n.string("先月")
        case .thisYear: return L10n.string("今年")
        }
    }

    var headline: String {
        switch self {
        case .today: return L10n.string("今日の勉強")
        case .thisWeek: return L10n.string("今週の勉強")
        case .lastWeek: return L10n.string("先週の勉強")
        case .thisMonth: return L10n.string("今月の勉強")
        case .lastMonth: return L10n.string("先月の勉強")
        case .thisYear: return L10n.string("今年の勉強")
        }
    }

    func interval(calendar: Calendar = .current, now: Date = Date()) -> DateInterval? {
        if self == .today {
            return calendar.dateInterval(of: .day, for: now)
        }
        if isYear {
            return calendar.dateInterval(of: .year, for: now)
        }
        if isMonth {
            guard let month = calendar.dateInterval(of: .month, for: now) else { return nil }
            if self == .thisMonth { return month }
            guard let start = calendar.date(byAdding: .month, value: -1, to: month.start) else { return nil }
            return DateInterval(start: start, end: month.start)
        }
        guard let current = calendar.dateInterval(of: .weekOfYear, for: now) else { return nil }
        switch self {
        case .today:
            return nil
        case .thisWeek:
            return current
        case .lastWeek:
            guard let start = calendar.date(byAdding: .day, value: -7, to: current.start) else { return nil }
            return DateInterval(start: start, end: current.start)
        case .thisMonth, .lastMonth, .thisYear:
            return nil
        }
    }
}

enum WeeklyVlogOrientation: String, CaseIterable, Identifiable {
    case portrait
    case landscape

    var id: String { rawValue }

    var title: String {
        switch self {
        case .portrait: return L10n.string("縦向き")
        case .landscape: return L10n.string("横向き")
        }
    }

    var canvasSize: CGSize {
        switch self {
        case .portrait: return CGSize(width: 1080, height: 1920)
        case .landscape: return CGSize(width: 1920, height: 1080)
        }
    }
}

// Vlog に入れる1本ぶん。SwiftData のモデルは別スレッドに渡せないので、必要な値だけ取り出しておく
struct WeeklyVlogClip {
    let videoURL: URL
    let date: Date
    let studySeconds: Int
    // 2.3 で追加。クリップの左上に出す教科（レビューの要望：動画の中で科目と時間帯が分かるように）
    let subject: String
    // 2.3 で追加。休憩の記録（勉強時間の合計には入れない）と、撮影した時間帯
    let isBreak: Bool
    let startedAt: Date?
    let endedAt: Date?

    init(videoURL: URL, date: Date, studySeconds: Int, subject: String, isBreak: Bool = false, startedAt: Date? = nil, endedAt: Date? = nil) {
        self.videoURL = videoURL
        self.date = date
        self.studySeconds = studySeconds
        self.subject = subject
        self.isBreak = isBreak
        self.startedAt = startedAt
        self.endedAt = endedAt
    }

    init?(session: StudySession) {
        guard let url = MediaStore.videoURL(named: session.videoFileName) else { return nil }
        videoURL = url
        date = session.date
        studySeconds = session.duration
        subject = session.subject.trimmingCharacters(in: .whitespacesAndNewlines)
        isBreak = session.isBreak
        startedAt = session.startedAt
        endedAt = session.endedAt
    }
}

struct WeeklyVlogOptions {
    var orientation: WeeklyVlogOrientation
    var bgm: BGMTrack
    var font: OverlayFont
    var showsWatermark: Bool
    var headline: String
    // 2.1：SNS 用の長さ（秒）。nil なら本数に合わせて30〜60秒
    var length: Double? = nil
    // 2.1：ずっと下に出す一言（「今日 3時間12分 · 12日連続」など）
    var caption: String? = nil
    // 2.3：1日ぶんの Vlog では、日付の代わりに勉強を終えた時刻を大きく出す（同じ日付が並んでも意味がないので）
    var showsTimeOfDay = false
    // 2.3：クリップの左上に出すもの（日時・教科・勉強時間）をそれぞれ選べる
    var labels = VlogClipLabels()
    // 3.0：素材から作るときは、素材をそのまま全部使う（勉強時間で長さを配り直さない。長さを選んだときだけ縮める）
    var usesWholeClips = false
    // 3.0：1年の Vlog は1日が数コマしかないので、左上には記録ごとではなく月と月の合計を出す（文字がちらつかないように）
    var labelsByMonth = false
    // 3.0：Vlog と向きが違う動画（縦の Vlog に横の動画など）は、切り抜いて画面いっぱいにする。端は切れる
    // （ぼかしの帯を入れると、縦横が混ざった日が続くときに画面がちらつくので。向きの初期値は多いほうに合わせる）
    var fillsOtherOrientation = true
    // 3.0：1年の Vlog は、右上にめくれていく日付（カレンダーの札）を出す
    var showsDateBadge = false
    // 3.0：日を選んで入れるので、合計はクリップからではなく、その期間の記録から数えたものを使う
    var totalStudySeconds: Int? = nil
    var monthStudySeconds: [String: Int]? = nil
}

// Vlog の各クリップの左上に出すもの。選んだものは次回も使う
struct VlogClipLabels: Equatable {
    static let whenKey = "vlog_label_when"
    static let subjectKey = "vlog_label_subject"
    static let durationKey = "vlog_label_duration"
    static let breakKey = "vlog_label_break"

    // 日付（1日ぶんの Vlog では時間帯）
    var showsWhen = true
    var showsSubject = true
    var showsDuration = true
    // 休憩のクリップの「休憩」。教科とは別に選べる（教科は消して、休憩だけ出したいときのため）
    var showsBreak = true
}

// SNS に出しやすい長さ
enum VlogLength: String, CaseIterable, Identifiable {
    case auto, s15, s30, s60

    var id: String { rawValue }

    var seconds: Double? {
        switch self {
        case .auto: return nil
        case .s15: return 15
        case .s30: return 30
        case .s60: return 60
        }
    }

    var title: String {
        switch self {
        case .auto: return L10n.string("おまかせ")
        case .s15: return L10n.format("%d秒", 15)
        case .s30: return L10n.format("%d秒", 30)
        case .s60: return L10n.format("%d秒", 60)
        }
    }
}

enum WeeklyVlogError: Error {
    case noClips
    case failed
}

// 1週間ぶんの動画を、日付の文字とBGMを付けて30〜60秒くらいの1本にまとめる
enum WeeklyVlogMaker {
    static let frameRate: Int32 = 30
    static let titleSeconds = 1.5

    static func clips(from sessions: [StudySession], in week: WeeklyVlogWeek) -> [WeeklyVlogClip] {
        guard let interval = week.interval() else { return [] }
        let clips = sessions
            .filter { interval.contains($0.date) && (week.includesBreaks || !$0.isBreak) }
            .sorted { $0.date < $1.date }
            .compactMap(WeeklyVlogClip.init(session:))
        guard week.isMonth || week.isYear else { return clips }
        // 1か月は日ごとに1本、1年は週ごとに1本（いちばん長く勉強した記録）にして、60秒に収まるようにする
        let calendar = Calendar.current
        var byDay: [Date: WeeklyVlogClip] = [:]
        for clip in clips {
            let day = week.isYear
                ? (calendar.dateInterval(of: .weekOfYear, for: clip.date)?.start ?? calendar.startOfDay(for: clip.date))
                : calendar.startOfDay(for: clip.date)
            if let current = byDay[day], current.studySeconds >= clip.studySeconds { continue }
            byDay[day] = clip
        }
        return byDay.values.sorted { $0.date < $1.date }
    }

    static func durationText(_ seconds: Int) -> String {
        let hours = seconds / 3600
        let minutes = (seconds % 3600) / 60
        if hours > 0 && minutes > 0 { return L10n.format("%d時間%d分", hours, minutes) }
        if hours > 0 { return L10n.format("%d時間", hours) }
        return L10n.format("%d分", minutes)
    }

    // 別スレッドで作る。Task をキャンセルすると途中でやめて、作りかけのファイルは消す
    static func make(
        clips: [WeeklyVlogClip],
        options: WeeklyVlogOptions,
        plan explicitPlan: [Double]? = nil,
        progress: @escaping @Sendable (Double) -> Void
    ) async throws -> URL {
        guard !clips.isEmpty else { throw WeeklyVlogError.noClips }

        var durations: [Double] = []
        for clip in clips {
            let asset = AVURLAsset(url: clip.videoURL)
            let seconds = (try? await asset.load(.duration))?.seconds ?? 0
            durations.append(seconds.isFinite ? seconds : 0)
        }
        // 3.0：秒数を決めてあるとき（ReelPlanner）はそのまま使う。元の動画より長いときは、ゆっくり見せる
        let plan = explicitPlan.map { planned in clips.indices.map { $0 < planned.count ? planned[$0] : 0 } }
            ?? (options.usesWholeClips
                ? wholeClipPlan(sourceDurations: durations, length: options.length)
                : allocate(clips: clips, sourceDurations: durations, length: options.length))
        let total = titleSeconds + plan.reduce(0, +)

        let silentURL = FileManager.default.temporaryDirectory.appendingPathComponent("studyreel-week-\(UUID().uuidString).mp4")
        do {
            try await renderVideo(clips: clips, plan: plan, sourceDurations: durations, options: options, to: silentURL) { value in
                progress(value * 0.9)
            }
        } catch {
            try? FileManager.default.removeItem(at: silentURL)
            throw error
        }

        guard options.bgm != .none, let bgmURL = BGMRenderer.render(options.bgm, duration: total) else {
            progress(1)
            return silentURL
        }
        defer {
            try? FileManager.default.removeItem(at: bgmURL)
            try? FileManager.default.removeItem(at: silentURL)
        }
        try Task.checkCancellation()
        let outputURL = try await addMusic(video: silentURL, music: bgmURL)
        progress(1)
        return outputURL
    }

    // 3.0：素材から作るとき。素材の長さをそのまま使い、長さを選んだときは全体を同じ割合で縮める
    static func wholeClipPlan(sourceDurations: [Double], length: Double?) -> [Double] {
        let total = sourceDurations.reduce(0, +)
        guard let length, total > 0 else { return sourceDurations }
        let scale = min(1, max(1, length - titleSeconds) / total)
        return sourceDurations.map { $0 * scale }
    }

    // 3.0：日ごとの素材から、Vlog に入れるクリップを作る（日付の順）
    static func clips(from days: [ReelMaterialDay]) -> [WeeklyVlogClip] {
        days.sorted { $0.day < $1.day }.flatMap { day in
            day.items.sorted { $0.date < $1.date }.map { item in
                WeeklyVlogClip(
                    videoURL: ReelMaterialStore.fileURL(day.tier, item: item, day: day.day),
                    date: item.date,
                    studySeconds: item.studySeconds,
                    subject: item.subject,
                    startedAt: item.startedAt,
                    endedAt: item.endedAt
                )
            }
        }
    }

    // それぞれの動画に使う秒数。勉強時間に比べて長さを配り、1本あたり3秒はとる
    static func allocate(clips: [WeeklyVlogClip], sourceDurations: [Double], length: Double? = nil) -> [Double] {
        let count = Double(clips.count)
        let target = length ?? min(60, max(30, count * 6))
        let available = target - titleSeconds
        let minimum = min(3, available / count)
        let weights = clips.map { Double(max($0.studySeconds, 60)) }
        let weightSum = weights.reduce(0, +)

        var plan = weights.map { max(minimum, available * $0 / weightSum) }
        let sum = plan.reduce(0, +)
        if sum > available {
            plan = plan.map { max(minimum * 0.8, $0 * available / sum) }
        }
        // 元の動画より長くはしない（短い動画をむりに伸ばさない）
        return zip(plan, sourceDurations).map { planned, source in
            max(0, min(planned, source))
        }
    }

    // MARK: - 映像

    private static func renderVideo(
        clips: [WeeklyVlogClip],
        plan: [Double],
        sourceDurations: [Double],
        options: WeeklyVlogOptions,
        to url: URL,
        progress: @escaping (Double) -> Void
    ) async throws {
        let canvasSize = options.orientation.canvasSize
        let bounds = CGRect(origin: .zero, size: canvasSize)
        let writer = try AVAssetWriter(outputURL: url, fileType: .mp4)
        let input = AVAssetWriterInput(mediaType: .video, outputSettings: [
            AVVideoCodecKey: AVVideoCodecType.h264,
            AVVideoWidthKey: Int(canvasSize.width),
            AVVideoHeightKey: Int(canvasSize.height),
            AVVideoCompressionPropertiesKey: [AVVideoAverageBitRateKey: 10_000_000]
        ])
        input.expectsMediaDataInRealTime = false
        let adaptor = AVAssetWriterInputPixelBufferAdaptor(
            assetWriterInput: input,
            sourcePixelBufferAttributes: [
                kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
                kCVPixelBufferWidthKey as String: Int(canvasSize.width),
                kCVPixelBufferHeightKey as String: Int(canvasSize.height)
            ]
        )
        guard writer.canAdd(input) else { throw WeeklyVlogError.failed }
        writer.add(input)
        guard writer.startWriting() else { throw WeeklyVlogError.failed }
        writer.startSession(atSourceTime: .zero)

        let context = CIContext()
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        let totalFrames = max(1, Int(titleSeconds * Double(frameRate)) + plan.reduce(0) { $0 + Int(($1 * Double(frameRate)).rounded()) })
        var frameIndex: Int64 = 0
        var lastProgress = 0.0

        // 1枚の絵を、決まったコマ数だけ書き込む
        func append(_ image: CIImage, frames: Int) throws {
            guard frames > 0 else { return }
            guard let pool = adaptor.pixelBufferPool else { throw WeeklyVlogError.failed }
            var buffer: CVPixelBuffer?
            CVPixelBufferPoolCreatePixelBuffer(kCFAllocatorDefault, pool, &buffer)
            guard let buffer else { throw WeeklyVlogError.failed }
            context.render(image, to: buffer, bounds: bounds, colorSpace: colorSpace)

            for _ in 0..<frames {
                try Task.checkCancellation()
                while !input.isReadyForMoreMediaData {
                    try Task.checkCancellation()
                    usleep(2_000)
                }
                let time = CMTime(value: frameIndex, timescale: frameRate)
                guard adaptor.append(buffer, withPresentationTime: time) else { throw WeeklyVlogError.failed }
                frameIndex += 1
            }

            let value = Double(frameIndex) / Double(totalFrames)
            if value - lastProgress >= 0.01 {
                lastProgress = value
                progress(min(1, value))
            }
        }

        do {
            // はじめの1.5秒：1本目の最初のコマをぼかした上にタイトル
            let totalStudy = options.totalStudySeconds ?? clips.filter { !$0.isBreak }.reduce(0) { $0 + $1.studySeconds }
            let titleOverlay = textImage(canvasSize: canvasSize, options: options) { rect in
                drawTitle(
                    headline: options.headline,
                    detail: L10n.format("合計 %@", durationText(totalStudy)),
                    font: options.font,
                    in: rect
                )
            }
            let firstFrame = await firstImage(of: clips[0].videoURL)
            let titleBackground = firstFrame.map { blurredBackground($0, canvasSize: canvasSize, darken: -0.25) }
                ?? CIImage(color: CIColor(red: 0.18, green: 0.23, blue: 0.27)).cropped(to: bounds)
            try append(titleOverlay.map { $0.composited(over: titleBackground) } ?? titleBackground, frames: Int(titleSeconds * Double(frameRate)))

            // 1年の Vlog は、月ごとの合計を左上に出す。同じ文字の絵は使い回す（365日ぶん描き直さない）
            let monthTotals: [String: Int] = options.labelsByMonth
                ? (options.monthStudySeconds ?? Dictionary(grouping: clips, by: { monthKey($0.date) }).mapValues { $0.reduce(0) { $0 + $1.studySeconds } })
                : [:]
            var overlayCache: [String: CIImage?] = [:]
            for (index, clip) in clips.enumerated() {
                // 四捨五入する（1コマの素材が 0 コマにならないように）
                let frames = Int((plan[index] * Double(frameRate)).rounded())
                guard frames > 0 else { continue }
                // 日付の札を出すときは日ごと、月の合計だけなら月ごとに、文字の絵を使い回す
                let key = options.showsDateBadge
                    ? ReelMaterialPlan.dayKey(clip.date)
                    : (options.labelsByMonth ? monthKey(clip.date) : "\(index)")
                let overlay: CIImage?
                if let cached = overlayCache[key] {
                    overlay = cached
                } else {
                    overlay = textImage(canvasSize: canvasSize, options: options) { rect in
                        if options.labelsByMonth {
                            drawMonthLabel(date: clip.date, study: monthTotals[monthKey(clip.date)] ?? 0, labels: options.labels, font: options.font, in: rect)
                        } else {
                            drawClipLabel(clip, showsTimeOfDay: options.showsTimeOfDay, labels: options.labels, font: options.font, in: rect)
                        }
                        if options.showsDateBadge {
                            drawDateBadge(date: clip.date, font: options.font, in: rect)
                        }
                        if let caption = options.caption {
                            drawCaption(caption, font: options.font, in: rect)
                        }
                    }
                    overlayCache[key] = overlay
                }
                try await writeClip(
                    clip,
                    sourceDuration: sourceDurations[index],
                    frames: frames,
                    canvasSize: canvasSize,
                    fillsOtherOrientation: options.fillsOtherOrientation,
                    overlay: overlay,
                    append: append
                )
            }

            input.markAsFinished()
            await writer.finishWriting()
            guard writer.status == .completed else { throw WeeklyVlogError.failed }
        } catch {
            if writer.status == .writing {
                writer.cancelWriting()
            }
            throw error
        }
    }

    // 1本の動画から、等間隔にコマを拾って frames コマにする
    private static func writeClip(
        _ clip: WeeklyVlogClip,
        sourceDuration: Double,
        frames: Int,
        canvasSize: CGSize,
        fillsOtherOrientation: Bool,
        overlay: CIImage?,
        append: (CIImage, Int) throws -> Void
    ) async throws {
        let asset = AVURLAsset(url: clip.videoURL)
        guard let track = try await asset.loadTracks(withMediaType: .video).first, sourceDuration > 0 else { return }

        func compose(_ source: CIImage) -> CIImage {
            let frame = fillsOtherOrientation && isOtherOrientation(source.extent.size, canvasSize: canvasSize)
                ? filled(source, canvasSize: canvasSize)
                : fitted(source, canvasSize: canvasSize)
            return overlay.map { $0.composited(over: frame) } ?? frame
        }

        // 何倍速か。速すぎるときは全部のコマを読まずに、必要な時刻だけ取り出す
        let speed = sourceDuration / (Double(frames) / Double(frameRate))
        if speed > 30 {
            let generator = AVAssetImageGenerator(asset: asset)
            let step = sourceDuration / Double(frames)
            let tolerance = CMTime(seconds: step / 2, preferredTimescale: 600)
            generator.requestedTimeToleranceBefore = tolerance
            generator.requestedTimeToleranceAfter = tolerance
            var last: CIImage?
            for index in 0..<frames {
                try Task.checkCancellation()
                let time = CMTime(seconds: (Double(index) + 0.5) * step, preferredTimescale: 600)
                if let image = try? await generator.image(at: time).image {
                    let composed = compose(CIImage(cgImage: image))
                    try autoreleasepool {
                        try append(composed, 1)
                    }
                    last = composed
                } else if let last {
                    // 取り出せなかったコマは、ひとつ前のコマで埋めて長さを保つ
                    try append(last, 1)
                }
            }
            return
        }

        let reader = try AVAssetReader(asset: asset)
        let output = AVAssetReaderTrackOutput(track: track, outputSettings: [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA
        ])
        output.alwaysCopiesSampleData = false
        guard reader.canAdd(output) else { return }
        reader.add(output)
        guard reader.startReading() else { return }
        defer { reader.cancelReading() }

        // 元の時刻 t のコマを、出力の何コマ目まで使うか決めて書き込む（遅い動画は同じコマをくり返す）
        var written = 0
        var last: CIImage?
        while written < frames {
            try Task.checkCancellation()
            guard let sample = output.copyNextSampleBuffer() else { break }
            guard let pixelBuffer = CMSampleBufferGetImageBuffer(sample) else { continue }
            let seconds = CMSampleBufferGetPresentationTimeStamp(sample).seconds
            let target = min(frames, Int((seconds / sourceDuration) * Double(frames)) + 1)
            guard target > written else { continue }
            try autoreleasepool {
                let image = compose(CIImage(cvPixelBuffer: pixelBuffer))
                try append(image, target - written)
                last = image
            }
            written = target
        }
        // 最後のほうのコマが足りなければ、最後のコマで埋める
        if written < frames, let last {
            try append(last, frames - written)
        }
    }

    private static func firstImage(of url: URL) async -> CIImage? {
        let generator = AVAssetImageGenerator(asset: AVURLAsset(url: url))
        guard let image = try? await generator.image(at: .zero).image else { return nil }
        return CIImage(cgImage: image)
    }

    // 動画を枠に収め、余白は同じ映像をぼかして暗くしたもので埋める
    // zoom が 1 より大きいと、そのぶん寄せて、はみ出したところは切る（枠いっぱいより大きくはしない）
    private static func fitted(_ source: CIImage, canvasSize: CGSize, zoom: CGFloat = 1) -> CIImage {
        let extent = source.extent
        guard extent.width > 0, extent.height > 0 else { return source }
        let bounds = CGRect(origin: .zero, size: canvasSize)
        let fitScale = min(canvasSize.width / extent.width, canvasSize.height / extent.height)
        let fillScale = max(canvasSize.width / extent.width, canvasSize.height / extent.height)
        let foreground = place(source, scale: min(fitScale * max(zoom, 1), fillScale), canvasSize: canvasSize)

        // 縦横比がほぼ同じなら余白は出ない
        let sourceRatio = extent.width / extent.height
        let canvasRatio = canvasSize.width / canvasSize.height
        if abs(sourceRatio - canvasRatio) < 0.01 {
            return foreground.cropped(to: bounds)
        }
        return foreground.composited(over: blurredBackground(source, canvasSize: canvasSize, darken: -0.12)).cropped(to: bounds)
    }

    // 縦と横が逆か（正方形に近いものは逆にしない）
    static func isOtherOrientation(_ size: CGSize, canvasSize: CGSize) -> Bool {
        guard size.width > 0, size.height > 0 else { return false }
        let ratio = size.width / size.height
        guard abs(ratio - 1) > 0.1 else { return false }
        return (ratio > 1) != (canvasSize.width > canvasSize.height)
    }

    // 向きが逆の動画を、枠に合わせる。
    // 縦の動画を横の Vlog に：枠いっぱいに広げて上下を切る。手元と机が残るよう下寄りにする（顔は上のほうにあることが多い）。
    // 横の動画を縦の Vlog に：枠いっぱいだと横幅の真ん中 1/3 しか残らず、顔ばかりに寄ってしまう。
    //   そこで収めた大きさから少しだけ寄せ（landscapeZoom 倍）、左右を少し切って、上下の余白はぼかした映像で埋める
    private static func filled(_ source: CIImage, canvasSize: CGSize) -> CIImage {
        let extent = source.extent
        guard extent.width > 0, extent.height > 0 else { return source }
        if extent.width / extent.height > canvasSize.width / canvasSize.height {
            return fitted(source, canvasSize: canvasSize, zoom: landscapeZoom)
        }
        let scale = max(canvasSize.width / extent.width, canvasSize.height / extent.height)
        let scaled = source.transformed(by: CGAffineTransform(scaleX: scale, y: scale))
        let dx = (canvasSize.width - scaled.extent.width) / 2 - scaled.extent.minX
        // CIImage は下が原点。はみ出す分（負）の 1/4 だけ下げる＝下から 3/4 を残すあたり
        let overflowY = canvasSize.height - scaled.extent.height
        let dy = overflowY * cropAnchorFromBottom - scaled.extent.minY
        return scaled.transformed(by: CGAffineTransform(translationX: dx, y: dy)).cropped(to: CGRect(origin: .zero, size: canvasSize))
    }

    // 上下を切るときに、どこを残すか（0 は下端に合わせる、0.5 は真ん中）
    static let cropAnchorFromBottom: CGFloat = 0.2
    // 横の動画を縦の Vlog に入れるとき、収めた大きさから何倍に寄せるか（1.5 倍で横幅の約 2/3 が残る）
    static let landscapeZoom: CGFloat = 1.5

    // その期間に多い向き（同じ数なら縦）。動画の大きさの一覧から決める
    static func majorityOrientation(_ sizes: [CGSize]) -> WeeklyVlogOrientation {
        let landscape = sizes.filter { $0.width > $0.height * 1.1 }.count
        let portrait = sizes.filter { $0.height > $0.width * 1.1 }.count
        return landscape > portrait ? .landscape : .portrait
    }

    // ぼかしは小さく縮めてからかけて、計算を軽くする
    private static func blurredBackground(_ source: CIImage, canvasSize: CGSize, darken: Double) -> CIImage {
        let extent = source.extent
        let bounds = CGRect(origin: .zero, size: canvasSize)
        guard extent.width > 0, extent.height > 0 else { return CIImage(color: .black).cropped(to: bounds) }
        let reduction: CGFloat = 0.25
        let fillScale = max(canvasSize.width / extent.width, canvasSize.height / extent.height) * reduction
        let small = CGSize(width: canvasSize.width * reduction, height: canvasSize.height * reduction)
        return place(source, scale: fillScale, canvasSize: small)
            .clampedToExtent()
            .applyingFilter("CIGaussianBlur", parameters: [kCIInputRadiusKey: 12])
            .applyingFilter("CIColorControls", parameters: [
                kCIInputBrightnessKey: darken,
                kCIInputSaturationKey: 0.9
            ])
            .transformed(by: CGAffineTransform(scaleX: 1 / reduction, y: 1 / reduction))
            .cropped(to: bounds)
    }

    private static func place(_ image: CIImage, scale: CGFloat, canvasSize: CGSize) -> CIImage {
        let scaled = image.transformed(by: CGAffineTransform(scaleX: scale, y: scale))
        let dx = (canvasSize.width - scaled.extent.width) / 2 - scaled.extent.minX
        let dy = (canvasSize.height - scaled.extent.height) / 2 - scaled.extent.minY
        return scaled.transformed(by: CGAffineTransform(translationX: dx, y: dy))
    }

    // MARK: - 文字

    // 背景が透明な、動画と同じサイズの文字の画像。透かしもここで入れる
    private static func textImage(canvasSize: CGSize, options: WeeklyVlogOptions, draw: (CGRect) -> Void) -> CIImage? {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = false
        let rect = CGRect(origin: .zero, size: canvasSize)
        let image = UIGraphicsImageRenderer(size: canvasSize, format: format).image { _ in
            draw(rect)
            if options.showsWatermark {
                drawWatermark(in: rect)
            }
        }
        return image.cgImage.map { CIImage(cgImage: $0) }
    }

    private static func shadow(base: CGFloat) -> NSShadow {
        let shadow = NSShadow()
        shadow.shadowColor = UIColor.black.withAlphaComponent(0.35)
        shadow.shadowBlurRadius = base * 0.018
        shadow.shadowOffset = .zero
        return shadow
    }

    private static func drawTitle(headline: String, detail: String, font: OverlayFont, in rect: CGRect) {
        let base = min(rect.width, rect.height)
        let paragraph = NSMutableParagraphStyle()
        paragraph.alignment = .center
        let headlineSize = base * 0.085
        let primary = NSAttributedString(string: headline, attributes: [
            .font: font.uiFont(size: headlineSize),
            .foregroundColor: UIColor.white,
            .shadow: shadow(base: base),
            .paragraphStyle: paragraph,
            .kern: font == .wide ? headlineSize * 0.02 : 0
        ])
        let secondary = NSAttributedString(string: detail, attributes: [
            .font: font.uiFont(size: base * 0.045),
            .foregroundColor: UIColor.white.withAlphaComponent(0.92),
            .shadow: shadow(base: base),
            .paragraphStyle: paragraph
        ])
        let primaryHeight = primary.boundingRect(with: rect.size, options: .usesLineFragmentOrigin, context: nil).height
        let secondaryHeight = secondary.boundingRect(with: rect.size, options: .usesLineFragmentOrigin, context: nil).height
        let gap = base * 0.02
        let top = (rect.height - primaryHeight - gap - secondaryHeight) / 2
        primary.draw(in: CGRect(x: 0, y: top, width: rect.width, height: primaryHeight))
        secondary.draw(in: CGRect(x: 0, y: top + primaryHeight + gap, width: rect.width, height: secondaryHeight))
    }

    private static let dayFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = .autoupdatingCurrent
        formatter.setLocalizedDateFormatFromTemplate("MdE")
        return formatter
    }()

    private static let timeFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = .autoupdatingCurrent
        formatter.setLocalizedDateFormatFromTemplate("jmm")
        return formatter
    }()

    // 左上の1行目。1日ぶんなら「14:00–15:30」、それ以外は「10/14(火)」
    // 時間帯は撮影した時刻（2.3 から記録に残す）で出す。勉強時間はポモドーロの休憩や離席を除いた長さなので、そこから始めた時刻を戻すとずれる
    // 撮影した時刻がない古い記録は、記録の日時だけを出す
    static func clipHeadline(date: Date, startedAt: Date? = nil, endedAt: Date? = nil, showsTimeOfDay: Bool) -> String {
        guard showsTimeOfDay else { return dayFormatter.string(from: date) }
        if let startedAt, let endedAt, endedAt > startedAt {
            return "\(timeFormatter.string(from: startedAt))–\(timeFormatter.string(from: endedAt))"
        }
        if let startedAt {
            return L10n.format("%@から", timeFormatter.string(from: startedAt))
        }
        return timeFormatter.string(from: date)
    }

    // 左上の2行目。「数学 · 1時間30分」（休憩は「休憩 · 30分」）。教科が空なら勉強時間だけ。どちらも出さないなら nil
    // 休憩の「休憩」は教科とは別に、showsBreak で出すかを決める
    static func clipDetail(subject: String, studySeconds: Int, isBreak: Bool = false, labels: VlogClipLabels = VlogClipLabels()) -> String? {
        var parts: [String] = []
        let showsName = isBreak ? labels.showsBreak : labels.showsSubject
        if showsName && !subject.isEmpty { parts.append(subject) }
        if labels.showsDuration { parts.append(durationText(studySeconds)) }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

    // 左上に「10/14(火)」（1日ぶんなら「14:00–15:30」）と、教科・勉強時間（休憩なら「休憩 · 30分」）
    static func monthKey(_ date: Date) -> String {
        let parts = Calendar.current.dateComponents([.year, .month], from: date)
        return String(format: "%04d-%02d", parts.year ?? 0, parts.month ?? 0)
    }

    private static let monthFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = .autoupdatingCurrent
        formatter.setLocalizedDateFormatFromTemplate("MMMM")
        return formatter
    }()

    private static let badgeMonthFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = .autoupdatingCurrent
        formatter.setLocalizedDateFormatFromTemplate("MMM")
        return formatter
    }()

    // 右上の日付の札（カレンダーの1枚）。上に月、下に大きく日
    private static func drawDateBadge(date: Date, font: OverlayFont, in rect: CGRect) {
        let base = min(rect.width, rect.height)
        let margin = base * 0.06
        let width = base * 0.15
        let top = rect.height > rect.width ? rect.height * 0.1 : margin
        let header = width * 0.3
        let box = CGRect(x: rect.width - margin - width, y: top, width: width, height: width * 1.05)
        let path = UIBezierPath(roundedRect: box, cornerRadius: width * 0.14)
        UIColor.white.withAlphaComponent(0.92).setFill()
        path.fill()
        // 上の帯（月）
        let headerRect = CGRect(x: box.minX, y: box.minY, width: box.width, height: header)
        UIGraphicsGetCurrentContext()?.saveGState()
        path.addClip()
        UIColor(red: 0.85, green: 0.33, blue: 0.31, alpha: 0.95).setFill()
        UIBezierPath(rect: headerRect).fill()
        UIGraphicsGetCurrentContext()?.restoreGState()

        let center = NSMutableParagraphStyle()
        center.alignment = .center
        let month = NSAttributedString(string: badgeMonthFormatter.string(from: date), attributes: [
            .font: font.uiFont(size: header * 0.62),
            .foregroundColor: UIColor.white,
            .paragraphStyle: center
        ])
        let monthHeight = month.boundingRect(with: headerRect.size, options: .usesLineFragmentOrigin, context: nil).height
        month.draw(in: CGRect(x: headerRect.minX, y: headerRect.midY - monthHeight / 2, width: headerRect.width, height: monthHeight))

        let day = NSAttributedString(string: "\(Calendar.current.component(.day, from: date))", attributes: [
            .font: font.uiFont(size: width * 0.48),
            .foregroundColor: UIColor(white: 0.15, alpha: 1),
            .paragraphStyle: center
        ])
        let dayArea = CGRect(x: box.minX, y: headerRect.maxY, width: box.width, height: box.maxY - headerRect.maxY)
        let dayHeight = day.boundingRect(with: dayArea.size, options: .usesLineFragmentOrigin, context: nil).height
        day.draw(in: CGRect(x: dayArea.minX, y: dayArea.midY - dayHeight / 2, width: dayArea.width, height: dayHeight))
    }

    // 1年の Vlog の左上：「1月」と、その月の勉強時間
    private static func drawMonthLabel(date: Date, study: Int, labels: VlogClipLabels, font: OverlayFont, in rect: CGRect) {
        let base = min(rect.width, rect.height)
        let margin = base * 0.06
        let size = base * 0.05
        var y = rect.height > rect.width ? rect.height * 0.1 : margin
        if labels.showsWhen {
            let month = NSAttributedString(string: monthFormatter.string(from: date), attributes: [
                .font: font.uiFont(size: size),
                .foregroundColor: UIColor.white,
                .shadow: shadow(base: base),
                .kern: font == .wide ? size * 0.02 : 0
            ])
            month.draw(at: CGPoint(x: margin, y: y))
            y += month.size().height + base * 0.008
        }
        if labels.showsDuration {
            let total = NSAttributedString(string: durationText(study), attributes: [
                .font: font.uiFont(size: base * 0.032),
                .foregroundColor: UIColor.white.withAlphaComponent(0.9),
                .shadow: shadow(base: base)
            ])
            total.draw(at: CGPoint(x: margin, y: y))
        }
    }

    // 出さないと選んだ行は描かず、残った行を上に詰める
    private static func drawClipLabel(_ clip: WeeklyVlogClip, showsTimeOfDay: Bool, labels: VlogClipLabels, font: OverlayFont, in rect: CGRect) {
        let base = min(rect.width, rect.height)
        let margin = base * 0.06
        let dateSize = base * 0.05
        // 縦長は上の UI と重ならないよう少し下げる
        var y = rect.height > rect.width ? rect.height * 0.1 : margin
        if labels.showsWhen {
            let dateText = NSAttributedString(string: clipHeadline(date: clip.date, startedAt: clip.startedAt, endedAt: clip.endedAt, showsTimeOfDay: showsTimeOfDay), attributes: [
                .font: font.uiFont(size: dateSize),
                .foregroundColor: UIColor.white,
                .shadow: shadow(base: base),
                .kern: font == .wide ? dateSize * 0.02 : 0
            ])
            dateText.draw(at: CGPoint(x: margin, y: y))
            y += dateText.size().height + base * 0.008
        }
        if let detail = clipDetail(subject: clip.subject, studySeconds: clip.studySeconds, isBreak: clip.isBreak, labels: labels) {
            let studyText = NSAttributedString(string: detail, attributes: [
                .font: font.uiFont(size: base * 0.032),
                .foregroundColor: UIColor.white.withAlphaComponent(0.9),
                .shadow: shadow(base: base)
            ])
            studyText.draw(at: CGPoint(x: margin, y: y))
        }
    }

    // 下のほうの真ん中に、角の丸い帯で一言（SNS のボタンと重ならない高さ）
    private static func drawCaption(_ caption: String, font: OverlayFont, in rect: CGRect) {
        let base = min(rect.width, rect.height)
        let size = base * 0.045
        let paragraph = NSMutableParagraphStyle()
        paragraph.alignment = .center
        let text = NSAttributedString(string: caption, attributes: [
            .font: font.uiFont(size: size),
            .foregroundColor: UIColor.white,
            .paragraphStyle: paragraph
        ])
        let maxWidth = rect.width * 0.86
        let textSize = text.boundingRect(with: CGSize(width: maxWidth, height: rect.height), options: .usesLineFragmentOrigin, context: nil).size
        let padding = CGSize(width: size * 0.8, height: size * 0.45)
        let box = CGRect(
            x: (rect.width - textSize.width) / 2 - padding.width,
            y: rect.height * (rect.height > rect.width ? 0.74 : 0.8) - padding.height,
            width: textSize.width + padding.width * 2,
            height: textSize.height + padding.height * 2
        )
        UIColor.black.withAlphaComponent(0.45).setFill()
        UIBezierPath(roundedRect: box, cornerRadius: box.height / 2).fill()
        text.draw(in: CGRect(x: box.minX + padding.width, y: box.minY + padding.height, width: textSize.width, height: textSize.height))
    }

    private static func drawWatermark(in rect: CGRect) {
        let base = min(rect.width, rect.height)
        let system = UIFont.systemFont(ofSize: base * 0.035, weight: .regular)
        let font = system.fontDescriptor.withDesign(.serif).map { UIFont(descriptor: $0, size: system.pointSize) } ?? system
        let watermark = NSAttributedString(string: "StudyReel", attributes: [
            .font: font,
            .foregroundColor: UIColor.white.withAlphaComponent(0.8),
            .shadow: shadow(base: base)
        ])
        let size = watermark.size()
        let margin = base * 0.05
        watermark.draw(at: CGPoint(x: rect.width - size.width - margin, y: rect.height - size.height - margin))
    }

    // MARK: - BGM

    private static func addMusic(video: URL, music: URL) async throws -> URL {
        let composition = AVMutableComposition()
        let videoAsset = AVURLAsset(url: video)
        let musicAsset = AVURLAsset(url: music)
        let duration = try await videoAsset.load(.duration)
        let range = CMTimeRange(start: .zero, duration: duration)

        guard let sourceVideo = try await videoAsset.loadTracks(withMediaType: .video).first,
              let videoTrack = composition.addMutableTrack(withMediaType: .video, preferredTrackID: kCMPersistentTrackID_Invalid) else {
            throw WeeklyVlogError.failed
        }
        try videoTrack.insertTimeRange(range, of: sourceVideo, at: .zero)

        if let sourceAudio = try await musicAsset.loadTracks(withMediaType: .audio).first,
           let audioTrack = composition.addMutableTrack(withMediaType: .audio, preferredTrackID: kCMPersistentTrackID_Invalid) {
            let musicDuration = try await musicAsset.load(.duration)
            let audioRange = CMTimeRange(start: .zero, duration: CMTimeMinimum(duration, musicDuration))
            try audioTrack.insertTimeRange(audioRange, of: sourceAudio, at: .zero)
        }

        guard let session = AVAssetExportSession(asset: composition, presetName: AVAssetExportPresetHighestQuality) else {
            throw WeeklyVlogError.failed
        }
        let outputURL = FileManager.default.temporaryDirectory.appendingPathComponent("StudyReel-Week-\(UUID().uuidString.prefix(8)).mp4")
        try await session.export(to: outputURL, as: .mp4)
        return outputURL
    }
}
