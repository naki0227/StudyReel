import SwiftUI
import AVFoundation
import Photos

// 03 プレビュー。録画後に動画を見ながら、カット・フィルター・モザイク・BGM を決めて保存する
struct VideoReviewView: View {
    @EnvironmentObject private var storeKit: StoreKitManager
    @AppStorage(OverlayFont.storageKey) private var overlayFontRaw = OverlayFont.defaultFont.rawValue
    @AppStorage(FaceHideStyle.storageKey) private var hideStyleRaw = FaceHideStyle.mosaic.rawValue
    @AppStorage(FaceMaskShape.storageKey) private var maskShapeRaw = FaceMaskShape.oval.rawValue
    @AppStorage(FaceStamp.storageKey) private var stamp = FaceStamp.defaultStamp

    @StateObject private var player: ReviewPlayer
    @State private var result: RecordingResult
    // 開いている道具。閉じていると動画が大きく見える
    @State private var tool: EditTool? = DemoMode.reviewTool.flatMap(EditTool.init(rawValue:))
    @State private var saveOption: VideoSaveOption = RecordingSettings.autoMosaic ? .hidden : .plain
    @State private var filter: VideoFilter = .none
    @State private var bgm: BGMTrack = .none
    @State private var filmstrip: [UIImage] = []
    @State private var filterPreviews: [VideoFilter: UIImage] = [:]
    @State private var dragOffset: CGSize = .zero
    @GestureState private var pinchScale: CGFloat = 1
    @State private var exportProgress: Double?
    @State private var showDiscardConfirm = false
    @State private var showExportFailed = false
    @State private var showPaywall = false
    @State private var storedVideoName: String?
    // 写真への保存結果（保存できたら true、保存しなかったら nil、失敗したら false）と、アプリ内に残したサムネイル・動画
    // 最後は「メモやタグも書く」を選んだか（3.1）
    let onFinish: (Bool?, SessionMedia, Bool) -> Void
    // 3.1：ここで教科を決めて、そのまま記録まで保存する。nil なら教科は出さない（区切って撮ったとき・復元したとき）
    private let subject: Binding<String>?
    private let subjects: [String]
    @State private var wantsDetails = false

    init(
        result: RecordingResult,
        subject: Binding<String>? = nil,
        subjects: [String] = [],
        onFinish: @escaping (Bool?, SessionMedia, Bool) -> Void
    ) {
        self.subject = subject
        self.subjects = subjects
        _result = State(initialValue: result)
        _player = StateObject(wrappedValue: ReviewPlayer(url: result.url))
        self.onFinish = onFinish
    }

    private var maskShape: FaceMaskShape {
        FaceMaskShape(rawValue: maskShapeRaw) ?? .oval
    }

    private var hideStyle: FaceHideStyle {
        FaceHideStyle.resolved(rawValue: hideStyleRaw, isPro: storeKit.isProUnlocked)
    }

    private var showsFaceBox: Bool {
        saveOption != .plain
    }

    private var overlayStyle: VideoOverlayStyle {
        VideoOverlayStyle(
            font: OverlayFont.resolved(rawValue: overlayFontRaw, isPro: storeKit.isProUnlocked),
            showsWatermark: RecordingSettings.showsWatermark(isPro: storeKit.isProUnlocked),
            decor: OverlayDecor.current(isPro: storeKit.isProUnlocked)
        )
    }

    // プレビューに使う見た目。保存したときと同じになる
    private var previewOptions: VideoExportOptions {
        VideoExportOptions(
            hidesFaces: showsFaceBox,
            hideStyle: hideStyle,
            stamp: stamp,
            maskShape: maskShape,
            overlay: overlayStyle,
            filter: filter
        )
    }

    var body: some View {
        GeometryReader { geometry in
            let isLandscape = geometry.size.width > geometry.size.height
            ZStack {
                ReelTheme.background.ignoresSafeArea()

                VStack(spacing: 12) {
                    header
                    if isLandscape {
                        HStack(alignment: .top, spacing: 16) {
                            VStack(spacing: 10) {
                                videoArea
                                playbackControls
                            }
                            if tool != nil {
                                ScrollView { toolPanel }
                                    .frame(width: min(300, geometry.size.width * 0.3))
                            }
                            VStack(spacing: 4) { toolButtons }
                                .frame(width: 72)
                        }
                    } else {
                        videoArea
                        playbackControls
                        if tool == .mosaic {
                            ScrollView { toolPanel }
                                .frame(height: showsFaceBox ? min(190, geometry.size.height * 0.27) : 40)
                        } else if tool != nil {
                            toolPanel
                        }
                        HStack(spacing: 4) { toolButtons }
                    }
                }
                .animation(.snappy(duration: 0.25), value: tool)
                .padding(16)
                .disabled(exportProgress != nil)

                if let exportProgress {
                    exportOverlay(progress: exportProgress)
                }
            }
        }
        .onAppear {
            player.applyLook(result: result, options: previewOptions)
            player.play()
            loadPreviews()
        }
        .onDisappear { player.stopAll() }
        .onChange(of: filter) { refreshLook() }
        .onChange(of: saveOption) { refreshLook() }
        .onChange(of: hideStyleRaw) { refreshLook() }
        .onChange(of: maskShapeRaw) { refreshLook() }
        .onChange(of: stamp) { refreshLook() }
        .onChange(of: bgm) { player.setBGM(bgm) }
        .onChange(of: player.cuts.plainRanges) { _, ranges in
            result.track.plainRanges = ranges
            refreshLook()
        }
        .alert(L10n.string("動画を保存できませんでした"), isPresented: $showExportFailed) {
            Button(L10n.string("もう一度保存する")) {
                startExport()
            }
            Button(L10n.string("保存せずに閉じる"), role: .destructive) {
                finish(outcome: false)
            }
            Button(L10n.string("戻る"), role: .cancel) {}
        } message: {
            Text(L10n.string("録画は残っています。空き容量や写真へのアクセスを確認してから、もう一度お試しください。"))
        }
        .alert(L10n.string("動画を保存せずに閉じますか？"), isPresented: $showDiscardConfirm) {
            Button(L10n.string("戻る"), role: .cancel) {}
            Button(L10n.string("保存しない"), role: .destructive) {
                finish(outcome: nil)
            }
        } message: {
            Text(L10n.string("勉強時間の記録は、このあと保存できます。"))
        }
        .sheet(isPresented: $showPaywall) {
            PaywallView()
        }
    }

    // MARK: - Header and video

    private var header: some View {
        HStack(spacing: 10) {
            EditIconButton(icon: "xmark", label: L10n.string("保存しない")) {
                showDiscardConfirm = true
            }
            Spacer(minLength: 0)
            subjectMenu
            Spacer(minLength: 0)
            if subject != nil {
                Button {
                    wantsDetails = true
                    startExport()
                } label: {
                    Label(L10n.string("メモ"), systemImage: "square.and.pencil")
                        .font(ReelTheme.sans(15, weight: .medium))
                        .foregroundColor(ReelTheme.accentDeep)
                        .lineLimit(1)
                        .fixedSize()
                        .frame(height: 42)
                }
                .accessibilityLabel(L10n.string("メモも書いて保存"))
                .accessibilityIdentifier("review.details")
            }
            Button {
                wantsDetails = false
                startExport()
            } label: {
                Text(L10n.string("保存"))
                    .font(ReelTheme.sans(16, weight: .semibold))
                    .foregroundColor(.white)
                    .lineLimit(1)
                    .fixedSize()
                    .padding(.horizontal, 20)
                    .frame(height: 42)
                    .background(Capsule().fill(ReelTheme.accentDeep))
            }
            .buttonStyle(PressScaleStyle(scale: 0.95))
        }
    }

    @ViewBuilder
    private var subjectMenu: some View {
        if let subject {
            Menu {
                ForEach(subjects, id: \.self) { item in
                    Button(item) { subject.wrappedValue = item }
                }
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "book.closed")
                    Text(subject.wrappedValue.isEmpty ? L10n.string("教科") : subject.wrappedValue)
                        .lineLimit(1)
                    Image(systemName: "chevron.up.chevron.down").font(.system(size: 9))
                }
                .font(ReelTheme.sans(15, weight: .medium))
                .foregroundColor(ReelTheme.accentDeep)
                .padding(.horizontal, 14)
                .frame(height: 42)
                .background(Capsule().fill(ReelTheme.accentSoft))
            }
            .accessibilityIdentifier("review.subject")
        }
    }

    private var videoArea: some View {
        GeometryReader { geometry in
            let videoRect = AVMakeRect(aspectRatio: result.canvasSize, insideRect: CGRect(origin: .zero, size: geometry.size))
            ZStack {
                PlayerLayerView(player: player.player)
                    .frame(width: videoRect.width, height: videoRect.height)
                    .clipShape(RoundedRectangle(cornerRadius: ReelTheme.cornerRadius, style: .continuous))
                    .position(x: videoRect.midX, y: videoRect.midY)

                // モザイクを編集しているときだけ、動かせる枠を出す
                if tool == .mosaic, showsFaceBox, let rect = displayedFaceRect(in: videoRect) {
                    FaceBoxOutline(isOval: hideStyle == .mosaic && maskShape == .oval)
                        .stroke(Color.white, style: StrokeStyle(lineWidth: 2, dash: [6, 4]))
                        .background(FaceBoxOutline(isOval: hideStyle == .mosaic && maskShape == .oval).fill(Color.white.opacity(0.001)))
                        .frame(width: rect.width, height: rect.height)
                        .position(x: rect.midX, y: rect.midY)
                        .gesture(boxGesture(videoRect: videoRect))
                }
            }
            // 枠は動画の外にはみ出すことがあるので、動画の範囲で切る
            .mask(
                RoundedRectangle(cornerRadius: ReelTheme.cornerRadius, style: .continuous)
                    .frame(width: videoRect.width, height: videoRect.height)
                    .position(x: videoRect.midX, y: videoRect.midY)
            )
            .frame(width: geometry.size.width, height: geometry.size.height)
        }
    }

    private var currentPiece: Int { player.cuts.index(at: player.currentTime) }

    private var playbackControls: some View {
        VStack(spacing: 8) {
            HStack(spacing: 10) {
                Button {
                    player.togglePlay()
                } label: {
                    Image(systemName: player.isPlaying ? "pause.fill" : "play.fill")
                        .font(.system(size: 20))
                        .foregroundColor(ReelTheme.ink)
                        .frame(width: 42, height: 42)
                        .contentShape(Rectangle())
                }
                .accessibilityLabel(player.isPlaying ? L10n.string("一時停止") : L10n.string("再生"))
                .accessibilityIdentifier("review.play")

                // 書き出したときの長さ
                Text(verbatim: timeText(timeMap.outputTime(sourceTime: player.cuts.trim.upperBound)))
                    .font(ReelTheme.sans(17, weight: .medium))
                    .foregroundColor(ReelTheme.ink)
                    .monospacedDigit()
                    .contentTransition(.numericText())
                    .accessibilityIdentifier("review.length")

                Spacer(minLength: 0)

                if player.canUndo {
                    EditIconButton(icon: "arrow.uturn.backward", label: L10n.string("元に戻す")) { player.undo() }
                        .accessibilityIdentifier("review.undo")
                }
                if player.cuts.items.count > 1 {
                    let isRemoved = player.cuts.items[currentPiece].isRemoved
                    cutButton(
                        isRemoved ? "arrow.up.bin" : "trash",
                        title: isRemoved ? L10n.string("戻す") : L10n.string("消す"),
                        isEnabled: isRemoved || player.cuts.canRemove(at: currentPiece)
                    ) {
                        let index = currentPiece
                        player.edit { $0.toggleRemoved(at: index) }
                    }
                    .accessibilityIdentifier("review.remove")
                }
                cutButton("scissors", title: L10n.string("分ける"), isEnabled: player.cuts.canSplit(at: player.currentTime)) {
                    let time = player.currentTime
                    player.edit { $0.split(at: time) }
                }
                .accessibilityIdentifier("review.split")
            }
            .animation(.snappy(duration: 0.2), value: player.cuts)

            EditStrip(
                cuts: player.cuts,
                current: player.currentTime,
                frames: filmstrip,
                mark: tool == .speed ? .speed : (tool == .mosaic && showsFaceBox ? .mosaic : .none),
                onScrub: { time in
                    player.pause()
                    player.seek(to: time)
                },
                onTrim: { range, isFirst in player.trim(to: range, isFirst: isFirst) }
            )
            .frame(height: 72)
            .accessibilityIdentifier("review.strip")
        }
    }

    private func cutButton(_ icon: String, title: String, isEnabled: Bool, action: @escaping () -> Void) -> some View {
        Button {
            UIImpactFeedbackGenerator(style: .medium).impactOccurred()
            action()
        } label: {
            HStack(spacing: 6) {
                Image(systemName: icon).font(.system(size: 15))
                Text(title)
            }
            .font(ReelTheme.sans(15, weight: .medium))
            .lineLimit(1)
            .fixedSize()
            .foregroundColor(ReelTheme.accentDeep)
            .padding(.horizontal, 12)
            .frame(height: 42)
            .background(Capsule().fill(ReelTheme.accentSoft))
        }
        .buttonStyle(PressScaleStyle(scale: 0.95))
        .disabled(!isEnabled)
        .opacity(isEnabled ? 1 : 0.4)
    }

    // MARK: - Tools

    enum EditTool: String, CaseIterable, Identifiable {
        case mosaic, filter, music, speed

        var id: String { rawValue }

        var title: String {
            switch self {
            case .speed: return L10n.string("速さ")
            case .filter: return L10n.string("フィルター")
            case .mosaic: return L10n.string("モザイク")
            case .music: return L10n.string("音楽")
            }
        }

        var icon: String {
            switch self {
            case .speed: return "speedometer"
            case .filter: return "camera.filters"
            case .mosaic: return "face.dashed"
            case .music: return "music.note"
            }
        }
    }

    // 速さを変えられるのは全部録画だけ（タイムラプスは撮るときに間引いてある）
    private var availableTools: [EditTool] {
        EditTool.allCases.filter { $0 != .speed || result.track.isRealTime }
    }

    private var toolButtons: some View {
        ForEach(availableTools) { item in
            EditToolButton(icon: item.icon, title: item.title, isSelected: tool == item) {
                tool = tool == item ? nil : item
            }
            .accessibilityIdentifier("review.tool.\(item.rawValue)")
        }
    }

    @ViewBuilder
    private var toolPanel: some View {
        switch tool {
        case .speed: speedPanel
        case .filter: filterPanel
        case .mosaic: mosaicPanel
        case .music: musicPanel
        case nil: EmptyView()
        }
    }

    private var filterPanel: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 10) {
                ForEach(VideoFilter.allCases) { item in
                    Button {
                        filter = item
                    } label: {
                        VStack(spacing: 6) {
                            Group {
                                if let image = filterPreviews[item] {
                                    Image(uiImage: image).resizable().scaledToFill()
                                } else {
                                    ReelTheme.accentSoft
                                }
                            }
                            .frame(width: 76, height: 56)
                            .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 6, style: .continuous)
                                    .stroke(filter == item ? ReelTheme.accentDeep : Color.clear, lineWidth: 2)
                            )
                            Text(item.title)
                                .font(ReelTheme.sans(13))
                                .foregroundColor(filter == item ? ReelTheme.accentDeep : ReelTheme.secondary)
                        }
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private var mosaicPanel: some View {
        VStack(alignment: .leading, spacing: 12) {
            // モザイクはいつでもオン・オフでき、場面ごとに外すこともできる
            Toggle(isOn: Binding(
                get: { saveOption != .plain },
                set: { saveOption = $0 ? .hidden : .plain }
            )) {
                Text(L10n.string("顔にモザイク"))
                    .font(ReelTheme.sans(16))
                    .foregroundColor(ReelTheme.ink)
            }
            .tint(ReelTheme.accent)

            if showsFaceBox {
                // 分けてあれば、いまの部分だけ外せる
                if player.cuts.items.count > 1 {
                    Toggle(isOn: Binding(
                        get: { !player.cuts.items[currentPiece].isPlain },
                        set: { isOn in
                            let index = currentPiece
                            player.edit { $0.setPlain(!isOn, at: index) }
                        }
                    )) {
                        Text(L10n.string("この場面にもモザイク"))
                            .font(ReelTheme.sans(16))
                            .foregroundColor(ReelTheme.ink)
                    }
                    .tint(ReelTheme.accent)
                    .accessibilityIdentifier("review.pieceMosaic")
                }

                Toggle(isOn: Binding(
                    get: { saveOption == .both },
                    set: { saveOption = $0 ? .both : .hidden }
                )) {
                    Text(L10n.string("モザイクなしの動画も保存"))
                        .font(ReelTheme.sans(16))
                        .foregroundColor(ReelTheme.ink)
                }
                .tint(ReelTheme.accent)

                Picker(L10n.string("隠し方"), selection: Binding(
                    get: { hideStyle },
                    set: { newValue in
                        if newValue.isPro && !storeKit.isProUnlocked {
                            showPaywall = true
                        } else {
                            hideStyleRaw = newValue.rawValue
                        }
                    }
                )) {
                    ForEach(FaceHideStyle.allCases) { style in
                        Text(style.isPro && !storeKit.isProUnlocked ? "\(style.title) (Pro)" : style.title).tag(style)
                    }
                }
                .pickerStyle(.segmented)

                if hideStyle == .mosaic {
                    Picker(L10n.string("モザイクの形"), selection: $maskShapeRaw) {
                        ForEach(FaceMaskShape.allCases) { shape in
                            Text(shape.title).tag(shape.rawValue)
                        }
                    }
                    .pickerStyle(.segmented)
                }

                if hideStyle == .stamp {
                    HStack(spacing: 8) {
                        ForEach(FaceStamp.options, id: \.self) { option in
                            Button {
                                stamp = option
                            } label: {
                                Text(option)
                                    .font(.title2)
                                    .frame(width: 44, height: 44)
                                    .background(
                                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                                            .fill(option == stamp ? ReelTheme.accentSoft : Color.clear)
                                    )
                            }
                        }
                    }
                }
            }
        }
    }

    // 全部録画を、分けた部分ごとに等速・10倍・60倍…で書き出す（Pro）
    private var speedPanel: some View {
        EditChipRow {
            ForEach(SpeedPlan.rates, id: \.self) { rate in
                EditChip(
                    title: SpeedPlan.title(for: rate),
                    isSelected: player.cuts.items[currentPiece].rate == rate,
                    isLocked: rate != 1 && !storeKit.isProUnlocked
                ) {
                    if rate != 1 && !storeKit.isProUnlocked {
                        showPaywall = true
                    } else {
                        let index = currentPiece
                        player.edit { $0.setRate(rate, at: index) }
                    }
                }
            }
        }
    }

    private var musicPanel: some View {
        EditChipRow {
            ForEach(BGMTrack.allCases) { track in
                let isLocked = track.isPro && !storeKit.isProUnlocked
                EditChip(
                    title: track.title,
                    icon: track == .none ? "speaker.slash" : "music.note",
                    isSelected: bgm == track,
                    isLocked: isLocked
                ) {
                    if isLocked {
                        showPaywall = true
                    } else {
                        bgm = track
                    }
                }
            }
        }
    }

    // MARK: - Helpers

    private var timeMap: VideoTimeMap {
        let plan = player.cuts.speedPlan
        return VideoTimeMap(
            trim: player.cuts.trim,
            speed: result.track.isRealTime && !plan.isIdentity ? plan : nil,
            removed: player.cuts.removedRanges
        )
    }

    private func refreshLook() {
        player.applyLook(result: result, options: previewOptions)
    }

    private func loadPreviews() {
        let url = result.url
        DispatchQueue.global(qos: .userInitiated).async {
            let asset = AVURLAsset(url: url)
            let duration = asset.duration.seconds
            guard duration.isFinite, duration > 0 else { return }
            let generator = AVAssetImageGenerator(asset: asset)
            generator.maximumSize = CGSize(width: 240, height: 240)

            var frames: [UIImage] = []
            let count = 12
            for index in 0..<count {
                let time = CMTime(seconds: duration * (Double(index) + 0.5) / Double(count), preferredTimescale: 600)
                if let image = try? generator.copyCGImage(at: time, actualTime: nil) {
                    frames.append(UIImage(cgImage: image))
                }
            }

            // フィルターの見本は真ん中の1コマから作る
            var previews: [VideoFilter: UIImage] = [:]
            if let middle = try? generator.copyCGImage(at: CMTime(seconds: duration / 2, preferredTimescale: 600), actualTime: nil) {
                let context = CIContext()
                let source = CIImage(cgImage: middle)
                for item in VideoFilter.allCases {
                    if let output = context.createCGImage(item.apply(to: source), from: source.extent) {
                        previews[item] = UIImage(cgImage: output)
                    }
                }
            }

            DispatchQueue.main.async {
                filmstrip = frames
                filterPreviews = previews
            }
        }
    }

    private func timeText(_ seconds: Double) -> String {
        let total = max(0, Int(seconds.rounded()))
        return String(format: "%d:%02d", total / 60, total % 60)
    }

    private func displayedFaceRect(in videoRect: CGRect) -> CGRect? {
        guard var rect = result.track.rect(at: player.currentTime) else { return nil }
        // 操作中の移動・拡大をその場で反映する
        rect = FaceTrack.apply(
            FaceAdjustment(
                offset: CGSize(width: dragOffset.width / videoRect.width, height: dragOffset.height / videoRect.height),
                scale: pinchScale
            ),
            to: rect
        )
        return CGRect(
            x: videoRect.minX + rect.minX * videoRect.width,
            y: videoRect.minY + rect.minY * videoRect.height,
            width: rect.width * videoRect.width,
            height: rect.height * videoRect.height
        )
    }

    // 動かした量は、いま表示している区間（顔を検出し続けている間、または見失っている間）全体に反映する
    private func boxGesture(videoRect: CGRect) -> some Gesture {
        let drag = DragGesture()
            .onChanged { value in
                player.pause()
                dragOffset = value.translation
            }
            .onEnded { value in
                commitAdjustment(
                    offset: CGSize(width: value.translation.width / videoRect.width, height: value.translation.height / videoRect.height),
                    scale: 1
                )
                dragOffset = .zero
            }

        let pinch = MagnificationGesture()
            .updating($pinchScale) { value, state, _ in
                state = value
            }
            .onEnded { value in
                commitAdjustment(offset: .zero, scale: value)
            }

        return drag.simultaneously(with: pinch)
    }

    private func commitAdjustment(offset: CGSize, scale: CGFloat) {
        guard let segment = result.track.segment(at: player.currentTime) else { return }
        var adjustment = result.track.adjustments[segment] ?? FaceAdjustment()
        adjustment.offset.width += offset.width
        adjustment.offset.height += offset.height
        adjustment.scale = min(max(adjustment.scale * scale, 0.3), 4)
        result.track.adjustments[segment] = adjustment
        refreshLook()
    }

    private func exportOverlay(progress: Double) -> some View {
        VStack(spacing: 12) {
            ProgressView(value: progress)
                .tint(ReelTheme.accentDeep)
                .frame(width: 220)
            Text(L10n.format("書き出し中… %d%%", Int(progress * 100)))
                .font(ReelTheme.sans(13, weight: .medium))
                .foregroundColor(ReelTheme.ink)
        }
        .padding(24)
        .background(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .fill(ReelTheme.card)
                .shadow(color: .black.opacity(0.08), radius: 20)
        )
    }

    // MARK: - 書き出しと保存

    private func startExport() {
        player.pause()
        var base = previewOptions
        base.hidesFaces = true
        base.bgm = bgm
        base.trim = player.cuts.trim
        base.speed = player.cuts.speedPlan
        base.removed = player.cuts.removedRanges

        var jobs: [VideoExportOptions] = []
        if saveOption != .plain { jobs.append(base) }
        if saveOption != .hidden {
            var plain = base
            plain.hidesFaces = false
            jobs.append(plain)
        }

        exportProgress = 0
        // 長い録画は書き出しに数分かかる。途中で画面が消えて裏に回ると書き出しが止まるので、消灯させない
        UIApplication.shared.isIdleTimerDisabled = true
        runExports(jobs, index: 0, savedAll: true, savedAny: false)
    }

    private func runExports(_ jobs: [VideoExportOptions], index: Int, savedAll: Bool, savedAny: Bool) {
        guard index < jobs.count else {
            UIApplication.shared.isIdleTimerDisabled = false
            // どこにも残せなかったときは素の録画を消さずにこの画面に戻り、やり直せるようにする
            guard savedAny else {
                exportProgress = nil
                showExportFailed = true
                return
            }
            finish(outcome: savedAll)
            return
        }

        let total = Double(jobs.count)
        VideoExporter.export(
            result: result,
            options: jobs[index],
            progress: { value in
                exportProgress = (Double(index) + value) / total
            },
            completion: { url in
                guard let url else {
                    runExports(jobs, index: index + 1, savedAll: false, savedAny: savedAny)
                    return
                }
                // 端末内にも残す設定なら、最初に書き出せた動画（モザイクありを優先）をコピーしておく
                if storedVideoName == nil && MediaStore.keepsVideoInApp {
                    storedVideoName = MediaStore.storeVideo(copying: url)
                }
                // 写真に保存しない設定なら、アプリ内に残せたかどうかを結果にする
                guard RecordingSettings.savesToPhotos else {
                    try? FileManager.default.removeItem(at: url)
                    let stored = storedVideoName != nil
                    runExports(jobs, index: index + 1, savedAll: savedAll && stored, savedAny: savedAny || stored)
                    return
                }
                saveToPhotos(url) { success in
                    runExports(
                        jobs,
                        index: index + 1,
                        savedAll: savedAll && success,
                        savedAny: savedAny || success || storedVideoName != nil
                    )
                }
            }
        )
    }

    // サムネイルを作ってから素の録画を消し、呼び出し元に返す
    // 2.3：撮影中に区切っていたら、アプリ内の動画を区間ごとに切り分ける（素の録画を消す前に、区間ごとのサムネイルも作る）
    private func finish(outcome: Bool?) {
        player.stopAll()
        let timeMap = timeMap
        // サムネイルは、使う部分の真ん中から
        let middle = timeMap.sourceMidpoint(boundaries: [], index: 0, sourceDuration: player.cuts.duration)
        MediaStore.makeThumbnail(from: result, at: middle) { thumbnail in
            Task { @MainActor in
                let segments = await MediaStore.makeSegmentMedia(result: result, storedVideoName: storedVideoName, timeMap: timeMap)
                try? FileManager.default.removeItem(at: result.url)
                // 保存し終えたので、落ちたとき用の控えも片付ける
                SessionRecovery.clearRecording()
                exportProgress = nil
                // 切り分けたときは、元の1本は消えている
                let videoName = segments.contains { $0.videoFileName != nil } ? nil : storedVideoName
                onFinish(outcome, SessionMedia(
                    thumbnailFileName: thumbnail,
                    videoFileName: videoName,
                    awaySeconds: result.awaySeconds,
                    segments: segments
                ), wantsDetails)
            }
        }
    }

    private func saveToPhotos(_ url: URL, completion: @escaping (Bool) -> Void) {
        PHPhotoLibrary.shared().performChanges({
            _ = PHAssetChangeRequest.creationRequestForAssetFromVideo(atFileURL: url)
        }) { success, _ in
            try? FileManager.default.removeItem(at: url)
            DispatchQueue.main.async {
                completion(success)
            }
        }
    }
}

// MARK: - 再生

final class ReviewPlayer: ObservableObject {
    let player: AVPlayer
    @Published private(set) var currentTime: Double = 0
    @Published private(set) var isPlaying = false
    @Published private(set) var cuts = EditPieces(duration: 0)
    private var history: [EditPieces] = []
    private var beforeTrim: EditPieces?
    private var isSkipping = false

    private var timeObserver: Any?
    private var audioPlayer: AVAudioPlayer?
    private let asset: AVURLAsset

    init(url: URL) {
        asset = AVURLAsset(url: url)
        player = AVPlayer(playerItem: AVPlayerItem(asset: asset))
        player.actionAtItemEnd = .pause

        let seconds = asset.duration.seconds
        if seconds.isFinite, seconds > 0 {
            cuts = EditPieces(duration: seconds)
        }

        timeObserver = player.addPeriodicTimeObserver(forInterval: CMTime(value: 1, timescale: 30), queue: .main) { [weak self] time in
            guard let self else { return }
            guard !self.isSkipping else { return }
            self.currentTime = time.seconds
            guard self.isPlaying else { return }
            // 使う範囲の終わりまで来たら止める。消した部分は飛ばす
            if time.seconds >= (self.cuts.keptRanges.last?.upperBound ?? 0) - 0.02 {
                self.pause()
                self.seek(to: self.startTime)
            } else if let removed = self.cuts.removedRanges.first(where: { $0.lowerBound <= time.seconds && time.seconds < $0.upperBound - 0.01 }) {
                self.skip(to: removed.upperBound)
            }
        }
    }

    deinit {
        if let timeObserver {
            player.removeTimeObserver(timeObserver)
        }
    }

    // フィルター・モザイク・時刻の文字を、保存したときと同じようにプレビューへ反映する
    func applyLook(result: RecordingResult, options: VideoExportOptions) {
        let renderer = VideoExporter.FrameRenderer(result: result, options: options)
        let composition = AVVideoComposition(asset: asset) { request in
            let image = renderer.render(request.sourceImage, at: request.compositionTime.seconds)
            request.finish(with: image, context: nil)
        }
        player.currentItem?.videoComposition = composition
    }

    func setBGM(_ track: BGMTrack) {
        audioPlayer?.stop()
        audioPlayer = nil
        guard let url = track.url, let audio = try? AVAudioPlayer(contentsOf: url) else { return }
        audio.numberOfLoops = -1
        audio.volume = BGMRenderer.volume
        audio.prepareToPlay()
        audioPlayer = audio
        syncAudio()
        if isPlaying { audio.play() }
    }

    private var startTime: Double { cuts.keptRanges.first?.lowerBound ?? cuts.trim.lowerBound }
    var canUndo: Bool { !history.isEmpty }

    func edit(_ change: (inout EditPieces) -> Void) {
        var next = cuts
        change(&next)
        guard next != cuts else { return }
        history.append(cuts)
        cuts = next
    }

    func undo() {
        guard let last = history.popLast() else { return }
        cuts = last
        keepInsideTrim()
    }

    // つまみを引いている間は1回の編集として数え、動かしている端のコマを見せる
    func trim(to range: ClosedRange<Double>, isFirst: Bool) {
        pause()
        if isFirst { beforeTrim = cuts }
        let old = cuts.trim
        var next = cuts
        next.setTrim(range)
        guard next.trim != old else { return }
        if let beforeTrim { history.append(beforeTrim) }
        beforeTrim = nil
        cuts = next
        seek(to: cuts.trim.lowerBound != old.lowerBound ? cuts.trim.lowerBound : cuts.trim.upperBound)
    }

    private func keepInsideTrim() {
        if !cuts.trim.contains(currentTime) { seek(to: startTime) }
    }

    func play() {
        if currentTime < cuts.trim.lowerBound || currentTime >= (cuts.keptRanges.last?.upperBound ?? 0) - 0.05 {
            seek(to: startTime)
        }
        player.play()
        syncAudio()
        audioPlayer?.play()
        isPlaying = true
    }

    func pause() {
        player.pause()
        audioPlayer?.pause()
        isPlaying = false
    }

    func stopAll() {
        pause()
        audioPlayer?.stop()
    }

    func togglePlay() {
        isPlaying ? pause() : play()
    }

    // 再生を続けたまま先へ飛ぶ（音楽は止めない）
    private func skip(to seconds: Double) {
        isSkipping = true
        currentTime = seconds
        player.seek(to: CMTime(seconds: seconds, preferredTimescale: 600), toleranceBefore: .zero, toleranceAfter: .zero) { [weak self] _ in
            DispatchQueue.main.async { self?.isSkipping = false }
        }
    }

    func seek(to seconds: Double) {
        currentTime = seconds
        player.seek(to: CMTime(seconds: seconds, preferredTimescale: 600), toleranceBefore: .zero, toleranceAfter: .zero)
        syncAudio()
    }

    // BGM は、カットした範囲の頭から鳴り始めるように位置を合わせる
    private func syncAudio() {
        guard let audio = audioPlayer, audio.duration > 0 else { return }
        let offset = VideoTimeMap(trim: cuts.trim, speed: nil, removed: cuts.removedRanges).outputTime(sourceTime: currentTime)
        audio.currentTime = offset.truncatingRemainder(dividingBy: audio.duration)
    }
}

private struct PlayerLayerView: UIViewRepresentable {
    let player: AVPlayer

    func makeUIView(context: Context) -> PlayerUIView {
        let view = PlayerUIView()
        view.playerLayer.player = player
        view.playerLayer.videoGravity = .resizeAspect
        return view
    }

    func updateUIView(_ uiView: PlayerUIView, context: Context) {}
}

private final class PlayerUIView: UIView {
    var playerLayer: AVPlayerLayer {
        layer as! AVPlayerLayer
    }

    override class var layerClass: AnyClass {
        AVPlayerLayer.self
    }
}

// モザイクの枠の線。丸（楕円）か四角
private struct FaceBoxOutline: Shape {
    var isOval: Bool

    func path(in rect: CGRect) -> Path {
        isOval ? Path(ellipseIn: rect) : Path(rect)
    }
}
