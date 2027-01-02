import AVFoundation
import CoreImage
import CryptoKit
import Foundation

// 3.0：期間ごとの Reel の素材（Issue #45「階層的フレーム集約」）
//
// Vlog を作るたびにアプリ内の動画を全部読み直すのをやめ、日ごとに短い素材を作っておく。
// - 素材は「日」ごとに、その日の勉強の記録（休憩は除く）から決まったコマ数だけ取り出す
//   週間用 120コマ（30fps で4秒）、月間用 60コマ（2秒）、年間用 30コマ（1秒。80日撮ると1日あたり約1秒になるので、元の動画を開かずに済む長さ）
// - コマは、記録の真ん中あたりから「続けて」取る（間を空けて取ると場面が飛んで、何をしているか分からないので）
// - 月間・年間は、週の素材からではなく日の素材から作る（週は月をまたぐので、月の区切りが合わない）
// - 1日のコマは、その日の記録に勉強時間の割合で配る。記録ごとに1本の短い動画にする（縦横が混ざってもそのまま使える）
// - 記録を足す・直す・消すと、その日の「版」（revision）が変わるので作り直す。元の動画が消えても、作った素材は残る
// - 素材はモザイクをかけて書き出した動画（アプリ内に残したもの）から取る。素の映像は使わない
// - 週間用は3週間で、月間用は約13か月で消す。年間用は残す（CI で実測して見直す）
enum ReelTier: String, CaseIterable, Codable, Sendable {
    case week
    case month
    case year

    static let frameRate: Int32 = 30

    // 1日に使うコマ数
    var framesPerDay: Int {
        switch self {
        case .week: return 120
        case .month: return 60
        case .year: return 30
        }
    }

    // この日数より前の素材は消す。nil は消さない
    var keepDays: Int? {
        switch self {
        case .week: return 21
        case .month: return 400
        case .year: return nil
        }
    }

    // 版に混ぜる。コマ数や取り方を変えたら、前の素材を作り直させる
    var recipe: String {
        "\(rawValue)-\(framesPerDay)-contiguous-v2"
    }

    // 素材の大きさ（長い辺）。書き出す Vlog は 1080p なので、少し小さくして容量を抑える
    var maxDimension: CGFloat {
        self == .week ? 1280 : 960
    }

    var bitRate: Int {
        self == .week ? 2_500_000 : 1_500_000
    }
}

// 素材を作るもとの記録。SwiftData のモデルは別スレッドに渡せないので、必要な値だけ取り出す
struct ReelSource: Equatable, Sendable {
    let sessionID: UUID
    let date: Date
    let studySeconds: Int
    let subject: String
    let videoFileName: String
    let startedAt: Date?
    let endedAt: Date?

    init?(session: StudySession) {
        guard !session.isBreak, let name = session.videoFileName else { return nil }
        sessionID = session.id
        date = session.date
        studySeconds = session.duration
        subject = session.subject.trimmingCharacters(in: .whitespacesAndNewlines)
        videoFileName = name
        startedAt = session.startedAt
        endedAt = session.endedAt
    }

    init(sessionID: UUID, date: Date, studySeconds: Int, subject: String, videoFileName: String, startedAt: Date? = nil, endedAt: Date? = nil) {
        self.sessionID = sessionID
        self.date = date
        self.studySeconds = studySeconds
        self.subject = subject
        self.videoFileName = videoFileName
        self.startedAt = startedAt
        self.endedAt = endedAt
    }
}

// 1本の素材（1つの記録から取り出したコマ）
struct ReelMaterialItem: Codable, Equatable, Sendable {
    let sessionID: UUID
    let fileName: String
    let date: Date
    let studySeconds: Int
    let subject: String
    let startedAt: Date?
    let endedAt: Date?
    let frames: Int
}

// 1日ぶんの素材の目録
struct ReelMaterialDay: Codable, Equatable, Sendable {
    let day: String
    let tier: ReelTier
    let revision: String
    let items: [ReelMaterialItem]
}

enum ReelMaterialPlan {
    // 日付の名前（端末のタイムゾーンでの日付。日をまたいだ記録は、記録の日時の日に入れる）
    static func dayKey(_ date: Date, calendar: Calendar = .current) -> String {
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
    }

    // その日の記録の版。記録・長さ・動画・教科のどれかが変われば変わる
    static func revision(_ sources: [ReelSource], recipe: String = "") -> String {
        let text = recipe + "\n" + sources
            .sorted { $0.sessionID.uuidString < $1.sessionID.uuidString }
            .map { "\($0.sessionID.uuidString)|\($0.studySeconds)|\($0.videoFileName)|\($0.subject)" }
            .joined(separator: "\n")
        return SHA256.hash(data: Data(text.utf8)).map { String(format: "%02x", $0) }.joined()
    }

    // 1日のコマを、勉強時間の割合で記録に配る（最大剰余法）。コマが記録より少ないときは、長い記録から1コマずつ
    static func allocate(frames total: Int, weights: [Int]) -> [Int] {
        guard !weights.isEmpty, total > 0 else { return weights.map { _ in 0 } }
        let safe = weights.map { max($0, 1) }
        if total < safe.count {
            let order = safe.indices.sorted { safe[$0] != safe[$1] ? safe[$0] > safe[$1] : $0 < $1 }
            var result = safe.map { _ in 0 }
            for index in order.prefix(total) { result[index] = 1 }
            return result
        }
        // まず1コマずつ配ってから、残りを割合で
        let rest = total - safe.count
        let sum = Double(safe.reduce(0, +))
        let exact = safe.map { Double(rest) * Double($0) / sum }
        var result = exact.map { Int($0) + 1 }
        var left = total - result.reduce(0, +)
        let order = exact.indices.sorted {
            let a = exact[$0] - floor(exact[$0]), b = exact[$1] - floor(exact[$1])
            return a != b ? a > b : $0 < $1
        }
        for index in order where left > 0 {
            result[index] += 1
            left -= 1
        }
        return result
    }

    // 動画の中から取り出す時刻（均等に並べ、端は避ける）
    static func sampleTimes(count: Int, duration: Double) -> [Double] {
        guard count > 0, duration > 0 else { return [] }
        let step = duration / Double(count)
        return (0..<count).map { (Double($0) + 0.5) * step }
    }

    // 真ん中あたりから、続いたコマの時刻（動画が短くて足りないときは、全体から均等に）
    static func contiguousTimes(count: Int, duration: Double, frameRate: Double) -> [Double] {
        guard count > 0, duration > 0 else { return [] }
        let step = 1 / max(frameRate, 1)
        let span = Double(count) * step
        guard span < duration else { return sampleTimes(count: count, duration: duration) }
        let start = (duration - span) / 2
        return (0..<count).map { start + (Double($0) + 0.5) * step }
    }

    // 3.1：普通の速さで撮ったところがあれば、そこから始めて、続きのタイムラプスへつなぐ（氷を置く → 溶けていく）
    // 普通の速さの分は全体の6割まで。なければ nil（これまでどおり真ん中から取る）
    static func momentTimes(count: Int, duration: Double, moments: [ClosedRange<Double>]) -> [Double]? {
        guard count > 0, let moment = moments.first else { return nil }
        let length = moment.upperBound - moment.lowerBound
        let real = min(Int(length * 30), Int((Double(count) * 0.6).rounded(.up)))
        guard real > 0 else { return nil }
        // 長いときは終わりのほうを使う（続きのタイムラプスにつながる）
        let start = moment.upperBound - Double(real) / 30
        let first = (0..<real).map { start + (Double($0) + 0.5) / 30 }
        let rest = count - real
        let left = max(0, duration - moment.upperBound)
        let step = min(TimelapseClock.frameDuration, left / Double(max(rest, 1)))
        let after = (0..<rest).map { moment.upperBound + (Double($0) + 0.5) * step }
        return first + after
    }
}

enum ReelMaterialError: Error {
    case unreadable
    case writeFailed
}

// 素材の作成と保存。1度に1日ずつ、順番に作る（重い処理を重ねない）
actor ReelMaterialStore {
    static let shared = ReelMaterialStore()

    private let fileManager = FileManager.default
    private let context = CIContext(options: [.cacheIntermediates: false])
    // 重い処理（素材づくり）は1度に1つだけ。actor は await の間にほかの呼び出しが入れるので、順番待ちを自分で持つ
    private var isBuilding = false
    private var waiters: [CheckedContinuation<Void, Never>] = []

    private func acquire() async {
        guard isBuilding else {
            isBuilding = true
            return
        }
        await withCheckedContinuation { waiters.append($0) }
    }

    private func release() {
        if waiters.isEmpty {
            isBuilding = false
        } else {
            waiters.removeFirst().resume()
        }
    }

    static var root: URL {
        let url = MediaStore.directory.appendingPathComponent("ReelMaterials", isDirectory: true)
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    static func folder(_ tier: ReelTier, day: String) -> URL {
        root.appendingPathComponent(tier.rawValue, isDirectory: true).appendingPathComponent(day, isDirectory: true)
    }

    static func indexURL(_ tier: ReelTier, day: String) -> URL {
        folder(tier, day: day).appendingPathComponent("index.json")
    }

    static func fileURL(_ tier: ReelTier, item: ReelMaterialItem, day: String) -> URL {
        folder(tier, day: day).appendingPathComponent(item.fileName)
    }

    // 作ってある素材（作り直しが要るかは見ない）
    static func stored(_ tier: ReelTier, day: String) -> ReelMaterialDay? {
        guard let data = try? Data(contentsOf: indexURL(tier, day: day)) else { return nil }
        return try? JSONDecoder().decode(ReelMaterialDay.self, from: data)
    }

    // その年に素材がある日の数（ホームの「○日分」に使う）
    static func collectedDays(year: Int) -> Int {
        let folder = root.appendingPathComponent(ReelTier.year.rawValue, isDirectory: true)
        let names = (try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? []
        // 作りかけ（.building）や入れ替え中（.old）のフォルダは数えない
        return names.filter { $0.count == 10 && $0.hasPrefix(String(format: "%04d-", year)) }.count
    }

    // その日の素材を返す。版が変わっていれば作り直し、記録がなくなっていれば消す
    func material(_ tier: ReelTier, day: String, sources: [ReelSource]) async -> ReelMaterialDay? {
        let usable = sources.filter { MediaStore.videoURL(named: $0.videoFileName) != nil }
        let existing = Self.stored(tier, day: day)
        if usable.isEmpty {
            // 元の動画はもうないが、前に作った素材がある日は、そのまま使う（動画を消しても Reel に残る）。
            // ただし記録そのものを消した分は使わない
            guard let existing else { return nil }
            return existing.filtered(keeping: Set(sources.map(\.sessionID)))
        }
        let revision = ReelMaterialPlan.revision(usable, recipe: tier.recipe)
        if let existing, existing.revision == revision, existing.allFilesExist(tier: tier) {
            return existing
        }
        await acquire()
        defer { release() }
        // 順番を待っている間に、ほかの呼び出しが同じ日を作り終えているかもしれない
        if let done = Self.stored(tier, day: day), done.revision == revision, done.allFilesExist(tier: tier) {
            return done
        }
        do {
            return try await build(tier, day: day, sources: usable, revision: revision)
        } catch {
            print("❌ reel material \(tier.rawValue) \(day): \(error)")
            return Self.stored(tier, day: day)
        }
    }

    // 3.1：待たせずに使える素材だけを返す。まだ作っていなくても、元の動画が残っていれば nil（元の動画から見せればよい）
    func readyMaterial(_ tier: ReelTier, day: String, sources: [ReelSource]) async -> ReelMaterialDay? {
        let usable = sources.filter { MediaStore.videoURL(named: $0.videoFileName) != nil }
        if !usable.isEmpty, usable.count == sources.count {
            guard let existing = Self.stored(tier, day: day),
                  existing.revision == ReelMaterialPlan.revision(usable, recipe: tier.recipe),
                  existing.allFilesExist(tier: tier) else { return nil }
            return existing
        }
        return await material(tier, day: day, sources: sources)
    }

    // 記録を消したときは、その記録の素材も消す（顔が映っているかもしれない映像を残さない）
    func forget(sessionID: UUID, date: Date) {
        let day = ReelMaterialPlan.dayKey(date)
        for tier in ReelTier.allCases {
            guard let stored = Self.stored(tier, day: day) else { continue }
            let kept = stored.items.filter { $0.sessionID != sessionID }
            for item in stored.items where item.sessionID == sessionID {
                try? fileManager.removeItem(at: Self.fileURL(tier, item: item, day: day))
            }
            if kept.isEmpty {
                try? fileManager.removeItem(at: Self.folder(tier, day: day))
            } else {
                // 版を空にして、次に使うときに作り直させる
                write(ReelMaterialDay(day: day, tier: tier, revision: "", items: kept))
            }
        }
    }

    // 古い週間用の素材を消す
    func cleanUp(now: Date = Date(), calendar: Calendar = .current) {
        for tier in ReelTier.allCases {
            guard let keepDays = tier.keepDays,
                  let limit = calendar.date(byAdding: .day, value: -keepDays, to: now) else { continue }
            let limitKey = ReelMaterialPlan.dayKey(limit, calendar: calendar)
            let folder = Self.root.appendingPathComponent(tier.rawValue, isDirectory: true)
            for name in (try? fileManager.contentsOfDirectory(atPath: folder.path)) ?? [] where name < limitKey {
                try? fileManager.removeItem(at: folder.appendingPathComponent(name))
            }
        }
    }

    // MARK: - 作る

    private func build(_ tier: ReelTier, day: String, sources: [ReelSource], revision: String) async throws -> ReelMaterialDay {
        let folder = Self.folder(tier, day: day)
        // 新しい素材ができるまで、前の素材は消さない。できたら入れ替える
        let staging = folder.deletingLastPathComponent().appendingPathComponent("\(day).building", isDirectory: true)
        try? fileManager.removeItem(at: staging)
        try fileManager.createDirectory(at: staging, withIntermediateDirectories: true)

        let ordered = sources.sorted { $0.date < $1.date }
        let counts = ReelMaterialPlan.allocate(frames: tier.framesPerDay, weights: ordered.map(\.studySeconds))
        var items: [ReelMaterialItem] = []
        do {
            for (source, count) in zip(ordered, counts) where count > 0 {
                try Task.checkCancellation()
                guard let url = MediaStore.videoURL(named: source.videoFileName) else { continue }
                let name = "\(source.sessionID.uuidString).mov"
                let written = try await writeFrames(from: url, count: count, tier: tier, to: staging.appendingPathComponent(name))
                guard written > 0 else { continue }
                items.append(ReelMaterialItem(
                    sessionID: source.sessionID,
                    fileName: name,
                    date: source.date,
                    studySeconds: source.studySeconds,
                    subject: source.subject,
                    startedAt: source.startedAt,
                    endedAt: source.endedAt,
                    frames: written
                ))
            }
        } catch {
            try? fileManager.removeItem(at: staging)
            throw error
        }

        let material = ReelMaterialDay(day: day, tier: tier, revision: revision, items: items)
        let data = try JSONEncoder().encode(material)
        try data.write(to: staging.appendingPathComponent("index.json"), options: .atomic)
        // 入れ替え。前の素材は、新しい素材を置いてから消す
        let old = folder.deletingLastPathComponent().appendingPathComponent("\(day).old", isDirectory: true)
        try? fileManager.removeItem(at: old)
        if fileManager.fileExists(atPath: folder.path) {
            try fileManager.moveItem(at: folder, to: old)
        }
        try fileManager.moveItem(at: staging, to: folder)
        try? fileManager.removeItem(at: old)
        return material
    }

    // 動画から均等にコマを取り出して、30fps の短い動画にする。書けたコマ数を返す
    private func writeFrames(from source: URL, count: Int, tier: ReelTier, to output: URL) async throws -> Int {
        let asset = AVURLAsset(url: source)
        let duration = (try? await asset.load(.duration))?.seconds ?? 0
        guard duration.isFinite, duration > 0 else { return 0 }
        var sourceRate = 10.0
        var moments: [ClosedRange<Double>] = []
        if let track = try? await asset.loadTracks(withMediaType: .video).first {
            if let rate = try? await track.load(.nominalFrameRate), rate > 0 { sourceRate = Double(rate) }
            moments = await WeeklyVlogMaker.realTimeMoments(asset: asset, track: track)
        }
        let times = ReelMaterialPlan.momentTimes(count: count, duration: duration, moments: moments)
            ?? ReelMaterialPlan.contiguousTimes(count: count, duration: duration, frameRate: sourceRate)

        let generator = AVAssetImageGenerator(asset: asset)
        generator.appliesPreferredTrackTransform = true
        generator.maximumSize = CGSize(width: tier.maxDimension, height: tier.maxDimension)
        // 続いたコマを取るので、ずれは1コマの半分まで
        let gap = zip(times.dropFirst(), times).map { $0 - $1 }.min() ?? duration
        let tolerance = CMTime(seconds: max(0.01, gap / 2), preferredTimescale: 600)
        generator.requestedTimeToleranceBefore = tolerance
        generator.requestedTimeToleranceAfter = tolerance

        var writer: AVAssetWriter?
        var input: AVAssetWriterInput?
        var adaptor: AVAssetWriterInputPixelBufferAdaptor?
        var size = CGSize.zero
        var written = 0
        let colorSpace = CGColorSpaceCreateDeviceRGB()

        defer {
            if writer?.status == .writing { writer?.cancelWriting() }
        }

        for time in times {
            try Task.checkCancellation()
            guard let image = try? await generator.image(at: CMTime(seconds: time, preferredTimescale: 600)).image else { continue }
            if writer == nil {
                // 最初のコマの大きさで書く（偶数にそろえる）
                size = CGSize(width: CGFloat(image.width / 2 * 2), height: CGFloat(image.height / 2 * 2))
                let newWriter = try AVAssetWriter(outputURL: output, fileType: .mov)
                let newInput = AVAssetWriterInput(mediaType: .video, outputSettings: [
                    AVVideoCodecKey: AVVideoCodecType.hevc,
                    AVVideoWidthKey: Int(size.width),
                    AVVideoHeightKey: Int(size.height),
                    AVVideoCompressionPropertiesKey: [AVVideoAverageBitRateKey: tier.bitRate]
                ])
                newInput.expectsMediaDataInRealTime = false
                let newAdaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: newInput, sourcePixelBufferAttributes: [
                    kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
                    kCVPixelBufferWidthKey as String: Int(size.width),
                    kCVPixelBufferHeightKey as String: Int(size.height)
                ])
                guard newWriter.canAdd(newInput) else { throw ReelMaterialError.writeFailed }
                newWriter.add(newInput)
                guard newWriter.startWriting() else { throw ReelMaterialError.writeFailed }
                newWriter.startSession(atSourceTime: .zero)
                writer = newWriter
                input = newInput
                adaptor = newAdaptor
            }
            guard let input, let adaptor, let pool = adaptor.pixelBufferPool else { throw ReelMaterialError.writeFailed }
            var buffer: CVPixelBuffer?
            CVPixelBufferPoolCreatePixelBuffer(kCFAllocatorDefault, pool, &buffer)
            guard let buffer else { throw ReelMaterialError.writeFailed }
            // 縦横が途中で変わっても、最初の大きさに収める
            var frame = CIImage(cgImage: image)
            if frame.extent.size != size {
                let scale = min(size.width / frame.extent.width, size.height / frame.extent.height)
                frame = frame.transformed(by: CGAffineTransform(scaleX: scale, y: scale))
            }
            context.render(frame, to: buffer, bounds: CGRect(origin: .zero, size: size), colorSpace: colorSpace)
            while !input.isReadyForMoreMediaData {
                try Task.checkCancellation()
                try await Task.sleep(nanoseconds: 2_000_000)
            }
            guard adaptor.append(buffer, withPresentationTime: CMTime(value: Int64(written), timescale: ReelTier.frameRate)) else {
                throw ReelMaterialError.writeFailed
            }
            written += 1
        }

        guard let writer, let input, written > 0 else { return 0 }
        input.markAsFinished()
        // 長さをコマ数に合わせる（1コマだけの素材でも 1/30 秒の長さになるように）
        writer.endSession(atSourceTime: CMTime(value: Int64(written), timescale: ReelTier.frameRate))
        await writer.finishWriting()
        guard writer.status == .completed else { throw ReelMaterialError.writeFailed }
        return written
    }

    private func write(_ material: ReelMaterialDay) {
        guard let data = try? JSONEncoder().encode(material) else { return }
        try? data.write(to: Self.indexURL(material.tier, day: material.day), options: .atomic)
    }
}

extension ReelMaterialDay {
    func allFilesExist(tier: ReelTier) -> Bool {
        items.allSatisfy { FileManager.default.fileExists(atPath: ReelMaterialStore.fileURL(tier, item: $0, day: day).path) }
    }

    // 記録が消えた素材は使わない（keeping が nil なら全部使う）
    func filtered(keeping ids: Set<UUID>?) -> ReelMaterialDay? {
        guard let ids else { return self }
        let kept = items.filter { ids.contains($0.sessionID) }
        return kept.isEmpty ? nil : ReelMaterialDay(day: day, tier: tier, revision: revision, items: kept)
    }
}

// 録画中は、素材づくりなど重い処理を始めない（録画を最優先にする）
@MainActor
enum RecordingActivity {
    static var isActive = false
}

// 3.0：過去の日の素材を、空いているときに前もって作っておく。Vlog を作るときに待たないように
// - 今日の分は記録が増えていくので作らない（Vlog を作るときに作る）
// - 週間用は直近2週間、月間用は今月と先月、年間用は今年のすべての日（今ある動画から、さかのぼって作る）
// - 新しい日から順に。録画中・低電力モード・熱いときは止めて、次に開いたときに続きから
@MainActor
enum ReelMaterialPreparer {
    private static var task: Task<Void, Never>?

    static func prepare(sessions: [StudySession], now: Date = Date(), calendar: Calendar = .current) {
        // 紹介動画・スクショ用のデモ表示では作らない
        guard !DemoMode.isActive else { return }
        task?.cancel()
        let byDay = Dictionary(grouping: sessions.compactMap(ReelSource.init(session:))) { ReelMaterialPlan.dayKey($0.date, calendar: calendar) }
        let jobs = plan(days: Set(byDay.keys), now: now, calendar: calendar)
        task = Task.detached(priority: .background) {
            await ReelMaterialStore.shared.cleanUp(now: now, calendar: calendar)
            for (tier, day) in jobs {
                if Task.isCancelled { return }
                guard await canWork() else { return }
                _ = await ReelMaterialStore.shared.material(tier, day: day, sources: byDay[day] ?? [])
            }
        }
    }

    // Vlog を作るときなど、ユーザーが待っている処理を先にする
    static func cancel() {
        task?.cancel()
        task = nil
    }

    // 作る日と種類（新しい日から）
    nonisolated static func plan(days: Set<String>, now: Date, calendar: Calendar) -> [(ReelTier, String)] {
        let today = ReelMaterialPlan.dayKey(now, calendar: calendar)
        let weekFrom = calendar.date(byAdding: .day, value: -14, to: now).map { ReelMaterialPlan.dayKey($0, calendar: calendar) } ?? today
        let lastMonth = calendar.date(byAdding: .month, value: -1, to: now) ?? now
        let monthFrom = calendar.dateInterval(of: .month, for: lastMonth).map { ReelMaterialPlan.dayKey($0.start, calendar: calendar) } ?? today
        let yearFrom = calendar.dateInterval(of: .year, for: now).map { ReelMaterialPlan.dayKey($0.start, calendar: calendar) } ?? today
        var jobs: [(ReelTier, String)] = []
        for day in days.sorted(by: >) where day < today {
            if day >= weekFrom { jobs.append((.week, day)) }
            if day >= monthFrom { jobs.append((.month, day)) }
            if day >= yearFrom { jobs.append((.year, day)) }
        }
        return jobs
    }

    nonisolated static func canWork() async -> Bool {
        let info = ProcessInfo.processInfo
        if info.isLowPowerModeEnabled { return false }
        if info.thermalState.rawValue >= ProcessInfo.ThermalState.serious.rawValue { return false }
        return await MainActor.run { !RecordingActivity.isActive }
    }
}
