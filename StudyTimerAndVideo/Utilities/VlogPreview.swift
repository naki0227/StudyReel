import AVFoundation
import SwiftUI

// 3.1：Vlog に入れる場面。並べ替えと削除は、この並びを変えるだけ
struct VlogScene: Identifiable, Equatable {
    let id: String
    let clip: WeeklyVlogClip
    let seconds: Double

    static func make(clips: [WeeklyVlogClip], seconds: [Double]) -> [VlogScene] {
        var seen: [String: Int] = [:]
        return zip(clips, seconds).filter { $1 > 0 }.map { clip, seconds in
            // 同じ動画が2回出ても見分けられるように
            let path = clip.videoURL.path
            seen[path, default: 0] += 1
            return VlogScene(id: "\(path)#\(seen[path] ?? 0)", clip: clip, seconds: seconds)
        }
    }

    static func == (a: VlogScene, b: VlogScene) -> Bool {
        a.id == b.id && a.seconds == b.seconds
    }
}

// 再生中に毎回変わるもの。画面全体を描き直さないように分けてある
@MainActor
final class VlogClock: ObservableObject {
    @Published fileprivate(set) var time = 0.0
    @Published fileprivate(set) var isPlaying = false
    @Published fileprivate(set) var picture: UIImage?
    @Published fileprivate(set) var text: UIImage?
    @Published fileprivate(set) var textOpacity = 1.0
}

// 3.1：書き出す前の Vlog を、そのまま再生して見せる。
// 場面ごとのコマを小さく取り出しておき、文字は上に重ねるだけなので、並べ替えや文字の出し入れがすぐ映る。
// 絵と文字の描き方は書き出し（WeeklyVlogMaker）と同じものを使う
@MainActor
final class VlogPreview: ObservableObject {
    nonisolated static let frameRate = 15.0

    @Published private(set) var scenes: [VlogScene] = []
    // 各場面の最初のコマ（帯に並べる絵）
    @Published private(set) var posters: [String: UIImage] = [:]
    // いま映っている場面。オープニングの間は nil
    @Published private(set) var currentID: String?
    let clock = VlogClock()

    private var options: WeeklyVlogOptions?
    private var original: [VlogScene] = []
    private var history: [[VlogScene]] = []
    private var frames: [String: [Data?]] = [:]
    private var opening: [Data] = []
    private var monthTotals: [String: Int] = [:]
    private var textKey: String?
    private var loading: Task<Void, Never>?
    private var openingLoading: Task<Void, Never>?
    private var ticker: Task<Void, Never>?
    private var audio: AVAudioPlayer?
    private var track: BGMTrack = .none
    private var wantsAutoplay = true
    private var endingStep: Int?
    private lazy var endingContext = CIContext()
    private var isStopped = false

    private var scenesEnd: Double { WeeklyVlogMaker.titleSeconds + scenes.reduce(0) { $0 + $1.seconds } }
    var total: Double { scenesEnd + (options?.ending == nil ? 0 : WeeklyVlogMaker.endingSeconds) }
    var canUndo: Bool { !history.isEmpty }

    // MARK: - 場面

    // 長さだけを変えたときは、並べ替えと削除を引き継ぐ
    func load(_ newScenes: [VlogScene], options: WeeklyVlogOptions, keepsEdits: Bool) {
        var next = newScenes
        if keepsEdits, scenes.map(\.id) != original.map(\.id) {
            let order = Dictionary(uniqueKeysWithValues: scenes.enumerated().map { ($1.id, $0) })
            let removed = Set(original.map(\.id)).subtracting(order.keys)
            let kept = newScenes.filter { !removed.contains($0.id) }
            next = kept.enumerated().sorted { a, b in
                let left = order[a.element.id] ?? Int.max, right = order[b.element.id] ?? Int.max
                return left != right ? left < right : a.offset < b.offset
            }.map(\.element)
        } else {
            wantsAutoplay = true
        }
        if next.isEmpty { next = newScenes }
        history = []
        original = newScenes
        isStopped = false
        let isNewShape = self.options?.orientation != options.orientation
        if isNewShape {
            frames = [:]
            posters = [:]
        }
        if isNewShape || !keepsEdits {
            opening = []
            clock.picture = nil
        }
        self.options = options
        scenes = next
        let ids = Set(next.map(\.id))
        frames = frames.filter { ids.contains($0.key) }
        refreshText()
        if !keepsEdits { seek(to: 0) }
        rebuildOpening()
        loadFrames()
    }

    // 期間を変えたとき
    func clear() {
        stop()
        scenes = []
        original = []
        history = []
        opening = []
        currentID = nil
        clock.picture = nil
        clock.text = nil
        clock.time = 0
    }

    // 文字の設定が変わったとき
    func update(options: WeeklyVlogOptions) {
        self.options = options
        refreshText()
    }

    private func refreshText() {
        guard let options else { return }
        monthTotals = WeeklyVlogMaker.monthTotals(clips: scenes.map(\.clip), options: options)
        textKey = nil
        endingStep = nil
        if clock.time > total { clock.time = total }
        show()
    }

    private func edit(_ next: [VlogScene], remembers: Bool = true) {
        guard next != scenes, !next.isEmpty else { return }
        if remembers { history.append(scenes) }
        scenes = next
        afterEdit()
    }

    private func afterEdit() {
        textKey = nil
        if clock.time > total { clock.time = WeeklyVlogMaker.titleSeconds }
        show()
        rebuildOpening()
        loadFrames()
    }

    func remove(_ id: String) {
        guard scenes.count > 1, let index = scenes.firstIndex(where: { $0.id == id }) else { return }
        var next = scenes
        next.remove(at: index)
        edit(next)
        seek(to: start(of: min(index, next.count - 1)))
    }

    // 引いている間は何度も呼ばれる。元に戻すときは、引く前まで戻す
    func move(_ id: String, to target: String, isFirst: Bool) {
        guard id != target,
              let from = scenes.firstIndex(where: { $0.id == id }),
              let to = scenes.firstIndex(where: { $0.id == target }) else { return }
        var next = scenes
        next.insert(next.remove(at: from), at: to)
        edit(next, remembers: isFirst)
    }

    func undo() {
        guard let last = history.popLast() else { return }
        scenes = last
        afterEdit()
    }

    private func start(of index: Int) -> Double {
        WeeklyVlogMaker.titleSeconds + scenes.prefix(index).reduce(0) { $0 + $1.seconds }
    }

    func showScene(_ id: String) {
        guard let index = scenes.firstIndex(where: { $0.id == id }) else { return }
        seek(to: start(of: index) + 0.01)
    }

    // MARK: - 再生

    func play() {
        guard !clock.isPlaying, !scenes.isEmpty else { return }
        wantsAutoplay = false
        if clock.time >= total - 0.05 { seek(to: 0) }
        clock.isPlaying = true
        syncAudio()
        audio?.play()
        ticker = Task { [weak self] in
            var last = CACurrentMediaTime()
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(33))
                guard let self, self.clock.isPlaying else { return }
                let now = CACurrentMediaTime()
                self.advance(by: now - last)
                last = now
            }
        }
    }

    func pause() {
        wantsAutoplay = false
        ticker?.cancel()
        audio?.pause()
        if clock.isPlaying { clock.isPlaying = false }
    }

    func togglePlay() { clock.isPlaying ? pause() : play() }

    func seek(to time: Double) {
        clock.time = min(max(time, 0), total)
        syncAudio()
        show()
    }

    private func advance(by seconds: Double) {
        let next = clock.time + seconds
        guard next < total else {
            pause()
            seek(to: 0)
            return
        }
        clock.time = next
        show()
    }

    func setBGM(_ track: BGMTrack) {
        guard track != self.track else { return }
        self.track = track
        audio?.stop()
        audio = track.url.flatMap { try? AVAudioPlayer(contentsOf: $0) }
        audio?.numberOfLoops = -1
        audio?.volume = BGMRenderer.volume
        audio?.prepareToPlay()
        syncAudio()
        if clock.isPlaying { audio?.play() }
    }

    private func syncAudio() {
        guard let audio, audio.duration > 0 else { return }
        audio.currentTime = clock.time.truncatingRemainder(dividingBy: audio.duration)
    }

    func stop() {
        pause()
        isStopped = true
        loading?.cancel()
        openingLoading?.cancel()
    }

    // 書き出しの間は、コマの取り出しを止めて譲る
    func suspendLoading() {
        pause()
        loading?.cancel()
    }

    func resumeLoading() {
        if !isStopped { loadFrames() }
    }

    // MARK: - 描く

    private func show() {
        guard let options, !scenes.isEmpty else { return }
        let time = clock.time
        guard time >= WeeklyVlogMaker.titleSeconds else {
            if currentID != nil { currentID = nil }
            endingStep = nil
            let index = Int(time * Self.frameRate)
            if let data = opening.isEmpty ? frame(of: scenes[0], at: 0) : opening[min(index, opening.count - 1)] {
                clock.picture = UIImage(data: data)
            }
            setText(key: "opening") { WeeklyVlogMaker.openingText(clips: scenes.map(\.clip), options: options) }
            clock.textOpacity = WeeklyVlogMaker.openingTextOpacity(at: time)
            return
        }
        if let ending = options.ending, time >= scenesEnd {
            if currentID != nil { currentID = nil }
            showEnding(ending, time: time - scenesEnd, options: options)
            return
        }
        endingStep = nil
        var start = WeeklyVlogMaker.titleSeconds
        var index = 0
        while index < scenes.count - 1, time >= start + scenes[index].seconds {
            start += scenes[index].seconds
            index += 1
        }
        let scene = scenes[index]
        if currentID != scene.id { currentID = scene.id }
        if let data = frame(of: scene, at: (time - start) / max(scene.seconds, 0.01)) {
            clock.picture = UIImage(data: data)
        } else if let poster = posters[scene.id] {
            clock.picture = poster
        }
        setText(key: "clip-" + WeeklyVlogMaker.clipTextKey(scene.clip, index: index, options: options)) {
            WeeklyVlogMaker.clipText(scene.clip, monthTotals: monthTotals, options: options)
        }
        clock.textOpacity = 1
    }

    // 最後のカード。動いている間だけ描き直す
    private func showEnding(_ card: CGImage, time: Double, options: WeeklyVlogOptions) {
        setText(key: "ending") { nil }
        let step = Int(min(time, WeeklyVlogMaker.endingMotion) * Self.frameRate)
        guard endingStep != step else { return }
        endingStep = step
        let canvas = Self.small(options).canvasSize
        let frame = WeeklyVlogMaker.endingFrame(card, time: Double(step + 1) / Self.frameRate, canvas: canvas)
        if let image = endingContext.createCGImage(frame, from: CGRect(origin: .zero, size: canvas)) {
            clock.picture = UIImage(cgImage: image)
        }
    }

    private func setText(key: String, make: () -> CGImage?) {
        guard textKey != key else { return }
        textKey = key
        clock.text = make().map { UIImage(cgImage: $0) }
    }

    // まだ取り出していないコマは、いちばん近いコマで代わりにする
    private func frame(of scene: VlogScene, at fraction: Double) -> Data? {
        guard let list = frames[scene.id], !list.isEmpty else { return nil }
        let index = min(max(Int(fraction * Double(list.count)), 0), list.count - 1)
        if let data = list[index] { return data }
        for distance in 1..<max(list.count, 2) {
            if index - distance >= 0, let data = list[index - distance] { return data }
            if index + distance < list.count, let data = list[index + distance] { return data }
        }
        return nil
    }

    // MARK: - コマを取り出す

    private func loadFrames() {
        loading?.cancel()
        guard let options else { return }
        struct Work {
            let scene: VlogScene
            let count: Int
            let coarse: [Int]
            let fine: [Int]
        }
        // はじめにまばらに取り出して、すぐ全体を見られるようにする。そのあとで間を埋める
        let works: [Work] = scenes.compactMap { scene in
            let count = max(1, Int((scene.seconds * Self.frameRate).rounded(.up)))
            // 長さを変えたあとは、前より細かく要るときだけ取り直す
            if (frames[scene.id]?.count ?? 0) * 3 < count * 2 {
                frames[scene.id] = Array(repeating: nil, count: count)
            }
            let list = frames[scene.id] ?? []
            let missing = list.indices.filter { list[$0] == nil }
            guard !missing.isEmpty else { return nil }
            return Work(scene: scene, count: list.count, coarse: missing.filter { $0 % 8 == 0 }, fine: missing.filter { $0 % 8 != 0 })
        }
        guard !works.isEmpty else { return }
        let small = Self.small(options)
        loading = Task.detached(priority: .userInitiated) { [weak self] in
            let context = CIContext()
            for isCoarse in [true, false] {
                for work in works {
                    if Task.isCancelled { return }
                    let indexes = isCoarse ? work.coarse : work.fine
                    guard !indexes.isEmpty else { continue }
                    let id = work.scene.id, count = work.count
                    await WeeklyVlogMaker.previewFrames(
                        work.scene.clip, seconds: work.scene.seconds, count: count, indexes: indexes, options: small, context: context
                    ) { [weak self] index, data in
                        await self?.store(data, id: id, index: index, count: count, orientation: small.orientation)
                    }
                }
            }
        }
    }

    private func store(_ data: Data, id: String, index: Int, count: Int, orientation: WeeklyVlogOrientation) {
        guard options?.orientation == orientation, frames[id]?.count == count else { return }
        frames[id]?[index] = data
        if posters[id] == nil {
            posters[id] = UIImage(data: data)?.preparingThumbnail(of: orientation == .portrait ? CGSize(width: 180, height: 320) : CGSize(width: 320, height: 180))
        }
        if clock.picture == nil { show() }
    }

    // 1枚目や並びが変わると、オープニングの絵も変わる
    private func rebuildOpening() {
        openingLoading?.cancel()
        guard let options else { return }
        let small = Self.small(options)
        let clips = scenes.map(\.clip)
        openingLoading = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(200))
            guard !Task.isCancelled else { return }
            let work = Task.detached(priority: .userInitiated) {
                await WeeklyVlogMaker.openingPreview(clips: clips, options: small, frameRate: Self.frameRate)
            }
            let result = await withTaskCancellationHandler { await work.value } onCancel: { work.cancel() }
            guard let self, !Task.isCancelled, !result.isEmpty else { return }
            self.opening = result
            if !self.clock.isPlaying { self.show() }
            if self.wantsAutoplay { self.play() }
        }
    }

    private static func small(_ options: WeeklyVlogOptions) -> WeeklyVlogOptions {
        var small = options
        small.previewSize = options.orientation == .portrait ? CGSize(width: 540, height: 960) : CGSize(width: 960, height: 540)
        return small
    }
}
