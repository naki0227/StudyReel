import SwiftUI
import AVFoundation
import CoreImage

enum RecordingMode: String, CaseIterable, Identifiable {
    case timelapse
    case full
    case off

    // 最後に選んだ撮り方を次回も使う
    static let storageKey = "recording_mode"

    var id: String { rawValue }

    var isPro: Bool { self == .full }

    var title: String {
        switch self {
        case .timelapse: return L10n.string("タイムラプス")
        case .full: return L10n.string("全部録画")
        case .off: return L10n.string("録画なし")
        }
    }
}

// 撮影を止めている・止まったわけ。タイマーは止めない
enum RecorderNotice: Equatable {
    case hot
    case lowStorage
    case writeFailed

    var message: String {
        switch self {
        case .hot: return L10n.string("熱いので、冷めるまで撮影を休んでいます")
        case .lowStorage: return L10n.string("空き容量が少ないので、撮影を止めています")
        case .writeFailed: return L10n.string("書き込みに失敗しました。ここまでの分は残ります")
        }
    }
}

//MARK: - 録画クラス
// カメラのフレームをそのまま動画ファイルに書き込み、同時に顔の位置を記録する。
// 文字・透かし・モザイクは、確認画面のあとに VideoExporter で合成する。
// タイムラプスは一定間隔ごとに1枚、全部録画はすべてのフレームを書き込む。
class TimeLapseRecorder: NSObject, ObservableObject, AVCaptureVideoDataOutputSampleBufferDelegate {
    @Published private(set) var canCaptureVideo = false
    // 電話や別アプリの画面分割などでカメラが止められている間 true
    @Published private(set) var isInterrupted = false
    @Published private(set) var notice: RecorderNotice?
    // 2.3：いま使っているカメラ。撮影前の画面で切り替えられる（設定の奥にしかなく、背面で撮れると気づかれていなかったので）
    @Published private(set) var cameraPosition: CameraPosition = RecordingSettings.camera
    // 背面カメラのレンズ。0.5倍のレンズがない iPhone では、いつも1倍
    @Published private(set) var lens: CameraLens = CameraLens.stored
    let hasUltraWide = AVCaptureDevice.default(.builtInUltraWideCamera, for: .video, position: .back) != nil

    private let session = AVCaptureSession()
    private let output = AVCaptureVideoDataOutput()
    private weak var previewLayer: AVCaptureVideoPreviewLayer?
    private let videoQueue = DispatchQueue(label: "com.studyTimer.videoQueue")
    private let ciContext = CIContext()

    private static let fullFrameDuration = 1.0 / 30.0
    // 空き容量がこれより少なくなったら撮影を止め、倍まで戻ったら再開する
    private static let minimumFreeBytes: Int64 = 300_000_000

    private var captureDevice: AVCaptureDevice?
    // 切り替えの途中にもう一度押されても重ねて切り替えない（メインスレッドで触る）
    private var isSwitchingCamera = false

    // ここから下は videoQueue でのみ触る
    private var mode: RecordingMode = .off
    private var isCapturing = false
    private var interval: Double = 5
    private var sessionStart = Date()
    private var elapsedOffset: Double = 0
    private var captureLandscape = true
    private var isFrontCamera = true
    private let faceTracker = FaceTracker()
    private var track = FaceTrack()
    private var lastSampleTime: Double?

    private var writer: AVAssetWriter?
    private var writerInput: AVAssetWriterInput?
    private var adaptor: AVAssetWriterInputPixelBufferAdaptor?
    private var outputURL: URL?
    private var canvasSize: CGSize = .zero

    private var activeSeconds: Double = 0
    private var lastFramePTS: CMTime?
    // タイムラプスのコマを、動画の何秒に置くか
    private var clock = TimelapseClock(interval: 5)
    // 3.1：いまだけ普通の速さで撮る
    private var isRealTimeMoment = false
    // 3.1：休憩の間もカメラで撮るか。撮らない間は、動画は次の勉強まで飛ぶ
    private var recordsBreak = true
    private var lastAppendedTime: CMTime?
    private var lastRecoverySave = Date.distantPast
    // 熱い・空きがない間は、フレームを書かずに時間だけ進める
    private var isHot = false
    private var isStorageLow = false
    private var lastStorageCheck = Date.distantPast
    private var writeFailed = false
    // 2.3：休憩の区間。撮影は続けるが、動画の文字の勉強時間は進めない
    private var isOnBreakSegment = false
    private var breakSeconds: Double = 0

    override init() {
        super.init()
        setupSession()
        NotificationCenter.default.addObserver(self, selector: #selector(sessionWasInterrupted), name: AVCaptureSession.wasInterruptedNotification, object: session)
        NotificationCenter.default.addObserver(self, selector: #selector(sessionInterruptionEnded), name: AVCaptureSession.interruptionEndedNotification, object: session)
        NotificationCenter.default.addObserver(self, selector: #selector(thermalStateChanged), name: ProcessInfo.thermalStateDidChangeNotification, object: nil)
    }

    // 熱くなってきたらカメラのコマ数を落とし、もっと熱くなったら冷めるまで撮影を休む
    @objc private func thermalStateChanged() {
        videoQueue.async {
            self.isHot = ProcessInfo.processInfo.thermalState == .critical
            self.applyFrameRate()
            self.publishNotice()
        }
    }

    // videoQueue で呼ぶ
    private func publishNotice() {
        let notice: RecorderNotice? = writeFailed ? .writeFailed : isHot ? .hot : isStorageLow ? .lowStorage : nil
        DispatchQueue.main.async {
            if self.notice != notice { self.notice = notice }
        }
    }

    // タイムラプスは数秒に1枚しか使わないので、カメラを毎秒30コマで回さない（電池と熱を抑える）。videoQueue で呼ぶ
    private func applyFrameRate() {
        guard let device = captureDevice else { return }
        let serious = ProcessInfo.processInfo.thermalState.rawValue >= ProcessInfo.ThermalState.serious.rawValue
        let wanted: Double
        if isCapturing && mode == .timelapse && !isRealTimeMoment {
            wanted = serious ? 5 : 15
        } else {
            wanted = serious ? 24 : 30
        }
        guard device.activeFormat.videoSupportedFrameRateRanges.contains(where: { $0.minFrameRate <= wanted && wanted <= $0.maxFrameRate }) else { return }
        let duration = CMTime(value: 1, timescale: CMTimeScale(wanted))
        guard device.activeVideoMinFrameDuration != duration || device.activeVideoMaxFrameDuration != duration else { return }
        do {
            try device.lockForConfiguration()
            device.activeVideoMinFrameDuration = duration
            device.activeVideoMaxFrameDuration = duration
            device.unlockForConfiguration()
        } catch {
            print("❌ frame rate error: \(error)")
        }
    }

    // 書き込み先の空き容量（取れなければ十分あるとみなす）
    private static func freeBytes() -> Int64 {
        let values = try? FileManager.default.temporaryDirectory.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey])
        return values?.volumeAvailableCapacityForImportantUsage ?? .max
    }

    // 撮る前に空きが足りるか。足りなければ画面で知らせる
    static var hasEnoughStorage: Bool {
        freeBytes() >= minimumFreeBytes
    }

    @objc private func sessionWasInterrupted() {
        DispatchQueue.main.async {
            self.isInterrupted = true
        }
    }

    @objc private func sessionInterruptionEnded() {
        DispatchQueue.main.async {
            self.isInterrupted = false
        }
    }

    deinit {
        if session.isRunning {
            session.stopRunning()
        }
    }

    private func setupSession() {
        // 紹介動画用のデモ表示ではカメラを使わない（許可のダイアログも出さない）
        if DemoMode.isActive {
            DispatchQueue.main.async {
                self.canCaptureVideo = false
            }
            return
        }
        session.sessionPreset = .high

        // 設定で選んだカメラ（既定は前面）
        let position = cameraPosition.avPosition
        isFrontCamera = position == .front
        guard let device = Self.device(position: cameraPosition, lens: lens),
              let input = try? AVCaptureDeviceInput(device: device),
              session.canAddInput(input) else {
            DispatchQueue.main.async {
                self.canCaptureVideo = false
            }
            return
        }
        session.addInput(input)
        captureDevice = device

        if session.canAddOutput(output) {
            output.videoSettings = [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA]
            output.setSampleBufferDelegate(self, queue: videoQueue)
            output.alwaysDiscardsLateVideoFrames = true
            session.addOutput(output)
        }

        DispatchQueue.main.async {
            self.canCaptureVideo = true
        }

        updateOrientation(isLandscape: true)
    }

    func startSession(previewLayer: AVCaptureVideoPreviewLayer) {
        guard canCaptureVideo else { return }
        self.previewLayer = previewLayer
        previewLayer.session = session
        previewLayer.videoGravity = .resizeAspectFill
        if !session.isRunning {
            DispatchQueue.global(qos: .userInitiated).async {
                self.session.startRunning()
            }
        }
    }

    // 前面と背面を切り替えて、次からもそのカメラを使う。撮影前も撮影中も切り替えられる
    // 書き込む動画は決まった大きさに合わせて描くので、途中でカメラが変わっても同じファイルに続けて書ける
    // 切り替えたカメラが使えないときは、いまのカメラのまま
    func switchCamera(to position: CameraPosition, isLandscape: Bool) {
        guard position != cameraPosition else { return }
        switchInput(position: position, lens: lens, isLandscape: isLandscape)
    }

    // 背面カメラの 1倍と 0.5倍を切り替える。撮影前も撮影中も切り替えられる
    func switchLens(to newLens: CameraLens, isLandscape: Bool) {
        guard newLens != lens, cameraPosition == .back, hasUltraWide else { return }
        switchInput(position: cameraPosition, lens: newLens, isLandscape: isLandscape)
    }

    // 使うカメラ。0.5倍は背面だけ。0.5倍のレンズがなければ1倍
    static func device(position: CameraPosition, lens: CameraLens) -> AVCaptureDevice? {
        if position == .back, lens == .ultraWide,
           let device = AVCaptureDevice.default(.builtInUltraWideCamera, for: .video, position: .back) {
            return device
        }
        return AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: position.avPosition)
    }

    private func switchInput(position: CameraPosition, lens newLens: CameraLens, isLandscape: Bool) {
        guard canCaptureVideo, !isSwitchingCamera else { return }
        isSwitchingCamera = true
        DispatchQueue.global(qos: .userInitiated).async {
            guard let device = Self.device(position: position, lens: newLens),
                  let newInput = try? AVCaptureDeviceInput(device: device) else {
                DispatchQueue.main.async { self.isSwitchingCamera = false }
                return
            }
            let oldInputs = self.session.inputs
            self.session.beginConfiguration()
            oldInputs.forEach { self.session.removeInput($0) }
            guard self.session.canAddInput(newInput) else {
                // 新しいカメラをつけられなければ、前のカメラをつけ直す
                oldInputs.forEach { if self.session.canAddInput($0) { self.session.addInput($0) } }
                self.session.commitConfiguration()
                DispatchQueue.main.async { self.isSwitchingCamera = false }
                return
            }
            self.session.addInput(newInput)
            self.videoQueue.sync {
                self.isFrontCamera = position == .front
                self.captureDevice = device
            }
            // 入力をつけ替えると向きと鏡写しが既定に戻る。撮影中に横倒しのコマが入らないよう、映像が流れ出す前に合わせる
            self.applyOutputOrientation(isLandscape: isLandscape, mirrored: position == .front)
            self.session.commitConfiguration()
            self.videoQueue.async {
                self.applyFrameRate()
            }
            DispatchQueue.main.async {
                UserDefaults.standard.set(position.rawValue, forKey: RecordingSettings.cameraKey)
                UserDefaults.standard.set(newLens.rawValue, forKey: RecordingSettings.lensKey)
                self.cameraPosition = position
                self.lens = newLens
                self.isSwitchingCamera = false
                // プレビューの向きも合わせ直す
                self.updateOrientation(isLandscape: isLandscape)
            }
        }
    }

    // 休憩の後にカメラを戻す（休憩中は stopSession で止めて電池と熱を抑える）
    func wakeSession() {
        guard canCaptureVideo, previewLayer != nil, !session.isRunning else { return }
        DispatchQueue.global(qos: .userInitiated).async {
            self.session.startRunning()
        }
    }

    // 録画なしに切り替えたとき、カメラを止める
    func stopSession() {
        guard session.isRunning else { return }
        DispatchQueue.global(qos: .userInitiated).async {
            self.session.stopRunning()
        }
    }

    func updateOrientation(isLandscape: Bool) {
        let orientation: AVCaptureVideoOrientation = isLandscape ? .landscapeRight : .portrait
        applyOutputOrientation(isLandscape: isLandscape, mirrored: isFrontCamera)

        if let connection = previewLayer?.connection, connection.isVideoOrientationSupported {
            connection.videoOrientation = orientation
        }
    }

    // 記録する映像の向きと鏡写し。前面カメラはプレビューと同じく鏡写しで記録する
    private func applyOutputOrientation(isLandscape: Bool, mirrored: Bool) {
        guard let connection = output.connection(with: .video) else { return }
        if connection.isVideoOrientationSupported {
            connection.videoOrientation = isLandscape ? .landscapeRight : .portrait
        }
        if connection.isVideoMirroringSupported {
            connection.automaticallyAdjustsVideoMirroring = false
            connection.isVideoMirrored = mirrored
        }
    }

    // MARK: - 記録の操作（メインスレッドから呼ぶ）

    func start(mode: RecordingMode, interval: Double, sessionStart: Date, elapsedOffset: Int, isLandscape: Bool) {
        // 画面の回転が終わる前に最初のフレームが来ても、選んだ向きで記録する
        updateOrientation(isLandscape: isLandscape)
        videoQueue.async {
            self.captureLandscape = isLandscape
            self.discardWriter()
            self.mode = mode
            self.interval = interval
            self.sessionStart = sessionStart
            self.elapsedOffset = Double(elapsedOffset)
            self.activeSeconds = 0
            self.lastFramePTS = nil
            self.clock = TimelapseClock(interval: interval)
            self.isRealTimeMoment = false
            self.recordsBreak = true
            self.lastAppendedTime = nil
            self.lastSampleTime = nil
            self.track = FaceTrack(isRealTime: mode == .full)
            self.faceTracker.reset()
            self.isCapturing = mode != .off
            self.writeFailed = false
            self.isOnBreakSegment = false
            self.breakSeconds = 0
            self.isHot = ProcessInfo.processInfo.thermalState == .critical
            self.isStorageLow = Self.freeBytes() < Self.minimumFreeBytes
            self.lastStorageCheck = Date()
            self.applyFrameRate()
            self.publishNotice()
        }
    }

    func pause() {
        videoQueue.async {
            self.isCapturing = false
            self.lastFramePTS = nil
        }
    }

    // elapsedNow を渡すと、撮れていなかった間の勉強時間も動画の文字に反映する（アプリを離れていたときなど）
    func resume(elapsedNow: Int? = nil) {
        videoQueue.async {
            if let elapsedNow {
                self.elapsedOffset = max(0, Double(elapsedNow) - self.activeSeconds + self.breakSeconds)
            }
            self.lastFramePTS = nil
            self.isCapturing = self.mode != .off
        }
    }

    // 2.3：休憩の区間を始める・終える。撮影は止めずに、動画の文字の勉強時間だけ止める
    // 3.1：いまだけ普通の速さで撮る・タイムラプスに戻す
    func setRealTimeMoment(_ isOn: Bool) {
        videoQueue.async {
            self.isRealTimeMoment = isOn && self.mode == .timelapse
            self.applyFrameRate()
        }
    }

    func setRecordsBreak(_ isOn: Bool) {
        videoQueue.async {
            self.recordsBreak = isOn
        }
    }

    func setBreakSegment(_ isBreak: Bool) {
        videoQueue.async {
            self.isOnBreakSegment = isBreak
        }
    }

    // 2.3：いま書いている動画の秒（区間の境目に使う）。撮影していなければ nil
    func currentVideoTime() -> Double? {
        videoQueue.sync { () -> Double? in
            switch mode {
            case .timelapse: return clock.nextTime
            case .full: return lastAppendedTime?.seconds ?? 0
            case .off: return nil
            }
        }
    }

    // 書き込みを終えて、確認画面に渡す結果を返す。何も記録していなければ nil
    func finish(completion: @escaping (RecordingResult?) -> Void) {
        videoQueue.async {
            self.isCapturing = false
            self.applyFrameRate()
            self.writeFailed = false
            self.publishNotice()
            guard let writer = self.writer, let input = self.writerInput, let url = self.outputURL else {
                self.discardWriter()
                DispatchQueue.main.async { completion(nil) }
                return
            }

            var result = RecordingResult(url: url, canvasSize: self.canvasSize, sessionStart: self.sessionStart, track: self.track)
            result.awaySeconds = self.faceTracker.awayTotal

            self.writer = nil
            self.writerInput = nil
            self.adaptor = nil
            self.outputURL = nil

            // 途中で書き込みに失敗していても、10秒ごとの区切りまでは再生できるので、そこまでを残す
            guard writer.status == .writing else {
                Self.salvage(result, completion: completion)
                return
            }

            input.markAsFinished()
            writer.finishWriting {
                if writer.status == .completed {
                    // 控えは消さずに書き終えた形で残す。消すのは確認画面を閉じたとき
                    SessionRecovery.saveRecording(result)
                    DispatchQueue.main.async { completion(result) }
                } else {
                    Self.salvage(result, completion: completion)
                }
            }
        }
    }

    // 書き終えられなかった動画のうち、再生できる分があれば確認画面に渡す。なければ消す
    private static func salvage(_ result: RecordingResult, completion: @escaping (RecordingResult?) -> Void) {
        Task {
            let asset = AVURLAsset(url: result.url)
            let duration = (try? await asset.load(.duration))?.seconds ?? 0
            let playable = (try? await asset.load(.isPlayable)) ?? false
            let kept = playable && duration > 0.3
            if kept {
                // 撮れた分より後の顔の位置は使わない
                var salvaged = result
                salvaged.track.samples = result.track.samples.filter { $0.time <= duration }
                SessionRecovery.saveRecording(salvaged)
                await MainActor.run { completion(salvaged) }
            } else {
                try? FileManager.default.removeItem(at: result.url)
                SessionRecovery.clearRecording()
                await MainActor.run { completion(nil) }
            }
        }
    }

    func cancel() {
        videoQueue.async {
            self.isCapturing = false
            self.applyFrameRate()
            self.writeFailed = false
            self.publishNotice()
            self.discardWriter()
            SessionRecovery.clearRecording()
        }
    }

    private func discardWriter() {
        if let writer, writer.status == .writing {
            writer.cancelWriting()
        }
        if let outputURL {
            try? FileManager.default.removeItem(at: outputURL)
        }
        writer = nil
        writerInput = nil
        adaptor = nil
        outputURL = nil
    }

    // MARK: - フレーム処理（videoQueue）

    func captureOutput(_ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer, from connection: AVCaptureConnection) {
        guard let pixelBuffer = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }
        let pts = CMSampleBufferGetPresentationTimeStamp(sampleBuffer)

        guard isCapturing else { return }

        // 1分おきに空き容量を見る。少なければ撮影を止め、空いたら再開する
        if Date().timeIntervalSince(lastStorageCheck) >= 60 {
            lastStorageCheck = Date()
            let free = Self.freeBytes()
            let low = isStorageLow ? free < Self.minimumFreeBytes * 2 : free < Self.minimumFreeBytes
            if low != isStorageLow {
                isStorageLow = low
                publishNotice()
            }
        }

        // 熱い・空きがない・書けなくなった間は書かない。動画の文字の勉強時間は進めておく
        if isHot || isStorageLow || writeFailed {
            if let lastFramePTS {
                let gap = max(0, CMTimeSubtract(pts, lastFramePTS).seconds)
                if mode == .timelapse {
                    activeSeconds += gap
                    if isOnBreakSegment { breakSeconds += gap }
                } else if !isOnBreakSegment {
                    elapsedOffset += gap
                }
            }
            lastFramePTS = pts
            return
        }

        // 休憩の間、撮らないことにしているとき。動画の時間は進めないので、次の勉強へそのままつながる
        if isOnBreakSegment && !recordsBreak && !isRealTimeMoment {
            if mode == .timelapse, let lastFramePTS {
                let gap = max(0, CMTimeSubtract(pts, lastFramePTS).seconds)
                activeSeconds += gap
                breakSeconds += gap
            }
            lastFramePTS = pts
            return
        }

        // 録画中は画面に出さず、顔の位置だけ記録しておく（確認画面と書き出しで使う）
        faceTracker.process(pixelBuffer, time: pts.seconds)

        // 一時停止していた時間は含めずに、勉強した時間だけを積み上げる
        var frameGap = 0.0
        if let lastFramePTS {
            let gap = max(0, CMTimeSubtract(pts, lastFramePTS).seconds)
            frameGap = gap
            activeSeconds += gap
            if isOnBreakSegment { breakSeconds += gap }
        }
        lastFramePTS = pts

        switch mode {
        case .timelapse:
            guard let frame = clock.step(gap: frameGap, isRealTime: isRealTimeMoment) else { return }
            let time = CMTime(seconds: frame.time, preferredTimescale: 6000)
            if append(pixelBuffer, at: time) {
                clock.advance(by: frame.duration)
                recordSample(pixelBuffer, videoTime: time.seconds)
            }
        case .full:
            var time = CMTime(seconds: activeSeconds, preferredTimescale: 600)
            if let lastAppendedTime, CMTimeCompare(time, lastAppendedTime) <= 0 {
                time = CMTimeAdd(lastAppendedTime, CMTime(seconds: Self.fullFrameDuration, preferredTimescale: 600))
                activeSeconds = time.seconds
            }
            if append(pixelBuffer, at: time) {
                // 全部録画は 0.2 秒おきに記録して、間は確認画面と書き出しで補間する
                if lastSampleTime == nil || time.seconds - (lastSampleTime ?? 0) >= 0.2 {
                    recordSample(pixelBuffer, videoTime: time.seconds)
                }
            }
        case .off:
            break
        }
    }

    @discardableResult
    private func append(_ pixelBuffer: CVPixelBuffer, at time: CMTime) -> Bool {
        if writer == nil {
            setupWriter()
        }

        if let writer, writer.status == .failed, !writeFailed {
            print("❌ writer failed: \(String(describing: writer.error))")
            writeFailed = true
            publishNotice()
            return false
        }

        guard let writer, writer.status == .writing,
              let writerInput, writerInput.isReadyForMoreMediaData,
              let pool = adaptor?.pixelBufferPool else { return false }

        var outputBuffer: CVPixelBuffer?
        CVPixelBufferPoolCreatePixelBuffer(kCFAllocatorDefault, pool, &outputBuffer)
        guard let outputBuffer else { return false }

        let frame = aspectFill(CIImage(cvPixelBuffer: pixelBuffer), to: canvasSize)
        ciContext.render(frame, to: outputBuffer, bounds: CGRect(origin: .zero, size: canvasSize), colorSpace: CGColorSpaceCreateDeviceRGB())

        guard adaptor?.append(outputBuffer, withPresentationTime: time) == true else { return false }
        lastAppendedTime = time
        return true
    }

    private func setupWriter() {
        // 縦持ちならリール向けの縦長、横持ちなら横長で書き出す
        let size = RecordingSettings.quality.landscapeSize
        canvasSize = captureLandscape ? size : CGSize(width: size.height, height: size.width)

        let url = FileManager.default.temporaryDirectory.appendingPathComponent("studyreel-\(UUID().uuidString).mov")

        do {
            let writer = try AVAssetWriter(outputURL: url, fileType: .mov)
            var settings: [String: Any] = [
                AVVideoCodecKey: AVVideoCodecType.h264,
                AVVideoWidthKey: Int(canvasSize.width),
                AVVideoHeightKey: Int(canvasSize.height)
            ]
            if mode == .full {
                // 長時間になるので容量を抑える
                settings[AVVideoCompressionPropertiesKey] = [AVVideoAverageBitRateKey: 5_000_000]
            }

            let input = AVAssetWriterInput(mediaType: .video, outputSettings: settings)
            input.expectsMediaDataInRealTime = true
            let adaptor = AVAssetWriterInputPixelBufferAdaptor(
                assetWriterInput: input,
                sourcePixelBufferAttributes: [
                    kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
                    kCVPixelBufferWidthKey as String: Int(canvasSize.width),
                    kCVPixelBufferHeightKey as String: Int(canvasSize.height)
                ]
            )

            // 10秒ごとに区切って書くと、途中でアプリが終了してもそこまでは再生できるファイルになる
            writer.movieFragmentInterval = CMTime(seconds: 10, preferredTimescale: 600)

            guard writer.canAdd(input) else { return }
            writer.add(input)
            guard writer.startWriting() else { return }
            writer.startSession(atSourceTime: .zero)

            self.writer = writer
            self.writerInput = input
            self.adaptor = adaptor
            self.outputURL = url
            self.lastRecoverySave = .distantPast
        } catch {
            print("❌ writer setup error: \(error)")
        }
    }

    private func aspectFill(_ image: CIImage, to size: CGSize) -> CIImage {
        let extent = image.extent
        guard extent.width > 0, extent.height > 0 else { return image }
        let scale = max(size.width / extent.width, size.height / extent.height)
        let scaled = image.transformed(by: CGAffineTransform(scaleX: scale, y: scale))
        let dx = (size.width - scaled.extent.width) / 2 - scaled.extent.minX
        let dy = (size.height - scaled.extent.height) / 2 - scaled.extent.minY
        return scaled
            .transformed(by: CGAffineTransform(translationX: dx, y: dy))
            .cropped(to: CGRect(origin: .zero, size: size))
    }

    private func recordSample(_ pixelBuffer: CVPixelBuffer, videoTime: Double) {
        let bufferRect = faceTracker.rectOrDefault
        let rect = canvasRect(
            fromBufferRect: bufferRect,
            bufferSize: CGSize(width: CVPixelBufferGetWidth(pixelBuffer), height: CVPixelBufferGetHeight(pixelBuffer))
        )
        track.samples.append(FaceSample(
            time: videoTime,
            elapsed: max(0, elapsedOffset + activeSeconds - breakSeconds),
            rect: rect,
            segment: faceTracker.segment
        ))
        lastSampleTime = videoTime

        // アプリが落ちても書きかけの動画を拾えるよう、30秒おきに控えを残す
        if Date().timeIntervalSince(lastRecoverySave) >= 30 {
            saveRecoveryInfo()
        }
    }

    private func saveRecoveryInfo() {
        guard let outputURL else { return }
        lastRecoverySave = Date()
        SessionRecovery.saveRecording(RecordingRecoveryInfo(
            videoPath: outputURL.path,
            canvasWidth: canvasSize.width,
            canvasHeight: canvasSize.height,
            sessionStart: sessionStart,
            isRealTime: track.isRealTime,
            samples: track.samples
        ))
    }

    // カメラ映像の座標を、aspectFill で切り抜いた動画の座標に直す
    private func canvasRect(fromBufferRect rect: CGRect, bufferSize: CGSize) -> CGRect {
        guard bufferSize.width > 0, bufferSize.height > 0, canvasSize.width > 0 else { return rect }
        let scale = max(canvasSize.width / bufferSize.width, canvasSize.height / bufferSize.height)
        let dx = (canvasSize.width - bufferSize.width * scale) / 2
        let dy = (canvasSize.height - bufferSize.height * scale) / 2
        return FaceTrack.clamp(CGRect(
            x: (rect.minX * bufferSize.width * scale + dx) / canvasSize.width,
            y: (rect.minY * bufferSize.height * scale + dy) / canvasSize.height,
            width: rect.width * bufferSize.width * scale / canvasSize.width,
            height: rect.height * bufferSize.height * scale / canvasSize.height
        ))
    }
}
