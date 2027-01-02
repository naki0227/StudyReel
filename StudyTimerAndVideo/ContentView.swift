import SwiftUI
import SwiftData
import UIKit
import WidgetKit

struct ContentView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.scenePhase) private var scenePhase
    @EnvironmentObject private var storeKit: StoreKitManager
    @AppStorage(OverlayFont.storageKey) private var overlayFontRaw = OverlayFont.defaultFont.rawValue
    @AppStorage(CaptureOrientation.storageKey) private var captureOrientationRaw = CaptureOrientation.landscape.rawValue
    @Query(filter: StudySession.studyOnly, sort: \StudySession.date, order: .reverse) private var sessions: [StudySession]

    @StateObject private var recorder = TimeLapseRecorder()
    @StateObject private var timerModel = TimerViewModel()
    @StateObject private var stopwatchModel = StopwatchViewModel()
    @StateObject private var music = StudyMusicPlayer()
    @AppStorage(StudySound.storageKey) private var studySoundRaw = StudySound.none.rawValue
    @AppStorage(StudySoundVolume.storageKey) private var soundVolumeRaw = StudySoundVolume.medium.rawValue

    @State private var isRecording = false
    @State private var showSaveAlert = false
    @State private var recordingMode: RecordingMode = .timelapse
    @State private var videoSaved = false
    @State private var showPaywall = false
    @State private var reviewResult: RecordingResult?
    @State private var reviewOutcome: Bool?
    @State private var pendingMedia = SessionMedia()
    @State private var showSaveSheet = false
    @State private var showDiscardAlert = false
    @State private var pendingDuration = 0
    @State private var isPaused = false
    @State private var didAutoStart = false
    @State private var sessionStartedAt: Date?
    // 2.3：保存画面に渡す撮影の時間帯（止めたときに控える。sessionStartedAt はすぐ消すので）
    @State private var pendingStartedAt: Date?
    @State private var pendingEndedAt: Date?
    // 2.3：撮影中の区間（教科の切り替え・休憩ボタン）。保存するときに区間ごとの記録に分ける
    @State private var segmentMarks: [SegmentMark] = []
    @State private var pendingSegments: [RecordedSegment] = []
    // アプリを離れたり電話が来たりして、録画だけ止まっている
    @State private var stoppedWhileAway = false
    @State private var showResumeCard = false
    @State private var isDimmed = false
    @State private var brightnessBeforeDim: CGFloat?
    @State private var tickCount = 0
    @AppStorage(CoachTour.recordingKey) private var hasSeenRecordingTour = false
    @State private var showRecordingTour = false
    // 撮影の画面を開くたびに、まだ見ていない説明を1つだけ出す
    @State private var recordingTip: [CoachStep] = []
    @State private var lowStorageBeforeStart = false
    // ポモドーロ。終わった集中の回数・いまの集中が始まったときの勉強時間・休憩が終わる時刻
    @AppStorage(PomodoroPlan.storageKey) private var pomodoroRaw = PomodoroPlan.off.rawValue
    @State private var focusRound = 0
    // 画面を描き直すたびに作ると数え直しになって、休憩の時間を過ぎても気づけないことがある
    @State private var ticker = Timer.publish(every: 1, on: .main, in: .common).autoconnect()
    @State private var focusStartElapsed = 0
    @State private var breakEndsAt: Date?
    // ウィジェット・Siri から開いたとき、撮影が始まる前の3秒（知らないうちに撮られないように）
    @State private var startCountdown: Int?

    // 明るい机やノートの上でも白い文字が読めるように、暗い半透明にする（前は白の半透明で、白い所では消えていた）
    private static let controlFill = Color.black.opacity(0.38)

    var subjectManager: SubjectManager
    // 3.1：時間と計り方は、始める前ならこの画面で変えられる
    @State private var totalSeconds: Int
    @State private var mode: Mode
    @State private var materialID: UUID?
    @Query private var materials: [StudyMaterial]
    @State private var showSetup = false
    @State private var setupHours = 0
    @State private var setupMinutes = 0
    @State private var setupSeconds = 0
    // 3.1：確認画面で選ぶ教科と、保存できた記録
    @State private var reviewSubject = ""
    @State private var reviewWantsDetails = false
    @State private var savedSession: StudySession?
    // 確認画面からそのままホームへ戻るとき、後ろの撮影の画面を見せない
    @State private var isLeaving = false
    // 3.1：普通の速さで撮っている間の残り秒。nil ならタイムラプス
    @State private var momentLeft: Int?
    @State private var momentTask: Task<Void, Never>?
    @AppStorage("break_camera") private var recordsBreak = true
    var onFinish: (StudySession?) -> Void
    var bootstrap: SessionBootstrap?

    init(
        subjectManager: SubjectManager,
        totalSeconds: Int,
        onFinish: @escaping (StudySession?) -> Void,
        mode: Mode,
        bootstrap: SessionBootstrap? = nil
    ) {
        self.subjectManager = subjectManager
        _totalSeconds = State(initialValue: totalSeconds)
        self.onFinish = onFinish
        _mode = State(initialValue: mode)
        _materialID = State(initialValue: bootstrap?.materialID)
        self.bootstrap = bootstrap
        let savedMode = RecordingMode(rawValue: UserDefaults.standard.string(forKey: RecordingMode.storageKey) ?? "") ?? .timelapse
        _recordingMode = State(initialValue: (bootstrap?.initialRecordingEnabled ?? true) ? savedMode : .off)
    }

    var body: some View {
        ZStack {
            GeometryReader { geometry in
                if recordingMode == .off {
                    // 録画なしはカメラを起こさない（緑のランプも電池も使わない）
                    NoCameraBackground()
                } else if DemoMode.isActive {
                    DemoCameraView()
                } else {
                    CameraPreview(recorder: recorder, isLandscape: geometry.size.width > geometry.size.height)
                }
            }
            .ignoresSafeArea()

            // 文字やボタンが読めるよう、上下だけごく薄く落とす。映像はほぼそのまま見せる
            VStack(spacing: 0) {
                LinearGradient(colors: [Color.black.opacity(0.28), .clear], startPoint: .top, endPoint: .bottom)
                    .frame(height: 130)
                Spacer()
                LinearGradient(colors: [.clear, Color.black.opacity(0.32)], startPoint: .top, endPoint: .bottom)
                    .frame(height: 170)
            }
            .ignoresSafeArea()
            .allowsHitTesting(false)

            GeometryReader { geometry in
                if geometry.size.width > geometry.size.height {
                    landscapeControls
                } else {
                    portraitControls
                }
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 12)

            if showResumeCard {
                resumeCard
                    .transition(.opacity)
            }

            if let breakEndsAt {
                breakCard(endsAt: breakEndsAt)
                    .transition(.opacity)
            }

            if let startCountdown {
                countdownCard(startCountdown)
                    .transition(.opacity)
            }

            if isDimmed {
                dimmedView
                    .transition(.opacity)
            }

            if isLeaving {
                ReelTheme.background
                    .ignoresSafeArea()
            }
        }
        .animation(.easeOut(duration: 0.25), value: isDimmed)
        .animation(.easeOut(duration: 0.25), value: showResumeCard)
        .animation(.easeOut(duration: 0.25), value: breakEndsAt)
        .coachTour(recordingTip, isPresented: $showRecordingTour) {
            CoachTips.markSeen(recordingTip.map(\.id), screen: CoachTips.recording)
            if CoachTips.remaining(recordingTourSteps, screen: CoachTips.recording) == 0 {
                hasSeenRecordingTour = true
            }
        }
        .alert(videoSaved ? L10n.string("保存完了") : L10n.string("動画を保存できませんでした"), isPresented: $showSaveAlert) {
            Button(L10n.string("OK")) {
                showSaveSheet = true
            }
        } message: {
            Text(saveResultMessage)
        }
        .sheet(isPresented: $showPaywall) {
            PaywallView()
        }
        .sheet(isPresented: $showSetup, onDismiss: applySetup) {
            NewSessionSheet(mode: $mode, hours: $setupHours, minutes: $setupMinutes, seconds: $setupSeconds, materialID: $materialID) {
                showSetup = false
            }
            .presentationDetents([.medium, .large])
        }
        .onChange(of: recordingMode) { _, newMode in
            if newMode.isPro && !storeKit.isProUnlocked {
                recordingMode = .timelapse
                showPaywall = true
            } else if newMode != .off {
                UserDefaults.standard.set(newMode.rawValue, forKey: RecordingMode.storageKey)
            } else {
                recorder.stopSession()
            }
        }
        .onChange(of: scenePhase) { _, phase in
            handleScenePhase(phase)
        }
        .onChange(of: recorder.isInterrupted) { _, interrupted in
            if interrupted {
                stopRecordingWhileAway()
            } else if stoppedWhileAway && scenePhase == .active {
                showResumeCard = true
            }
        }
        .onOpenURL { url in
            // ロック画面・Dynamic Island の停止ボタン
            if url.scheme == "studyreel", url.host == "stop", isRecording {
                stopAndSave()
            }
        }
        .fullScreenCover(item: $reviewResult, onDismiss: {
            if reviewOutcome == false {
                videoSaved = false
                showSaveAlert = true
            } else if reviewOutcome == true, !reviewWantsDetails, canQuickSave {
                quickSave()
            } else {
                showSaveSheet = true
            }
            reviewOutcome = nil
        }) { result in
            VideoReviewView(
                result: result,
                subject: SessionQuickSave.needsReview(pendingSegments) || pendingIsBreak ? nil : $reviewSubject,
                subjects: reviewSubjects
            ) { outcome, media, wantsDetails in
                reviewWantsDetails = wantsDetails
                reviewOutcome = outcome
                pendingMedia = media
                if outcome == true, !wantsDetails, canQuickSave {
                    isLeaving = true
                    var transaction = Transaction()
                    transaction.disablesAnimations = true
                    withTransaction(transaction) { reviewResult = nil }
                } else {
                    reviewResult = nil
                }
            }
        }
        .alert(L10n.string("記録を中断しますか？"), isPresented: $showDiscardAlert) {
            Button(L10n.string("戻る"), role: .cancel) {}
            Button(L10n.string("中断する"), role: .destructive) {
                discardSession()
            }
        } message: {
            Text(L10n.string("ここまでの記録は保存されません。"))
        }
        .sheet(isPresented: $showSaveSheet, onDismiss: { finishSession() }) {
            SessionSaveView(
                subjectManager: subjectManager,
                duration: pendingDuration,
                media: pendingMedia,
                materialID: materialID,
                recordedFrom: pendingStartedAt,
                recordedUntil: pendingEndedAt,
                segments: pendingSegments,
                subject: reviewSubject.isEmpty ? nil : reviewSubject,
                onSaved: { savedSession = $0 }
            )
        }
        .onChange(of: captureOrientationRaw) {
            OrientationLock.lock(captureOrientation.mask)
        }
        .onAppear {
            lowStorageBeforeStart = !DemoMode.isActive && !TimeLapseRecorder.hasEnoughStorage
            OrientationLock.lock(captureOrientation.mask)
            // Pro が切れていたら、覚えていた撮り方をタイムラプスに戻す
            if recordingMode.isPro && !storeKit.isProUnlocked {
                recordingMode = .timelapse
            }
            if !hasSeenRecordingTour && bootstrap?.autoStart != true {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) {
                    if !isRecording, let step = CoachTips.next(recordingTourSteps, screen: CoachTips.recording) {
                        recordingTip = [step]
                        showRecordingTour = true
                    }
                }
            }
            guard bootstrap?.autoStart == true, !didAutoStart else { return }
            didAutoStart = true
            if isRecordingVideo && bootstrap?.source != .app {
                startCountdown = 3
            } else {
                startRecording()
            }
        }
        .onDisappear {
            music.stop()
        }
        .onReceive(ticker) { _ in
            syncWithWidgetStopState()
            saveRecoveryIfNeeded()
            checkPomodoro()
            tickStartCountdown()
        }
    }

    // MARK: - 録画画面のレイアウト
    // 中央はカメラ映像のために空けて、操作は端に寄せる。横向きは右側、縦向きは下側にシャッター

    private var landscapeControls: some View {
        HStack(alignment: .top, spacing: 0) {
            VStack(alignment: .leading, spacing: 0) {
                topLeftButtons
                Spacer()
                if !isRecording {
                    setupButton
                        .padding(.bottom, 10)
                    modeChips
                } else if !isOnBreak {
                    segmentControls
                }
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 0) {
                timerBadge
                Spacer()
                VStack(spacing: 16) {
                    if isRecording {
                        dimButton
                    }
                    shutterButton
                    if isRecording && !isOnBreak && !isOnBreakSegment {
                        pauseButton
                    }
                }
                .frame(width: 76)
                Spacer()
                if recordingMode == .full && !isRecording {
                    storageNote
                }
            }
        }
    }

    private var portraitControls: some View {
        VStack(spacing: 0) {
            HStack(alignment: .top) {
                topLeftButtons
                Spacer()
                timerBadge
            }
            Spacer()
            VStack(spacing: 14) {
                if !isRecording {
                    setupButton
                    modeChips
                    if recordingMode == .full {
                        storageNote
                    }
                } else if !isOnBreak {
                    segmentControls
                }
                ZStack {
                    shutterButton
                    if isRecording {
                        HStack {
                            if isOnBreak || isOnBreakSegment {
                                Color.clear.frame(width: 44, height: 44)
                            } else {
                                pauseButton
                            }
                            Spacer()
                            dimButton
                        }
                        .frame(width: 220)
                    }
                }
            }
        }
    }

    private var topLeftButtons: some View {
        HStack(spacing: 10) {
            Button {
                showDiscardAlert = true
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundColor(.white)
                    .frame(width: 38, height: 38)
                    .background(Circle().fill(Self.controlFill))
            }
            .accessibilityLabel(L10n.string("中断"))

            musicButton

            if !isRecording {
                pomodoroButton
            }

            // 2.3：前面と背面の切り替え（レビューで「外カメ対応してたら嬉しい」と言われた。設定の奥にしかなかった）
            // 撮影中も切り替えられる（ノートを映したいときなど）。録画なしのときはカメラを使わないので出さない
            if recordingMode != .off && recorder.canCaptureVideo && !DemoMode.isActive {
                Button {
                    recorder.switchCamera(to: recorder.cameraPosition.toggled, isLandscape: captureOrientation.isLandscape)
                } label: {
                    Image(systemName: "arrow.triangle.2.circlepath.camera")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundColor(.white)
                        .frame(width: 38, height: 38)
                        .background(Circle().fill(Self.controlFill))
                }
                .accessibilityLabel(L10n.format("%@に切り替える", recorder.cameraPosition.toggled.title))

                // 背面カメラの 0.5倍（机全体を写したいとき）。0.5倍のレンズがある iPhone だけ
                if recorder.cameraPosition == .back && recorder.hasUltraWide {
                    Button {
                        recorder.switchLens(to: recorder.lens.toggled, isLandscape: captureOrientation.isLandscape)
                    } label: {
                        Text(recorder.lens.title)
                            .font(ReelTheme.sans(13, weight: .semibold))
                            .foregroundColor(.white)
                            .frame(width: 38, height: 38)
                            .background(Circle().fill(Self.controlFill))
                    }
                    .accessibilityLabel(L10n.format("%@に切り替える", recorder.lens.toggled.title))
                }
            }

            if !isRecording {
                Button {
                    captureOrientationRaw = captureOrientation.toggled.rawValue
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "rotate.right")
                        Text(captureOrientation.toggled.title)
                    }
                    .font(ReelTheme.sans(13, weight: .medium))
                    .foregroundColor(.white)
                    .padding(.horizontal, 12)
                    .frame(height: 38)
                    .background(Capsule().fill(Self.controlFill))
                }
                .coachMark("rec.orientation")
                .accessibilityLabel(L10n.format("%@に切り替える", captureOrientation.toggled.title))
            }

            if recordingMode != .off && !canRecord {
                Text(L10n.string("この端末では録画できません。"))
                    .font(ReelTheme.sans(11))
                    .foregroundColor(.white.opacity(0.85))
            }
        }
    }

    // 右上のタイマー。動画に入る文字と同じフォントで、白い文字に影をつける
    private var timerBadge: some View {
        VStack(alignment: .trailing, spacing: 3) {
            HStack(spacing: 6) {
                Circle()
                    .fill(statusColor)
                    .frame(width: 7, height: 7)
                Text(displayedTime)
                    .font(OverlayFont.resolved(rawValue: overlayFontRaw, isPro: storeKit.isProUnlocked).font(size: 26))
                    .monospacedDigit()
                    .lineLimit(1)
            }
            Text("\(statusText) · \(badgeCaption)")
                .font(ReelTheme.sans(11))
                .opacity(0.85)
                .lineLimit(1)
            if let notice = recordingNotice {
                Label(notice, systemImage: "exclamationmark.triangle.fill")
                    .font(ReelTheme.sans(11, weight: .medium))
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(Capsule().fill(Color.black.opacity(0.35)))
                    .padding(.top, 4)
            }
        }
        .foregroundColor(.white)
        .shadow(color: .black.opacity(0.4), radius: 6, x: 0, y: 1)
        .coachMark("rec.timer")
    }

    // カメラのシャッターのような丸いボタン。開始前は丸、録画中は四角
    private var shutterButton: some View {
        Button {
            if isRecording {
                stopAndSave()
            } else {
                startRecording()
            }
        } label: {
            ZStack {
                Circle()
                    .stroke(Color.white, lineWidth: 3)
                    .frame(width: 72, height: 72)
                if isRecording {
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(Color.white)
                        .frame(width: 26, height: 26)
                } else {
                    Circle()
                        .fill(isRecordingVideo ? Color(red: 1.0, green: 0.36, blue: 0.33) : Color.white)
                        .frame(width: 58, height: 58)
                }
            }
            .shadow(color: .black.opacity(0.25), radius: 8)
        }
        .coachMark("rec.shutter")
        .accessibilityLabel(L10n.string(isRecording ? "終了して保存" : "開始"))
    }

    private var pauseButton: some View {
        Button {
            togglePause()
        } label: {
            Image(systemName: isPaused ? "play.fill" : "pause.fill")
                .font(.system(size: 15, weight: .semibold))
                .foregroundColor(.white)
                .frame(width: 44, height: 44)
                .background(Circle().fill(Self.controlFill))
        }
        .accessibilityLabel(L10n.string(isPaused ? "再開" : "一時停止"))
    }

    private var recordingTourSteps: [CoachStep] {
        [
            CoachStep(id: "rec.shutter", title: L10n.string("ここで開始"), message: L10n.string("押すとタイマーと撮影が始まります。もう一度押すと終了して、確認画面に進みます。")),
            CoachStep(id: "rec.mode", title: L10n.string("撮り方を選ぶ"), message: L10n.string("タイムラプスは数秒に1枚撮ってつなげます。全部録画（Pro）はずっと動画で残します。")),
            CoachStep(id: "rec.music", title: L10n.string("勉強中の音"), message: L10n.string("雨の音や集中ノイズ、BGMを流しながら勉強できます。動画には入りません。")),
            CoachStep(id: "rec.orientation", title: L10n.string("縦か横か"), message: L10n.string("縦向きはリール向け、横向きは机全体が入ります。")),
            CoachStep(id: "rec.timer", title: L10n.string("残り時間"), message: L10n.string("録画中は🌙ボタンで画面を暗くできます。録画は続いたままです。"))
        ]
    }

    private func tickStartCountdown() {
        guard let startCountdown else { return }
        if startCountdown <= 1 {
            self.startCountdown = nil
            startRecording()
        } else {
            self.startCountdown = startCountdown - 1
        }
    }

    private func countdownCard(_ count: Int) -> some View {
        ZStack {
            Color.black.opacity(0.4)
                .ignoresSafeArea()
            VStack(spacing: 14) {
                Text("\(count)")
                    .font(ReelTheme.serif(72))
                    .foregroundColor(.white)
                    .monospacedDigit()
                Text(L10n.string("撮影が始まります"))
                    .font(ReelTheme.sans(15, weight: .medium))
                    .foregroundColor(.white)
                Button {
                    startCountdown = nil
                    recordingMode = .off
                    recorder.stopSession()
                    startRecording()
                } label: {
                    Text(L10n.string("撮らずに時間だけ記録"))
                        .font(ReelTheme.sans(14, weight: .medium))
                        .foregroundColor(ReelTheme.ink)
                        .padding(.horizontal, 20)
                        .frame(minHeight: 42)
                        .background(Capsule().fill(Color.white))
                }
                Button {
                    startCountdown = nil
                    startRecording()
                } label: {
                    Text(L10n.string("すぐ始める"))
                        .font(ReelTheme.sans(13))
                        .foregroundColor(.white.opacity(0.85))
                        .frame(minHeight: 36)
                }
            }
        }
    }

    private var pomodoro: PomodoroPlan {
        PomodoroPlan(rawValue: pomodoroRaw) ?? .off
    }

    private var isOnBreak: Bool {
        breakEndsAt != nil
    }

    // 集中と休憩のくり返しを選ぶ。休憩の間はタイマーが止まる
    private var pomodoroButton: some View {
        Menu {
            Picker(L10n.string("休憩"), selection: $pomodoroRaw) {
                ForEach(PomodoroPlan.allCases) { plan in
                    Text(plan.title).tag(plan.rawValue)
                }
            }
        } label: {
            HStack(spacing: 6) {
                Image(systemName: "cup.and.saucer")
                if pomodoro != .off {
                    Text(pomodoro.shortTitle)
                        .monospacedDigit()
                }
            }
            .font(ReelTheme.sans(13, weight: .medium))
            .foregroundColor(.white)
            .padding(.horizontal, pomodoro == .off ? 0 : 12)
            .frame(minWidth: 38, minHeight: 38)
            .background(Capsule().fill(Self.controlFill))
        }
        .accessibilityLabel(L10n.string("休憩"))
    }

    // 休憩中。スマホから離れるよう勧める（休憩中にスマホを触ると、そのあとの勉強がはかどらない。docs/research/science.md）
    private func breakCard(endsAt: Date) -> some View {
        ZStack {
            Color.black.opacity(isOnBreakSegment ? 0.2 : 0.45)
                .ignoresSafeArea()
            VStack(spacing: 12) {
                Text(L10n.string("休憩"))
                    .font(ReelTheme.serif(22))
                    .foregroundColor(ReelTheme.ink)
                Text(timerInterval: Date()...max(endsAt, Date()), countsDown: true)
                    .font(ReelTheme.serif(44))
                    .foregroundColor(ReelTheme.ink)
                    .monospacedDigit()
                    .multilineTextAlignment(.center)
                // 3.1：休憩も撮っている。勉強中と同じように「動画」も押せて、カメラだけオフにもできる
                if isOnBreakSegment {
                    HStack(spacing: 8) {
                        breakCameraButton
                        if recordingMode == .timelapse { momentButton }
                    }
                }
                Button {
                    endBreak()
                } label: {
                    Text(L10n.string("休憩をおわる"))
                        .font(ReelTheme.sans(15, weight: .semibold))
                        .foregroundColor(.white)
                        .frame(maxWidth: .infinity, minHeight: 46)
                        .background(Capsule().fill(ReelTheme.accentDeep))
                }
                Button {
                    stopAndSave()
                } label: {
                    Text(L10n.string("終了して保存"))
                        .font(ReelTheme.sans(14, weight: .medium))
                        .foregroundColor(ReelTheme.accentDeep)
                        .frame(maxWidth: .infinity, minHeight: 40)
                }
            }
            .padding(22)
            .frame(maxWidth: 320)
            .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(ReelTheme.background))
        }
    }

    private var savedSound: StudySound {
        let sound = StudySound(rawValue: studySoundRaw) ?? .none
        return sound.isPro && !storeKit.isProUnlocked ? .none : sound
    }

    // 勉強中に流す音を選ぶ。選んだらすぐ鳴らして、次の記録でも同じ音にする
    private var musicButton: some View {
        Menu {
            Picker(L10n.string("勉強中の音"), selection: Binding(
                get: { savedSound },
                set: { chooseSound($0) }
            )) {
                ForEach(StudySound.allCases) { sound in
                    Label(
                        sound.isPro && !storeKit.isProUnlocked ? "\(sound.title)  PRO" : sound.title,
                        systemImage: sound.systemImage
                    )
                    .tag(sound)
                }
            }
            if savedSound != .none {
                Picker(L10n.string("音の大きさ"), selection: Binding(
                    get: { StudySoundVolume(rawValue: soundVolumeRaw) ?? .medium },
                    set: {
                        soundVolumeRaw = $0.rawValue
                        music.setVolume($0)
                    }
                )) {
                    ForEach(StudySoundVolume.allCases) { volume in
                        Text(volume.title).tag(volume)
                    }
                }
                .pickerStyle(.menu)
            }
        } label: {
            HStack(spacing: 6) {
                Image(systemName: savedSound == .none ? "music.note" : savedSound.systemImage)
                if savedSound != .none {
                    Text(savedSound.title)
                        .lineLimit(1)
                }
            }
            .font(ReelTheme.sans(13, weight: .medium))
            .foregroundColor(.white)
            .padding(.horizontal, savedSound == .none ? 0 : 12)
            .frame(minWidth: 38, minHeight: 38)
            .background(Capsule().fill(Self.controlFill))
        }
        .coachMark("rec.music")
        .accessibilityLabel(L10n.string("勉強中の音"))
    }

    private func chooseSound(_ sound: StudySound) {
        if sound.isPro && !storeKit.isProUnlocked {
            showPaywall = true
            return
        }
        studySoundRaw = sound.rawValue
        if sound == .none {
            music.stop()
        } else {
            music.play(sound)
        }
    }

    private var dimButton: some View {
        Button {
            setDimmed(true)
        } label: {
            Image(systemName: "moon.fill")
                .font(.system(size: 15, weight: .semibold))
                .foregroundColor(.white)
                .frame(width: 44, height: 44)
                .background(Circle().fill(Self.controlFill))
        }
        .accessibilityLabel(L10n.string("画面を暗くする"))
    }

    // 録画はそのまま続けて、画面だけ暗くする。電池の減りと発熱を抑え、目の前に置いても気にならない
    private var dimmedView: some View {
        ZStack {
            Color.black
                .ignoresSafeArea()
            VStack(spacing: 8) {
                Text(displayedTime)
                    .font(OverlayFont.resolved(rawValue: overlayFontRaw, isPro: storeKit.isProUnlocked).font(size: 34))
                    .monospacedDigit()
                Text(L10n.string("タップで戻る"))
                    .font(ReelTheme.sans(12))
            }
            .foregroundColor(.white.opacity(0.28))
        }
        .contentShape(Rectangle())
        .onTapGesture {
            setDimmed(false)
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
    }

    // アプリを離れていた間は撮れていないので、戻ってきたら知らせて続きを撮れるようにする
    private var resumeCard: some View {
        ZStack {
            Color.black.opacity(0.35)
                .ignoresSafeArea()
            VStack(spacing: 14) {
                Text(L10n.string("録画が止まっていました"))
                    .font(ReelTheme.serif(22))
                    .foregroundColor(ReelTheme.ink)
                Text(L10n.string("アプリを離れていた間は撮れていません。勉強時間はそのまま数えています。"))
                    .font(ReelTheme.sans(13))
                    .foregroundColor(ReelTheme.secondary)
                    .multilineTextAlignment(.center)
                Button {
                    resumeAfterAway()
                } label: {
                    Text(L10n.string("録画を再開"))
                        .font(ReelTheme.sans(15, weight: .semibold))
                        .foregroundColor(.white)
                        .frame(maxWidth: .infinity, minHeight: 46)
                        .background(Capsule().fill(ReelTheme.accentDeep))
                }
                Button {
                    showResumeCard = false
                    stoppedWhileAway = false
                    stopAndSave()
                } label: {
                    Text(L10n.string("終了して保存"))
                        .font(ReelTheme.sans(14, weight: .medium))
                        .foregroundColor(ReelTheme.accentDeep)
                        .frame(maxWidth: .infinity, minHeight: 40)
                }
            }
            .padding(22)
            .frame(maxWidth: 320)
            .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(ReelTheme.background))
        }
    }

    private var modeChips: some View {
        modeChipRow
            .coachMark("rec.mode")
    }

    private var modeChipRow: some View {
        HStack(spacing: 6) {
            ForEach(RecordingMode.allCases) { option in
                Button {
                    recordingMode = option
                } label: {
                    HStack(spacing: 4) {
                        Text(option.title)
                        if option.isPro && !storeKit.isProUnlocked {
                            Text("PRO")
                                .font(.system(size: 9, weight: .heavy))
                                .opacity(0.75)
                        }
                    }
                    .font(ReelTheme.sans(12, weight: .medium))
                    .padding(.horizontal, 12)
                    .padding(.vertical, 7)
                    .foregroundColor(recordingMode == option ? ReelTheme.ink : .white)
                    .background(Capsule().fill(recordingMode == option ? Color.white : Self.controlFill))
                }
            }
        }
    }

    // 撮影を止めているわけ。開始前は空き容量だけ見る
    private var recordingNotice: String? {
        guard recordingMode != .off else { return nil }
        if isRecording { return recorder.notice?.message }
        return lowStorageBeforeStart ? L10n.string("空き容量が少ないので、途中で撮影が止まるかもしれません") : nil
    }

    private var storageNote: some View {
        Text(L10n.string("全部録画は1時間で約2GB使います。"))
            .font(ReelTheme.sans(11))
            .foregroundColor(.white.opacity(0.85))
            .shadow(color: .black.opacity(0.4), radius: 4)
    }

    private var statusColor: Color {
        if isOnBreak || isOnBreakSegment { return .cyan }
        if isPaused { return .orange }
        if isRecording { return isRecordingVideo ? .red : .green }
        return .white.opacity(0.7)
    }

    private var statusText: String {
        if isOnBreak || isOnBreakSegment { return L10n.string("休憩中") }
        if isPaused { return L10n.string("一時停止中") }
        if isRecording { return L10n.string(isRecordingVideo ? "録画中" : "計測中") }
        return L10n.string("開始前")
    }

    private var badgeCaption: String {
        var parts = [mode == .timer ? L10n.string("タイマー") : L10n.string("ストップウォッチ")]
        if pomodoro != .off { parts.append(pomodoro.shortTitle) }
        parts.append(recordingLabel)
        if bootstrap?.source == .widget {
            parts.append(L10n.string("Widgetから開始"))
        } else if bootstrap?.source == .shortcut {
            parts.append(L10n.string("ショートカットから開始"))
        }
        return parts.joined(separator: " · ")
    }

    private var displayedTime: String {
        formatTime(mode == .timer ? (isRecording ? timerModel.remaining : totalSeconds) : stopwatchModel.elapsed)
    }

    private var saveResultMessage: String {
        if !RecordingSettings.savesToPhotos {
            return videoSaved ? L10n.string("動画をアプリ内に保存しました。") : L10n.string("動画を保存できませんでした。空き容量を確認してください。")
        }
        return videoSaved ? L10n.string("動画を写真に保存しました。") : L10n.string("設定アプリで写真への追加を許可してください。")
    }

    private var captureOrientation: CaptureOrientation {
        CaptureOrientation(rawValue: captureOrientationRaw) ?? .landscape
    }

    // デモ表示ではカメラがなくても録画しているように見せる
    private var canRecord: Bool {
        recorder.canCaptureVideo || DemoMode.isActive
    }

    private var isRecordingVideo: Bool {
        recordingMode != .off && canRecord
    }

    private var recordingLabel: String {
        if recordingMode != .off && !canRecord { return L10n.string("録画できません") }
        return recordingMode.title
    }

    private func startRecording() {
        let elapsedBeforeLaunch = bootstrap?.elapsedSecondsAtLaunch ?? 0
        let startedAt = bootstrap?.startedAt ?? Date()
        sessionStartedAt = startedAt
        // 3.0：録画中は Reel の素材づくりを止める（録画を最優先にする）
        RecordingActivity.isActive = true
        ReelMaterialPreparer.cancel()

        Task {
            await StudyNotificationManager.shared.clearPendingQuietReminder()
        }

        if mode == .timer {
            let remaining = max(totalSeconds - elapsedBeforeLaunch, 0)
            timerModel.start(seconds: remaining) {
                stopAndSave()
            }
            syncWidgetTimerStateIfNeeded(remainingSeconds: remaining)
        } else {
            stopwatchModel.start(from: elapsedBeforeLaunch)
            clearWidgetTimerState()
        }

        if isRecordingVideo {
            recorder.start(
                mode: recordingMode,
                interval: RecordingSettings.interval,
                sessionStart: startedAt,
                elapsedOffset: elapsedBeforeLaunch,
                isLandscape: captureOrientation.isLandscape
            )
        }

        segmentMarks = [SegmentMark(
            subject: nil,
            isBreak: false,
            startedAt: startedAt,
            elapsedAtStart: elapsedBeforeLaunch,
            videoTime: isRecordingVideo && !DemoMode.isActive ? 0 : nil
        )]
        isRecording = true
        isPaused = false
        stoppedWhileAway = false
        focusRound = 0
        focusStartElapsed = elapsedBeforeLaunch
        breakEndsAt = nil
        scheduleFocusEnd()
        if music.sound != savedSound {
            music.play(savedSound)
        }
        music.hold(false)
        UIApplication.shared.isIdleTimerDisabled = true
        StudyLiveActivityController.shared.start(
            isTimer: mode == .timer,
            seconds: mode == .timer ? max(totalSeconds - elapsedBeforeLaunch, 0) : elapsedBeforeLaunch,
            isRecording: isRecordingVideo
        )
        saveRecoveryIfNeeded(force: true)
        // 撮っている間は、選んだ SNS を開けなくする（設定でオンにしたときだけ）
        FocusShield.shared.startRecording()
        // 勉強仲間に「いま勉強中」と見せる
        BuddyCloud.shared.studyStarted(at: startedAt, plannedSeconds: mode == .timer ? totalSeconds : nil)
    }

    private func togglePause() {
        if isPaused {
            resumeClock()
            isPaused = false
            music.hold(false)
            scheduleFocusEnd()
        } else {
            pauseClock()
            isPaused = true
            music.hold(true)
            StudyNotificationManager.shared.clearPomodoro()
        }
        updateLiveActivity()
    }

    private func pauseTimer() {
        if mode == .timer { timerModel.pause() } else { stopwatchModel.pause() }
    }

    private func resumeTimer() {
        if mode == .timer {
            timerModel.resume {
                stopAndSave()
            }
        } else {
            stopwatchModel.resume()
        }
    }

    private func pauseClock() {
        stopMoment()
        pauseTimer()
        if isRecordingVideo {
            recorder.pause()
        }
    }

    private func resumeClock() {
        resumeTimer()
        if isRecordingVideo && !stoppedWhileAway {
            recorder.resume()
        }
    }

    // MARK: - 区間（教科の切り替え・休憩ボタン）

    // いまの区間が休憩か。休憩の間はタイマーを止めるが、撮影は続ける（ポモドーロの休憩も同じ）
    private var isOnBreakSegment: Bool {
        segmentMarks.last?.isBreak == true
    }

    private var currentSegmentTitle: String {
        if isOnBreakSegment { return L10n.string("休憩") }
        return segmentMarks.last?.subject ?? L10n.string("教科を選ぶ")
    }

    // 撮影中に教科を切り替える・休憩する。休憩は勉強時間に数えず、保存すると別の記録になる
    private var segmentControls: some View {
        HStack(spacing: 8) {
            if !isOnBreakSegment {
            Menu {
                ForEach(subjectManager.subjects, id: \.self) { subject in
                    Button {
                        switchSegment(subject: subject, isBreak: false)
                    } label: {
                        if !isOnBreakSegment && segmentMarks.last?.subject == subject {
                            Label(subject, systemImage: "checkmark")
                        } else {
                            Text(subject)
                        }
                    }
                }
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "book.closed")
                    Text(currentSegmentTitle)
                        .lineLimit(1)
                    Image(systemName: "chevron.up.chevron.down")
                        .font(.system(size: 9, weight: .semibold))
                }
                .font(ReelTheme.sans(13, weight: .medium))
                .foregroundColor(.white)
                .padding(.horizontal, 12)
                .frame(height: 38)
                .background(Capsule().fill(Self.controlFill))
            }
            .accessibilityLabel(L10n.format("教科：%@", currentSegmentTitle))
            }

            if !isPaused {
                Button {
                    toggleBreakSegment()
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "cup.and.saucer")
                        Text(isOnBreakSegment ? L10n.string("休憩おわり") : L10n.string("休憩"))
                    }
                    .font(ReelTheme.sans(13, weight: .medium))
                    .foregroundColor(isOnBreakSegment ? ReelTheme.ink : .white)
                    .padding(.horizontal, 12)
                    .frame(height: 38)
                    .background(Capsule().fill(isOnBreakSegment ? Color.white : Self.controlFill))
                }
                if isRecordingVideo && isOnBreakSegment {
                    breakCameraButton
                }
                if isRecordingVideo && recordingMode == .timelapse {
                    momentButton
                }
            }
        }
    }

    // 3.1：いまだけ普通の速さの動画で撮る。もう一度押すか、15秒たつとタイムラプスに戻る
    private var momentButton: some View {
        Button {
            if momentLeft == nil { startMoment(seconds: 15) } else { stopMoment() }
        } label: {
            HStack(spacing: 6) {
                Image(systemName: momentLeft == nil ? "video" : "video.fill")
                Text(L10n.string("動画"))
                if let momentLeft {
                    Text("\(momentLeft)").monospacedDigit()
                }
            }
            .font(ReelTheme.sans(13, weight: .medium))
            .foregroundColor(momentLeft == nil && isOnBreak ? ReelTheme.accentDeep : .white)
            .padding(.horizontal, 12)
            .frame(height: 38)
            .background(Capsule().fill(momentLeft == nil ? (isOnBreak ? ReelTheme.accentSoft : Self.controlFill) : Color(red: 1.0, green: 0.36, blue: 0.33)))
        }
        .accessibilityIdentifier("rec.moment")
        .accessibilityAddTraits(momentLeft == nil ? [] : .isSelected)
    }

    // 3.1：休憩も勉強中と同じように撮る。撮りたくないときだけオフにでき、その間は動画が次の勉強まで飛ぶ
    private var breakCameraButton: some View {
        Button {
            recordsBreak.toggle()
            recorder.setRecordsBreak(recordsBreak)
        } label: {
            HStack(spacing: 6) {
                Image(systemName: recordsBreak ? "camera.fill" : "camera")
                Text(recordsBreak ? L10n.string("カメラ オン") : L10n.string("カメラ オフ"))
            }
            .font(ReelTheme.sans(13, weight: .medium))
            // ポモドーロの休憩では白いカードの上に出る
            .foregroundColor(isOnBreak ? (recordsBreak ? ReelTheme.accentDeep : ReelTheme.secondary) : recordsBreak ? ReelTheme.ink : .white)
            .padding(.horizontal, 12)
            .frame(height: 38)
            .background(Capsule().fill(isOnBreak ? (recordsBreak ? ReelTheme.accentSoft : ReelTheme.background) : recordsBreak ? Color.white : Self.controlFill))
        }
        .accessibilityIdentifier("rec.breakCamera")
    }

    private func startMoment(seconds: Int) {
        guard isRecording, isRecordingVideo, recordingMode == .timelapse else { return }
        momentTask?.cancel()
        recorder.setRealTimeMoment(true)
        momentLeft = seconds
        momentTask = Task { @MainActor in
            for left in stride(from: seconds - 1, through: 0, by: -1) {
                try? await Task.sleep(for: .seconds(1))
                if Task.isCancelled { return }
                momentLeft = left
            }
            stopMoment()
        }
    }

    private func stopMoment() {
        momentTask?.cancel()
        momentTask = nil
        guard momentLeft != nil else { return }
        momentLeft = nil
        recorder.setRealTimeMoment(false)
    }

    private func toggleBreakSegment() {
        if isOnBreakSegment {
            // 休憩の前の教科に戻る
            let previous = segmentMarks.last { !$0.isBreak }?.subject
            switchSegment(subject: previous, isBreak: false)
        } else {
            switchSegment(subject: nil, isBreak: true)
        }
    }

    private func markSegment(subject: String?, isBreak: Bool) {
        segmentMarks = RecordingSegments.appending(SegmentMark(
            subject: subject,
            isBreak: isBreak,
            startedAt: Date(),
            elapsedAtStart: currentElapsed,
            videoTime: isRecordingVideo && !DemoMode.isActive ? recorder.currentVideoTime() : nil
        ), to: segmentMarks)
    }

    private func switchSegment(subject: String?, isBreak: Bool) {
        guard isRecording, !isOnBreak else { return }
        let wasBreak = isOnBreakSegment
        markSegment(subject: subject, isBreak: isBreak)
        let nowBreak = isOnBreakSegment
        guard nowBreak != wasBreak else { return }
        if nowBreak {
            // タイマーだけ止める。撮影は続けて、動画の文字の勉強時間は止める
            if mode == .timer { timerModel.pause() } else { stopwatchModel.pause() }
            if isRecordingVideo {
                recorder.setRecordsBreak(recordsBreak)
                recorder.setBreakSegment(true)
            }
            StudyNotificationManager.shared.clearPomodoro()
            // 勉強仲間・見守りには、休憩の間は「勉強中」と見せない
            BuddyCloud.shared.studyEnded()
        } else {
            if mode == .timer {
                timerModel.resume { stopAndSave() }
                syncWidgetTimerStateIfNeeded(remainingSeconds: timerModel.remaining)
            } else {
                stopwatchModel.resume()
            }
            stopMoment()
            if isRecordingVideo { recorder.setBreakSegment(false) }
            scheduleFocusEnd()
            // 始めた時刻は同じにして戻す（仲間に「勉強を始めました」がもう一度届かないように）
            if let start = sessionStartedAt {
                let planned = mode == .timer ? Int(Date().timeIntervalSince(start)) + timerModel.remaining : nil
                BuddyCloud.shared.studyStarted(at: start, plannedSeconds: planned)
            }
        }
        updateLiveActivity()
    }

    // MARK: - ポモドーロ

    // 1秒ごと。集中の時間が来たら休憩に、休憩の時間が来たら集中に戻す（アプリを離れていた分は戻ったときに追いつく）
    private func checkPomodoro() {
        guard isRecording, pomodoro != .off else { return }
        if let breakEndsAt {
            if Date() >= breakEndsAt { endBreak() }
        } else if !isPaused, currentElapsed - focusStartElapsed >= pomodoro.focusSeconds {
            startBreak()
        }
    }

    // 電池が少ないときと熱いときは、休憩の間だけカメラを止めて休ませる
    private var recordsPomodoroBreak: Bool {
        guard isRecordingVideo else { return false }
        let device = UIDevice.current
        device.isBatteryMonitoringEnabled = true
        return PomodoroPlan.recordsBreak(
            batteryLevel: device.batteryLevel,
            isCharging: device.batteryState == .charging || device.batteryState == .full,
            thermalState: ProcessInfo.processInfo.thermalState
        )
    }

    private func startBreak() {
        focusRound += 1
        let seconds = pomodoro.breakSeconds(after: focusRound)
        // 離れていた間に休憩になったときは、再開のカードは出さない
        showResumeCard = false
        if recordsPomodoroBreak {
            // 3.1：勉強中と同じように撮り続けて、休憩の区間として残す
            stopMoment()
            pauseTimer()
            if stoppedWhileAway { recorder.resume(elapsedNow: currentElapsed) }
            stoppedWhileAway = false
            markSegment(subject: nil, isBreak: true)
            recorder.setRecordsBreak(recordsBreak)
            recorder.setBreakSegment(true)
        } else {
            stoppedWhileAway = false
            pauseClock()
            if !DemoMode.isActive && isRecordingVideo { recorder.stopSession() }
        }
        setDimmed(false)
        breakEndsAt = Date().addingTimeInterval(TimeInterval(seconds))
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        Task {
            await StudyNotificationManager.shared.schedulePomodoro(
                title: L10n.string("休憩おわり"),
                body: L10n.string("机に戻って、StudyReel を開くと撮影が続きます。"),
                after: seconds
            )
        }
        updateLiveActivity()
    }

    private func endBreak() {
        guard isOnBreak else { return }
        breakEndsAt = nil
        focusStartElapsed = currentElapsed
        if isOnBreakSegment {
            stopMoment()
            // 休憩の前の教科に戻る
            markSegment(subject: segmentMarks.last { !$0.isBreak }?.subject, isBreak: false)
            recorder.setBreakSegment(false)
            resumeTimer()
        } else {
            if isRecordingVideo { recorder.wakeSession() }
            resumeClock()
        }
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        if mode == .timer { syncWidgetTimerStateIfNeeded(remainingSeconds: timerModel.remaining) }
        scheduleFocusEnd()
        updateLiveActivity()
    }

    // 集中が終わる時刻に知らせる（画面を見ていなくても休憩に気づけるように）
    private func scheduleFocusEnd() {
        guard isRecording, pomodoro != .off, !isOnBreak else { return }
        let left = pomodoro.focusSeconds - (currentElapsed - focusStartElapsed)
        Task {
            await StudyNotificationManager.shared.schedulePomodoro(
                title: L10n.string("休憩の時間です"),
                body: L10n.string("集中おつかれさまでした。少しスマホから離れて休みましょう。"),
                after: left
            )
        }
    }

    private func stopAndSave() {
        stopMoment()
        let completedDuration = mode == .timer ? max(totalSeconds - timerModel.remaining, 0) : stopwatchModel.elapsed
        pendingDuration = DemoMode.simulatesFullTime ? totalSeconds : completedDuration
        pendingStartedAt = sessionStartedAt
        pendingEndedAt = Date()
        pendingSegments = RecordingSegments.segments(from: segmentMarks, endedAt: Date(), finalElapsed: completedDuration)
        let boundaries = RecordingSegments.videoBoundaries(from: segmentMarks)
        reviewSubject = SessionQuickSave.subject(
            material: selectedMaterial,
            segment: pendingSegments.first { $0.subject != nil } ?? pendingSegments.first,
            sessions: sessions,
            subjects: subjectManager.subjects
        )
        // 確認画面の途中でアプリが終わっても、勉強時間だけは残せるよう最後の時間で控えておく（区間も一緒に）
        saveRecoveryIfNeeded(force: true, elapsed: completedDuration)
        segmentMarks = []

        if isRecordingVideo && DemoMode.isActive {
            recorder.cancel()
            if let result = DemoSeeder.recordingResult(sessionStart: sessionStartedAt ?? Date()) {
                reviewResult = result
            } else {
                showSaveSheet = true
            }
        } else if isRecordingVideo {
            recorder.finish { result in
                if var result {
                    result.segmentBoundaries = boundaries
                    reviewResult = result
                } else {
                    showSaveSheet = true
                }
            }
        } else {
            showSaveSheet = true
        }

        timerModel.stop()
        stopwatchModel.stop()
        isRecording = false
        RecordingActivity.isActive = false
        isPaused = false
        breakEndsAt = nil
        StudyNotificationManager.shared.clearPomodoro()
        sessionStartedAt = nil
        showResumeCard = false
        stoppedWhileAway = false
        setDimmed(false)
        music.stop()
        UIApplication.shared.isIdleTimerDisabled = false
        clearWidgetTimerState()
        StudyLiveActivityController.shared.end()
        FocusShield.shared.stopRecording()
        BuddyCloud.shared.studyEnded()
    }

    private func discardSession() {
        stopMoment()
        UIApplication.shared.isIdleTimerDisabled = false
        timerModel.stop()
        stopwatchModel.stop()
        recorder.cancel()
        music.stop()
        isRecording = false
        RecordingActivity.isActive = false
        isPaused = false
        segmentMarks = []
        breakEndsAt = nil
        StudyNotificationManager.shared.clearPomodoro()
        sessionStartedAt = nil
        setDimmed(false)
        clearWidgetTimerState()
        StudyLiveActivityController.shared.end()
        FocusShield.shared.stopRecording()
        BuddyCloud.shared.studyEnded()
        finishSession()
    }

    // 録画画面を閉じるときだけ向きの固定を外す（確認画面を出している間は固定したまま）
    private func finishSession() {
        SessionRecovery.clearSession()
        OrientationLock.unlock()
        onFinish(savedSession)
    }

    // MARK: - 始める前の設定と、確認画面からの保存（3.1）

    private var selectedMaterial: StudyMaterial? {
        materialID.flatMap { id in materials.first { $0.id == id } }
    }

    private var pendingIsBreak: Bool {
        pendingSegments.count == 1 && pendingSegments[0].isBreak
    }

    // 教材の教科が一覧にないこともあるので、選べるように足しておく
    private var reviewSubjects: [String] {
        let subjects = subjectManager.subjects
        guard let extra = selectedMaterial?.subject, !extra.isEmpty, !subjects.contains(extra) else { return subjects }
        return [extra] + subjects
    }

    // 撮影中に教科を2つ以上選んだときは区間の確認が要るので、これまでどおり保存画面に進む
    private var canQuickSave: Bool {
        !SessionQuickSave.needsReview(pendingSegments) && (pendingIsBreak || !reviewSubject.isEmpty)
    }

    private func quickSave() {
        if !pendingIsBreak { subjectManager.add(reviewSubject) }
        if pendingSegments.count > 1 {
            savedSession = SessionQuickSave.saveSegments(
                pendingSegments,
                choices: pendingSegments.map { .init(subject: reviewSubject, isBreak: $0.isBreak) },
                media: pendingMedia,
                title: ExamDrill.pending?.paperName ?? "",
                memo: "",
                tags: [],
                material: selectedMaterial,
                existing: sessions,
                context: modelContext,
                isPro: storeKit.isProUnlocked
            )
            finishSession()
            return
        }
        savedSession = SessionQuickSave.save(
            duration: pendingDuration,
            subject: reviewSubject,
            isBreak: pendingIsBreak,
            media: pendingMedia,
            materialID: materialID,
            startedAt: pendingStartedAt,
            endedAt: pendingEndedAt,
            existing: sessions,
            context: modelContext,
            isPro: storeKit.isProUnlocked
        )
        finishSession()
    }

    private func openSetup() {
        setupHours = totalSeconds / 3600
        setupMinutes = (totalSeconds % 3600) / 60
        setupSeconds = totalSeconds % 60
        showSetup = true
    }

    private func applySetup() {
        let seconds = setupHours * 3600 + setupMinutes * 60 + setupSeconds
        if seconds > 0 { totalSeconds = seconds }
        SessionSetup.remember(mode: mode, seconds: seconds)
    }

    // いまの時間と教材。押すと変えられる
    private var setupButton: some View {
        Button(action: openSetup) {
            HStack(spacing: 6) {
                Image(systemName: mode == .timer ? "timer" : "stopwatch")
                Text(mode == .timer ? plannedText : L10n.string("ストップウォッチ"))
                if let name = selectedMaterial?.name {
                    Image(systemName: "book.closed").padding(.leading, 4)
                    Text(name).lineLimit(1).truncationMode(.tail)
                }
                Image(systemName: "chevron.up.chevron.down").font(.system(size: 9, weight: .semibold))
            }
            .font(ReelTheme.sans(13, weight: .medium))
            .foregroundColor(.white)
            .padding(.horizontal, 14)
            .frame(height: 38)
            .background(Capsule().fill(Self.controlFill))
        }
        .accessibilityIdentifier("rec.setup")
    }

    private var plannedText: String {
        let hours = totalSeconds / 3600
        let minutes = (totalSeconds % 3600) / 60
        return hours > 0 ? L10n.format("%d時間%d分", hours, minutes) : L10n.format("%d分", minutes)
    }

    // MARK: - 中断と再開

    private var currentElapsed: Int {
        mode == .timer ? max(totalSeconds - timerModel.remaining, 0) : stopwatchModel.elapsed
    }

    private func handleScenePhase(_ phase: ScenePhase) {
        switch phase {
        case .background:
            // 裏に回るとカメラは止まる。勉強時間は数え続けて、録画だけ止めておく
            stopRecordingWhileAway()
            setDimmed(false)
            music.hold(true)
        case .active:
            music.hold(isPaused || !isRecording)
            if stoppedWhileAway && isRecording && !recorder.isInterrupted {
                // ポモドーロの休憩中なら、聞かずに撮影を続ける
                if isOnBreak { resumeAfterAway() } else { showResumeCard = true }
            }
        default:
            break
        }
    }

    private func stopRecordingWhileAway() {
        stopMoment()
        guard isRecording, isRecordingVideo, !isPaused, !isOnBreak || isOnBreakSegment, !stoppedWhileAway else { return }
        recorder.pause()
        stoppedWhileAway = true
    }

    private func resumeAfterAway() {
        showResumeCard = false
        stoppedWhileAway = false
        guard isRecording, isRecordingVideo, !isPaused, !isOnBreak || isOnBreakSegment else { return }
        recorder.resume(elapsedNow: currentElapsed)
    }

    private func setDimmed(_ dimmed: Bool) {
        guard dimmed != isDimmed else { return }
        let screen = (UIApplication.shared.connectedScenes.first as? UIWindowScene)?.screen
        if dimmed {
            brightnessBeforeDim = screen?.brightness
            screen?.brightness = 0.02
        } else if let brightnessBeforeDim {
            screen?.brightness = brightnessBeforeDim
            self.brightnessBeforeDim = nil
        }
        isDimmed = dimmed
    }

    private func updateLiveActivity() {
        guard isRecording else { return }
        StudyLiveActivityController.shared.update(
            isTimer: mode == .timer,
            seconds: mode == .timer ? timerModel.remaining : stopwatchModel.elapsed,
            isPaused: isPaused || isOnBreak || isOnBreakSegment,
            isRecording: isRecordingVideo
        )
    }

    // アプリが途中で終了しても、次に開いたときここまでの時間を保存できるようにする
    private func saveRecoveryIfNeeded(force: Bool = false, elapsed: Int? = nil) {
        tickCount += 1
        guard force || (isRecording && tickCount % 10 == 0) else { return }
        SessionRecovery.saveSession(SessionRecoveryInfo(
            startedAt: sessionStartedAt ?? bootstrap?.startedAt ?? Date(),
            elapsedSeconds: elapsed ?? currentElapsed,
            isTimer: mode == .timer,
            updatedAt: Date(),
            segments: segmentMarks.isEmpty ? nil : segmentMarks
        ))
    }

    private func formatTime(_ totalSeconds: Int) -> String {
        let hours = totalSeconds / 3600
        let minutes = (totalSeconds % 3600) / 60
        let seconds = totalSeconds % 60
        if hours > 0 {
            return String(format: "%d:%02d:%02d", hours, minutes, seconds)
        }
        return String(format: "%02d:%02d", minutes, seconds)
    }

    private func clearWidgetTimerState() {
        let userDefaults = UserDefaults(suiteName: CurrentSessionDraftStore.appGroupKey) ?? .standard
        userDefaults.removeObject(forKey: "pomodoro_timer_end_timestamp")
        WidgetCenter.shared.reloadAllTimelines()
    }

    private func syncWidgetTimerStateIfNeeded(remainingSeconds: Int) {
        guard mode == .timer, remainingSeconds > 0 else { return }
        let userDefaults = UserDefaults(suiteName: CurrentSessionDraftStore.appGroupKey) ?? .standard
        let endDate = Date().addingTimeInterval(TimeInterval(remainingSeconds))
        userDefaults.set(endDate.timeIntervalSince1970, forKey: "pomodoro_timer_end_timestamp")
        WidgetCenter.shared.reloadAllTimelines()
    }

    private func syncWithWidgetStopState() {
        guard isRecording, mode == .timer else { return }
        let userDefaults = UserDefaults(suiteName: CurrentSessionDraftStore.appGroupKey) ?? .standard
        let timestamp = userDefaults.double(forKey: "pomodoro_timer_end_timestamp")
        if timestamp <= 0 {
            stopAndSave()
        }
    }
}

// 録画なしのときの背景。カメラの代わりに、落ち着いた色だけ出す
private struct NoCameraBackground: View {
    var body: some View {
        LinearGradient(
            colors: [Color(red: 0.16, green: 0.20, blue: 0.25), Color(red: 0.27, green: 0.34, blue: 0.42)],
            startPoint: .top, endPoint: .bottom
        )
        .overlay(
            Image(systemName: "video.slash")
                .font(.system(size: 34, weight: .light))
                .foregroundColor(.white.opacity(0.35))
        )
        .accessibilityHidden(true)
    }
}
