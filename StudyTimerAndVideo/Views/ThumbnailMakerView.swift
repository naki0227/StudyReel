import AVFoundation
import PencilKit
import Photos
import PhotosUI
import SwiftData
import SwiftUI

// 3.1：自分の録画の一場面に、大きい文字とスタンプをのせて、動画のサムネイルを作る画面
struct ThumbnailMakerView: View {
    enum Tool: String, CaseIterable, Identifiable {
        case scene, text, sticker, shape

        var id: String { rawValue }

        var title: String {
            switch self {
            case .scene: return L10n.string("場面")
            case .text: return L10n.string("文字")
            case .sticker: return L10n.string("スタンプ")
            case .shape: return L10n.string("形")
            }
        }

        var icon: String {
            switch self {
            case .scene: return "photo"
            case .text: return "textformat"
            case .sticker: return "seal"
            case .shape: return "aspectratio"
            }
        }
    }

    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    @Query(sort: \StudySession.date, order: .reverse) private var sessions: [StudySession]
    @Query private var goals: [StudyGoal]
    @ObservedObject private var store = StickerStore.shared

    private let initialSessionID: UUID?
    private let initialShape: ThumbnailShape?

    @State private var design = ThumbnailDesign(shape: .wide)
    @State private var history: [ThumbnailDesign] = []
    @State private var selection: UUID?
    @State private var tool: Tool = .scene
    @State private var isReady = false
    @State private var facts = ThumbnailFacts()

    // 後ろの画像
    @State private var background: UIImage?
    @State private var sessionID: UUID?
    @State private var frames: [UIImage] = []
    @State private var frameTime = 0.0
    @State private var videoLength = 0.0
    @State private var frameTask: Task<Void, Never>?
    @State private var photoItem: PhotosPickerItem?

    // スタンプ
    @State private var stickerItem: PhotosPickerItem?
    @State private var isCutting = false
    @State private var isDrawing = false

    // 動かしている途中
    @State private var gestureStart: ThumbnailDesign?
    @FocusState private var isTyping: Bool

    @State private var sharing: SharedPicture?
    @State private var hasSaved = false
    @State private var message: String?

    init(sessionID: UUID? = nil, shape: ThumbnailShape? = nil) {
        initialSessionID = sessionID
        initialShape = shape
    }

    private var pictured: [StudySession] {
        Array(sessions.filter { $0.thumbnailFileName != nil || $0.videoFileName != nil }.prefix(60))
    }

    private func loadFacts() {
        let date = sessions.first { $0.id == sessionID }?.date ?? Date()
        facts = ThumbnailFacts(
            date: date,
            sessions: sessions.filter { !$0.isBreak }.map { ($0.date, $0.duration) },
            deadlines: goals.filter { $0.archivedAt == nil && !$0.isAchieved }.map(\.deadline)
        )
    }

    private var selected: ThumbnailItem? { design.items.first { $0.id == selection } }

    var body: some View {
        Group {
            if verticalSizeClass == .compact {
                HStack(spacing: 16) {
                    stage
                    VStack(spacing: 10) {
                        header
                        tools
                        ScrollView { panel }
                    }
                    .frame(maxWidth: 380)
                }
                .environment(\.wrapsEditChoices, true)
            } else {
                VStack(spacing: 12) {
                    header
                    stage
                    tools
                    panel.frame(height: 156, alignment: .top)
                }
                .frame(maxWidth: 720)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(ReelTheme.background.ignoresSafeArea())
        .tint(ReelTheme.accentDeep)
        .task { start() }
        .onChange(of: photoItem) { _, item in
            guard let item else { return }
            photoItem = nil
            usePhoto(item)
        }
        .onChange(of: stickerItem) { _, item in
            guard let item else { return }
            stickerItem = nil
            makeSticker(from: item)
        }
        .onChange(of: design) { hasSaved = false }
        .onChange(of: background) { hasSaved = false }
        .onChange(of: sessionID) { loadFacts() }
        .onDisappear { frameTask?.cancel() }
        .sheet(isPresented: $isDrawing) {
            StickerDrawingView { drawing in
                if let name = store.add(StickerStore.outlined(drawing)) { stick(.own(name), size: 0.4) }
            }
        }
        .sheet(item: $sharing) { picture in
            ShareSheet(items: [picture.image])
                .presentationDetents([.medium, .large])
        }
        .alert(message ?? "", isPresented: Binding(
            get: { message != nil },
            set: { if !$0 { message = nil } }
        )) {
            Button(L10n.string("OK"), role: .cancel) {}
        }
    }

    // MARK: - 上のボタン

    private var header: some View {
        HStack(spacing: 10) {
            EditIconButton(icon: "xmark", label: L10n.string("閉じる")) { dismiss() }
                .accessibilityIdentifier("thumb.close")
            if !history.isEmpty {
                EditIconButton(icon: "arrow.uturn.backward", label: L10n.string("元に戻す")) {
                    while let last = history.last, last == design { history.removeLast() }
                    guard let last = history.popLast() else { return }
                    isTyping = false
                    withAnimation(.snappy) { design = last }
                    if selected == nil { selection = nil }
                }
                .accessibilityIdentifier("thumb.undo")
            }
            Spacer()
            EditIconButton(icon: hasSaved ? "checkmark" : "square.and.arrow.down", label: L10n.string("写真に保存")) { save() }
                .accessibilityIdentifier("thumb.save")
            Button {
                finish()
                if let image = ThumbnailCanvas.render(design, background: background) { sharing = SharedPicture(image: image) }
            } label: {
                Label(L10n.string("共有する"), systemImage: "square.and.arrow.up")
                    .font(ReelTheme.sans(16, weight: .semibold))
                    .foregroundColor(.white)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .padding(.horizontal, 18)
                    .frame(height: 42)
                    .background(Capsule().fill(ReelTheme.accentDeep))
            }
            .buttonStyle(PressScaleStyle(scale: 0.96))
            .accessibilityIdentifier("thumb.share")
        }
    }

    // MARK: - 絵

    private var stage: some View {
        GeometryReader { geometry in
            let pixels = design.shape.pixelSize
            let scale = min(geometry.size.width / pixels.width, geometry.size.height / pixels.height)
            let size = CGSize(width: max(pixels.width * scale, 1), height: max(pixels.height * scale, 1))
            ZStack {
                ThumbnailCanvas(design: design, background: background, size: size)
                    .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                    .contentShape(Rectangle())
                    .gesture(panBackground(size))
                    .onTapGesture { finish() }
                    .accessibilityElement(children: .ignore)
                    .accessibilityIdentifier("thumb.stage")
                guides(size)
                ForEach(design.items) { item in
                    handle(item, size: size)
                }
            }
            .frame(width: size.width, height: size.height)
            .coordinateSpace(.named("stage"))
            .simultaneousGesture(pinch)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    // 真ん中にそろったときだけ出る線
    @ViewBuilder
    private func guides(_ size: CGSize) -> some View {
        if gestureStart != nil, let selected {
            Group {
                if selected.center.x == 0.5 { Rectangle().frame(width: 1, height: size.height) }
                if selected.center.y == 0.5 { Rectangle().frame(width: size.width, height: 1) }
            }
            .foregroundColor(.white.opacity(0.9))
            .allowsHitTesting(false)
        }
    }

    // 絵の上に重ねる、触るところ。選んでいるものには枠と、消すボタン・大きさのつまみが付く
    private func handle(_ item: ThumbnailItem, size: CGSize) -> some View {
        let isSelected = item.id == selection
        return ThumbnailItemArt(item: item, canvas: size)
            .hidden()
            .padding(6)
            .overlay {
                RoundedRectangle(cornerRadius: 4)
                    .strokeBorder(Color.white, lineWidth: 2)
                    .shadow(color: .black.opacity(0.4), radius: 1)
                    .opacity(isSelected ? 1 : 0)
            }
            .overlay {
                Color.clear
                    .contentShape(Rectangle())
                    .gesture(move(item, size: size))
                    .onTapGesture { select(item) }
                    .accessibilityElement()
                    .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
                    .accessibilityLabel(item.text ?? L10n.string("スタンプ"))
                    .accessibilityIdentifier("thumb.item")
            }
            .overlay(alignment: .topLeading) {
                if isSelected {
                    knob("xmark")
                        .onTapGesture {
                            UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                            change { $0.items.removeAll { $0.id == item.id } }
                            selection = nil
                        }
                        .accessibilityElement()
                        .accessibilityAddTraits(.isButton)
                        .accessibilityLabel(L10n.string("消す"))
                        .accessibilityIdentifier("thumb.remove")
                        .offset(x: -20, y: -20)
                }
            }
            .overlay(alignment: .bottomTrailing) {
                if isSelected {
                    knob("arrow.up.left.and.arrow.down.right")
                        .gesture(resize(item, size: size))
                        .accessibilityElement()
                        .accessibilityLabel(L10n.string("大きさ"))
                        .accessibilityIdentifier("thumb.resize")
                        .accessibilityAdjustableAction { direction in
                            change { Self.replace(item.scaled(by: direction == .increment ? 1.15 : 0.87, turn: 0), in: &$0) }
                        }
                        .offset(x: 20, y: 20)
                }
            }
            .rotationEffect(.degrees(item.angle))
            .position(x: item.center.x * size.width, y: item.center.y * size.height)
            .zIndex(isSelected ? 1 : 0)
    }

    private func knob(_ icon: String) -> some View {
        Image(systemName: icon)
            .font(.system(size: 12, weight: .bold))
            .foregroundColor(ReelTheme.ink)
            .frame(width: 28, height: 28)
            .background(Circle().fill(Color.white).shadow(color: .black.opacity(0.25), radius: 2))
            .padding(6)
            .contentShape(Rectangle())
    }

    // MARK: - 指の動き

    private func move(_ item: ThumbnailItem, size: CGSize) -> some Gesture {
        DragGesture(minimumDistance: 3, coordinateSpace: .named("stage"))
            .onChanged { value in
                beginGesture()
                selection = item.id
                guard let origin = gestureStart?.items.first(where: { $0.id == item.id }) else { return }
                let moved = origin.moved(to: CGPoint(
                    x: origin.center.x + value.translation.width / size.width,
                    y: origin.center.y + value.translation.height / size.height
                ))
                let now = design.items.first { $0.id == item.id }?.center
                if (moved.center.x == 0.5 && now?.x != 0.5) || (moved.center.y == 0.5 && now?.y != 0.5) {
                    UISelectionFeedbackGenerator().selectionChanged()
                }
                Self.replace(moved, in: &design)
            }
            .onEnded { _ in gestureStart = nil }
    }

    private func resize(_ item: ThumbnailItem, size: CGSize) -> some Gesture {
        DragGesture(minimumDistance: 0, coordinateSpace: .named("stage"))
            .onChanged { value in
                beginGesture()
                guard let origin = gestureStart?.items.first(where: { $0.id == item.id }) else { return }
                let center = CGPoint(x: origin.center.x * size.width, y: origin.center.y * size.height)
                Self.replace(origin.resized(center: center, from: value.startLocation, to: value.location), in: &design)
            }
            .onEnded { _ in gestureStart = nil }
    }

    private func panBackground(_ size: CGSize) -> some Gesture {
        DragGesture(minimumDistance: 5)
            .onChanged { value in
                guard let background else { return }
                beginGesture()
                guard let origin = gestureStart else { return }
                design.focus = origin.panned(by: value.translation, image: background.size, canvas: size).focus
            }
            .onEnded { _ in gestureStart = nil }
    }

    // 2本の指。選んでいるもの、なければ後ろの画像の大きさを変える
    private var pinch: some Gesture {
        MagnifyGesture().simultaneously(with: RotateGesture())
            .onChanged { value in
                beginGesture()
                guard let origin = gestureStart else { return }
                let factor = value.first?.magnification ?? 1
                if let item = origin.items.first(where: { $0.id == selection }) {
                    Self.replace(item.scaled(by: factor, turn: value.second?.rotation.degrees ?? 0), in: &design)
                } else {
                    design.zoom = min(max(origin.zoom * factor, 1), 4)
                }
            }
            .onEnded { _ in gestureStart = nil }
    }

    private func beginGesture() {
        guard gestureStart == nil else { return }
        gestureStart = design
        remember()
    }

    private static func replace(_ item: ThumbnailItem, in design: inout ThumbnailDesign) {
        guard let index = design.items.firstIndex(where: { $0.id == item.id }) else { return }
        design.items[index].center = item.center
        design.items[index].size = item.size
        design.items[index].angle = item.angle
    }

    private func remember() {
        guard history.last != design else { return }
        history.append(design)
        if history.count > 60 { history.removeFirst() }
    }

    private func change(_ edit: (inout ThumbnailDesign) -> Void) {
        remember()
        withAnimation(reduceMotion ? nil : .snappy) { edit(&design) }
    }

    private func select(_ item: ThumbnailItem) {
        if item.text == nil {
            isTyping = false
        } else {
            // もう一度押すと書き直せる
            if selection == item.id { isTyping = true }
            tool = .text
        }
        selection = item.id
    }

    private func finish() {
        isTyping = false
        selection = nil
    }

    // ぺたっと貼る
    private func stick(_ content: ThumbnailItem.Content, size: CGFloat) {
        remember()
        // 続けて貼っても重ならないように、少しずつずらす
        let count = design.items.filter { $0.text == nil }.count
        let spots = [CGPoint(x: 0.5, y: 0.5), CGPoint(x: 0.24, y: 0.74), CGPoint(x: 0.74, y: 0.3), CGPoint(x: 0.24, y: 0.28), CGPoint(x: 0.6, y: 0.76)]
        let item = ThumbnailItem(content: content, center: spots[count % spots.count], size: size, angle: [-6, 5, -4, 7][count % 4])
        withAnimation(reduceMotion ? nil : .spring(duration: 0.32, bounce: 0.35)) { design.items.append(item) }
        selection = item.id
        UIImpactFeedbackGenerator(style: .rigid).impactOccurred()
    }

    // MARK: - 道具

    private var tools: some View {
        HStack(spacing: 4) {
            ForEach(Tool.allCases) { item in
                EditToolButton(icon: item.icon, title: item.title, isSelected: tool == item) {
                    isTyping = false
                    withAnimation(.snappy(duration: 0.25)) { tool = item }
                }
                .accessibilityIdentifier("thumb.tool.\(item.rawValue)")
            }
        }
    }

    @ViewBuilder
    private var panel: some View {
        switch tool {
        case .scene: scenePanel
        case .text: textPanel
        case .sticker: stickerPanel
        case .shape:
            EditChipRow {
                ForEach(ThumbnailShape.allCases) { shape in
                    EditChip(title: shape.title, icon: shape.icon, isSelected: design.shape == shape) {
                        guard design.shape != shape else { return }
                        change {
                            $0 = $0.reshaped(shape)
                            if let background { $0.focus = ThumbnailDesign.startingFocus(image: background.size, shape: shape) }
                        }
                    }
                }
            }
        }
    }

    private var scenePanel: some View {
        VStack(spacing: 12) {
            if frames.count > 1 {
                FrameStrip(frames: frames, position: videoLength > 0 ? frameTime / videoLength : 0) { place in
                    frameTime = place * videoLength
                    loadFrame()
                }
                .frame(height: 50)
            }
            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(spacing: 8) {
                    PhotosPicker(selection: $photoItem, matching: .images) {
                        addTile("photo.badge.plus", title: L10n.string("写真"), width: 74, height: 84)
                    }
                    .accessibilityIdentifier("thumb.scene.photo")
                    ForEach(Array(pictured.enumerated()), id: \.element.id) { index, session in
                        Button { use(session) } label: {
                            Color.clear
                                .frame(width: 74, height: 84)
                                .overlay { SessionThumbnail(fileName: session.thumbnailFileName, subject: session.subject) }
                                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                                .overlay {
                                    if session.id == sessionID {
                                        RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(ReelTheme.accentDeep, lineWidth: 3)
                                    }
                                }
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(session.displayTitle)
                        .accessibilityIdentifier("thumb.scene.\(index)")
                    }
                }
            }
            .frame(height: 84)
        }
    }

    private var textPanel: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                TextField(L10n.string("文字"), text: typed, axis: .vertical)
                    .font(ReelTheme.serif(18))
                    .foregroundColor(ReelTheme.ink)
                    .lineLimit(1...2)
                    .focused($isTyping)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 9)
                    .frame(minHeight: 44)
                    .background(RoundedRectangle(cornerRadius: ReelTheme.cornerRadius, style: .continuous).fill(ReelTheme.card))
                    .accessibilityIdentifier("thumb.text.field")
                    .onChange(of: isTyping) { _, typing in if typing { remember() } }
                if isTyping {
                    EditIconButton(icon: "checkmark", label: L10n.string("完了")) { isTyping = false }
                        .accessibilityIdentifier("thumb.text.done")
                } else {
                    ForEach(ThumbnailColor.allCases) { color in
                        Button { paint(color) } label: {
                            Circle()
                                .fill(color.color)
                                .frame(width: 28, height: 28)
                                .overlay(Circle().strokeBorder(ReelTheme.line, lineWidth: color == .white ? 1 : 0))
                                .padding(4)
                                .overlay(Circle().strokeBorder(ReelTheme.accentDeep, lineWidth: textColor == color ? 2 : 0))
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(colorName(color))
                        .accessibilityAddTraits(textColor == color ? .isSelected : [])
                        .accessibilityIdentifier("thumb.color.\(color.rawValue)")
                    }
                }
            }
            EditChipRow {
                ForEach(facts.phrases, id: \.self) { phrase in
                    EditChip(title: phrase, icon: "plus", isSelected: false) { addText(phrase) }
                }
            }
        }
    }

    private var stickerPanel: some View {
        VStack(spacing: 10) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    PhotosPicker(selection: $stickerItem, matching: .images) {
                        if isCutting {
                            ProgressView()
                                .frame(width: 70, height: 70)
                                .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(ReelTheme.accentSoft))
                        } else {
                            addTile("scissors", title: L10n.string("写真"), width: 70, height: 70)
                        }
                    }
                    .disabled(isCutting)
                    .accessibilityLabel(L10n.string("写真から作る"))
                    .accessibilityIdentifier("thumb.sticker.photo")
                    Button { isDrawing = true } label: {
                        addTile("pencil.and.scribble", title: L10n.string("描く"), width: 70, height: 70)
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("thumb.sticker.draw")
                    ForEach(store.names, id: \.self) { name in
                        Button { stick(.own(name), size: 0.4) } label: {
                            if let image = store.image(name) {
                                Image(uiImage: image).resizable().scaledToFit()
                                    .shadow(color: .black.opacity(0.2), radius: 1.5, y: 1)
                                    .padding(4)
                                    .frame(width: 70, height: 70)
                                    .contentShape(Rectangle())
                            }
                        }
                        .buttonStyle(PressScaleStyle())
                        .accessibilityLabel(L10n.string("スタンプ"))
                        .accessibilityIdentifier("thumb.sticker.own")
                        .contextMenu {
                            Button(role: .destructive) { store.remove(name) } label: {
                                Label(L10n.string("消す"), systemImage: "trash")
                            }
                        }
                    }
                }
            }
            .frame(height: 70)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 14) {
                    ForEach(facts.stickers, id: \.id) { sticker in
                        Button { stick(.record(sticker), size: sticker.id == "ring" ? 0.36 : 0.42) } label: {
                            RecordStickerArt(sticker: sticker, width: sticker.id == "ring" ? 70 : 92)
                                .frame(height: 74)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(PressScaleStyle())
                        .accessibilityLabel(L10n.string("スタンプ"))
                        .accessibilityIdentifier("thumb.sticker.\(sticker.id)")
                    }
                }
                .padding(.horizontal, 2)
            }
            .frame(height: 76)
        }
    }

    private func addTile(_ icon: String, title: String, width: CGFloat, height: CGFloat) -> some View {
        VStack(spacing: 6) {
            Image(systemName: icon).font(.system(size: 20, weight: .light))
            Text(title)
                .font(ReelTheme.sans(13, weight: .medium))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .foregroundColor(ReelTheme.accentDeep)
        .padding(.horizontal, 4)
        .frame(width: width, height: height)
        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(ReelTheme.accentSoft))
    }

    // MARK: - 文字

    // 書き直す文字。選んでいなければ、いちばん上にある文字
    private var editedText: ThumbnailItem? {
        if let selected, selected.text != nil { return selected }
        return design.items.last { $0.text != nil }
    }

    private var textColor: ThumbnailColor? {
        if case .text(_, let color)? = editedText?.content { return color }
        return nil
    }

    private var typed: Binding<String> {
        Binding {
            editedText?.text ?? ""
        } set: { value in
            guard let target = editedText, case .text(_, let color) = target.content,
                  let index = design.items.firstIndex(where: { $0.id == target.id }) else {
                if !value.isEmpty {
                    design.items.append(ThumbnailItem(content: .text(value, .white), center: CGPoint(x: 0.5, y: 0.5), size: 0.2))
                }
                return
            }
            design.items[index].content = .text(value, color)
        }
    }

    private func addText(_ text: String) {
        remember()
        let item = ThumbnailItem(
            content: .text(text, textColor ?? .white),
            center: CGPoint(x: 0.5, y: editedText == nil ? 0.45 : 0.7),
            size: text == ThumbnailDesign.title ? 0.2 : 0.13
        )
        withAnimation(reduceMotion ? nil : .spring(duration: 0.32, bounce: 0.3)) { design.items.append(item) }
        selection = item.id
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
    }

    private func paint(_ color: ThumbnailColor) {
        guard let target = editedText, let text = target.text else { return }
        change { design in
            guard let index = design.items.firstIndex(where: { $0.id == target.id }) else { return }
            design.items[index].content = .text(text, color)
        }
    }

    private func colorName(_ color: ThumbnailColor) -> String {
        switch color {
        case .white: return L10n.string("白")
        case .sky: return L10n.string("テーマの色")
        case .ink: return L10n.string("黒")
        }
    }

    // MARK: - 後ろの画像

    private func start() {
        guard !isReady else { return }
        isReady = true
        let first = pictured.first { $0.id == initialSessionID }
            ?? pictured.first { !$0.isBreak && MediaStore.videoURL(named: $0.videoFileName) != nil }
            ?? pictured.first
        sessionID = first?.id
        loadFacts()
        let size = MediaStore.imageSize(named: first?.thumbnailFileName)
        let shape = initialShape ?? (size.map { $0.height > $0.width ? .tall : .wide } ?? .wide)
        design = .starting(shape: shape, ring: facts.stickers.first { $0.id == "ring" })
        if let first { use(first) }
    }

    private func use(_ session: StudySession) {
        frameTask?.cancel()
        sessionID = session.id
        frames = []
        videoLength = 0
        if let image = MediaStore.thumbnail(named: session.thumbnailFileName) { setBackground(image) }
        guard let url = MediaStore.videoURL(named: session.videoFileName) else { return }
        frameTask = Task {
            let asset = AVURLAsset(url: url)
            guard let length = try? await asset.load(.duration).seconds, length.isFinite, length > 0, !Task.isCancelled else { return }
            videoLength = length
            frameTime = length * 0.5
            if let image = await Self.frame(of: asset, at: frameTime, longest: 1920), !Task.isCancelled { setBackground(image) }
            var strip: [UIImage] = []
            for index in 0..<8 {
                guard let image = await Self.frame(of: asset, at: length * (Double(index) + 0.5) / 8, longest: 200), !Task.isCancelled else { return }
                strip.append(image)
            }
            frames = strip
        }
    }

    // 帯をなぞったとき。なぞるのが速いときは、途中のコマは飛ばす
    private func loadFrame() {
        guard let session = sessions.first(where: { $0.id == sessionID }), let url = MediaStore.videoURL(named: session.videoFileName) else { return }
        frameTask?.cancel()
        let time = frameTime
        frameTask = Task {
            try? await Task.sleep(for: .milliseconds(40))
            guard !Task.isCancelled, let image = await Self.frame(of: AVURLAsset(url: url), at: time, longest: 1920), !Task.isCancelled else { return }
            background = image
        }
    }

    private static func frame(of asset: AVURLAsset, at seconds: Double, longest: CGFloat) async -> UIImage? {
        let generator = AVAssetImageGenerator(asset: asset)
        generator.appliesPreferredTrackTransform = true
        generator.maximumSize = CGSize(width: longest, height: longest)
        generator.requestedTimeToleranceBefore = CMTime(seconds: 0.2, preferredTimescale: 600)
        generator.requestedTimeToleranceAfter = CMTime(seconds: 0.2, preferredTimescale: 600)
        guard let result = try? await generator.image(at: CMTime(seconds: seconds, preferredTimescale: 600)) else { return nil }
        return UIImage(cgImage: result.image)
    }

    private func setBackground(_ image: UIImage) {
        // 縦横の比が同じ画像なら、見せるところは変えない
        let before = background.map { $0.size.width / max($0.size.height, 1) } ?? 0
        if abs(before - image.size.width / max(image.size.height, 1)) > 0.02 {
            design.focus = ThumbnailDesign.startingFocus(image: image.size, shape: design.shape)
            design.zoom = 1
        }
        background = image
    }

    private func usePhoto(_ item: PhotosPickerItem) {
        frameTask?.cancel()
        frameTask = Task {
            guard let data = try? await item.loadTransferable(type: Data.self) else { return }
            let image = await Task.detached(priority: .userInitiated) {
                UIImage(data: data).map { StickerStore.resized($0, longest: 2400) }
            }.value
            guard let image, !Task.isCancelled else { return }
            sessionID = nil
            frames = []
            setBackground(image)
        }
    }

    private func makeSticker(from item: PhotosPickerItem) {
        isCutting = true
        Task {
            defer { isCutting = false }
            guard let data = try? await item.loadTransferable(type: Data.self) else { return }
            let sticker = await Task.detached(priority: .userInitiated) {
                UIImage(data: data).map(StickerStore.cutOut)
            }.value
            guard let sticker, let name = store.add(sticker) else { return }
            stick(.own(name), size: 0.5)
        }
    }

    // MARK: - 保存

    private func save() {
        finish()
        guard let image = ThumbnailCanvas.render(design, background: background) else { return }
        Task {
            let status = await PHPhotoLibrary.requestAuthorization(for: .addOnly)
            guard status == .authorized || status == .limited else {
                message = L10n.string("設定アプリで写真への追加を許可してください。")
                return
            }
            do {
                try await PHPhotoLibrary.shared().performChanges {
                    _ = PHAssetChangeRequest.creationRequestForAsset(from: image)
                }
                UINotificationFeedbackGenerator().notificationOccurred(.success)
                withAnimation(.snappy) { hasSaved = true }
            } catch {
                message = L10n.string("写真に保存できませんでした。")
            }
        }
    }
}

private struct SharedPicture: Identifiable {
    let id = UUID()
    let image: UIImage
}

// 動画のどのコマを使うか。なぞって選ぶ
private struct FrameStrip: View {
    let frames: [UIImage]
    let position: Double
    let onScrub: (Double) -> Void

    var body: some View {
        GeometryReader { geometry in
            let width = geometry.size.width, height = geometry.size.height
            ZStack(alignment: .leading) {
                HStack(spacing: 0) {
                    ForEach(Array(frames.enumerated()), id: \.offset) { _, image in
                        Color.clear
                            .frame(maxWidth: .infinity)
                            .frame(height: height - 6)
                            .overlay(Image(uiImage: image).resizable().scaledToFill())
                            .clipped()
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                Capsule()
                    .fill(Color.white)
                    .frame(width: 6, height: height)
                    .shadow(color: .black.opacity(0.45), radius: 2)
                    .offset(x: min(max(width * position - 3, 0), width - 6))
            }
            .frame(height: height)
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0).onChanged { value in
                onScrub(min(max(value.location.x / max(width, 1), 0), 0.99))
            })
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(L10n.string("再生位置"))
        .accessibilityIdentifier("thumb.frames")
        .accessibilityAdjustableAction { direction in
            onScrub(min(max(position + (direction == .increment ? 0.05 : -0.05), 0), 0.99))
        }
    }
}

// MARK: - 描く

// 指で描いて、自分のスタンプにする
private struct StickerDrawingView: View {
    let onDone: (UIImage) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var canvas = PKCanvasView()
    @State private var ink = 0

    private let inks: [UIColor] = [UIColor(ReelTheme.ink), UIColor(ReelTheme.accentDeep), UIColor(ReelTheme.accent), .white]

    var body: some View {
        VStack(spacing: 18) {
            HStack {
                EditIconButton(icon: "xmark", label: L10n.string("閉じる")) { dismiss() }
                EditIconButton(icon: "arrow.uturn.backward", label: L10n.string("元に戻す")) { canvas.undoManager?.undo() }
                Spacer()
                Button(L10n.string("完了")) { finish() }
                    .font(ReelTheme.sans(16, weight: .semibold))
                    .foregroundColor(.white)
                    .padding(.horizontal, 20)
                    .frame(height: 42)
                    .background(Capsule().fill(ReelTheme.accentDeep))
                    .accessibilityIdentifier("draw.done")
            }
            StickerInkCanvas(canvas: canvas, color: inks[ink])
                .aspectRatio(1, contentMode: .fit)
                .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(ReelTheme.accentSoft))
                .accessibilityIdentifier("draw.canvas")
            HStack(spacing: 16) {
                ForEach(inks.indices, id: \.self) { index in
                    Button { ink = index } label: {
                        Circle()
                            .fill(Color(uiColor: inks[index]))
                            .frame(width: 38, height: 38)
                            .overlay(Circle().strokeBorder(ReelTheme.line, lineWidth: 1))
                            .padding(5)
                            .overlay(Circle().strokeBorder(ReelTheme.accentDeep, lineWidth: ink == index ? 3 : 0))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(L10n.string("色"))
                    .accessibilityAddTraits(ink == index ? .isSelected : [])
                    .accessibilityIdentifier("draw.ink.\(index)")
                }
            }
            Spacer(minLength: 0)
        }
        .padding(16)
        .frame(maxWidth: 560)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(ReelTheme.background.ignoresSafeArea())
        .interactiveDismissDisabled()
    }

    private func finish() {
        let drawing = canvas.drawing
        if !drawing.bounds.isEmpty {
            var image = UIImage()
            UITraitCollection(userInterfaceStyle: .light).performAsCurrent {
                image = drawing.image(from: drawing.bounds.insetBy(dx: -10, dy: -10), scale: 3)
            }
            onDone(image)
        }
        dismiss()
    }
}

private struct StickerInkCanvas: UIViewRepresentable {
    let canvas: PKCanvasView
    let color: UIColor

    func makeUIView(context: Context) -> PKCanvasView {
        canvas.drawingPolicy = .anyInput
        canvas.overrideUserInterfaceStyle = .light
        canvas.backgroundColor = .clear
        canvas.isOpaque = false
        canvas.isScrollEnabled = false
        canvas.tool = PKInkingTool(.pen, color: color, width: 14)
        return canvas
    }

    func updateUIView(_ uiView: PKCanvasView, context: Context) {
        uiView.tool = PKInkingTool(.pen, color: color, width: 14)
    }
}
