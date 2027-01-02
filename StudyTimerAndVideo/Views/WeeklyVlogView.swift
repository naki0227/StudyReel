import Photos
import SwiftData
import SwiftUI
import UniformTypeIdentifiers

// 期間の動画を、BGM付きの短い Vlog にまとめる画面。
// 3.1：開くとすぐ再生して見せ、場面の並べ替えと削除もその場で映る。書き出すのは共有か保存のときだけ
struct WeeklyVlogView: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var storeKit: StoreKitManager
    @AppStorage(OverlayFont.storageKey) private var overlayFontRaw = OverlayFont.defaultFont.rawValue
    @Query(sort: \StudySession.date) private var sessions: [StudySession]
    @AppStorage(VlogClipLabels.whenKey) private var labelWhen = true
    @AppStorage(VlogClipLabels.subjectKey) private var labelSubject = true
    @AppStorage(VlogClipLabels.durationKey) private var labelDuration = true
    @AppStorage(VlogClipLabels.breakKey) private var labelBreak = true
    @AppStorage(VlogClipLabels.noteKey) private var labelNote = true
    // 3.1：下に出す合計。オープニングにも出るので、はじめは出さない
    @AppStorage("vlog_label_total") private var labelTotal = false
    // 3.1：オープニングの文字
    @AppStorage("vlog_label_opening") private var labelOpening = true

    @State private var week: WeeklyVlogWeek

    // 3.0：ホームの「今年の Reel」から開いたときは、今年を選んだ状態で開く
    // 3.1：目標を渡すと、その目標の勉強だけの Vlog になる
    init(initialWeek: WeeklyVlogWeek = .thisWeek, goal: StudyGoal? = nil) {
        _week = State(initialValue: initialWeek)
        self.goal = goal
    }

    private let goal: StudyGoal?
    @Query private var materials: [StudyMaterial]
    @Query(sort: \PastPaperResult.date) private var papers: [PastPaperResult]
    @State private var goalRange: GoalVlogRange = .all
    // nil は、まだ決めていない（目標の教材の教科から決める）
    @State private var goalSubjects: Set<String>?
    @AppStorage("goal_vlog_card") private var showsGoalCard = true
    @State private var endingCard: CGImage?
    @State private var orientation: WeeklyVlogOrientation = .portrait
    // 3.0：向きの初期値は、その期間の記録に多い向き。自分で選んだあとは変えない
    @State private var userPickedOrientation = false
    @State private var bgm: BGMTrack = .lofiStudy
    @State private var length: VlogLength = .auto
    @StateObject private var preview = VlogPreview()
    @State private var tool: VlogTool?
    // 見せる準備（素材づくり）の進み具合。準備ができたら nil
    @State private var preparing: Double?
    @State private var prepareTask: Task<Void, Never>?
    @State private var dragging: String?
    @State private var isFirstMove = true
    @State private var isSharing = false
    // 書き出しの進み具合
    @State private var progress: Double?
    @State private var makeTask: Task<Void, Never>?
    @State private var outputURL: URL?
    // 期間を変えた直後は、前の並べ替えを引き継がない
    @State private var startsFresh = false
    @State private var showPaywall = false
    @State private var showThumbnail = false
    @State private var message: String?
    // 共有カードと同じ設定（「ハッシュタグをつける」）
    @AppStorage(StudyShareView.hashtagKey) private var addsHashtags = true

    // MARK: - 期間

    private var interval: DateInterval? {
        guard let goal else { return week.interval() }
        return goalRange.interval(createdAt: goal.createdAt, deadline: goal.deadline, achievedAt: goal.achievedAt)
    }

    private var tier: ReelTier? {
        guard goal != nil else { return week.materialTier }
        return interval.map { GoalVlogPlan.tier($0) }
    }

    private var includesBreaks: Bool { goal == nil && week.includesBreaks }

    private func isIncluded(_ session: StudySession) -> Bool {
        guard goal != nil, let goalSubjects else { return true }
        return goalSubjects.contains(session.subject)
    }

    // その期間に勉強した教科（時間の長い順）
    private var studiedSubjects: [String] {
        guard let interval else { return [] }
        let studies = sessions.filter { interval.contains($0.date) && !$0.isBreak }
        return Dictionary(grouping: studies, by: \.subject)
            .mapValues { $0.reduce(0) { $0 + $1.duration } }
            .sorted { $0.value != $1.value ? $0.value > $1.value : $0.key < $1.key }
            .map(\.key)
    }

    // ひとことは、その日と1週間の Vlog に出す（月と年は1場面が短くて読めない）
    private var showsNotes: Bool { tier == nil || tier == .week }

    private var weekSessions: [StudySession] {
        guard let interval = interval else { return [] }
        return sessions.filter {
            interval.contains($0.date)
                && isIncluded($0)
                && (includesBreaks || !$0.isBreak)
                && MediaStore.videoURL(named: $0.videoFileName) != nil
        }
    }

    // 休憩は Vlog に入っても、勉強時間の合計には数えない。
    // 動画のない記録も含めて、その期間の記録をすべて数える（タイトルの合計と同じ数にする。動画がある記録だけだと、1本の中に違う数字が2つ出た）
    private var totalStudy: Int {
        guard let interval = interval else {
            return weekSessions.filter { !$0.isBreak }.reduce(0) { $0 + $1.duration }
        }
        return sessions.filter { interval.contains($0.date) && !$0.isBreak && isIncluded($0) }.reduce(0) { $0 + $1.duration }
    }

    // 動画の下にずっと出す一言。「今日 3時間12分 · 12日連続」
    private var caption: String {
        let streak = StudyStreak.count(days: Set(sessions.filter { !$0.isBreak }.map { Calendar.current.startOfDay(for: $0.date) }))
        let total = "\(goal?.title ?? week.title) \(WeeklyVlogMaker.durationText(totalStudy))"
        return streak >= 2 ? L10n.format("%@ · %d日連続", total, streak) : total
    }

    // 3.0：共有するとき、動画と一緒に渡す文。共有カード（StudyShareSummary.message）と同じ形。
    // X のように文章も受け取れるアプリでは、そのまま投稿の文になる（Instagram などは動画だけ）
    //   今週の勉強（1月3日 – 1月9日）
    //   合計 5時間45分 · 6日
    //   数学 3時間35分 / 物理 1時間20分 / 英語 50分
    //   #勉強垢 #勉強記録 #StudyReel
    private var shareMessage: String {
        let headline = goal?.title ?? week.headline
        let isToday = goal == nil && week == .today
        guard let interval = interval else { return headline }
        let calendar = Calendar.current
        let studies = sessions.filter { interval.contains($0.date) && !$0.isBreak && isIncluded($0) }
        let formatter = DateFormatter()
        formatter.locale = Locale.current
        let range: String
        if isToday {
            formatter.setLocalizedDateFormatFromTemplate("MMMdEEE")
            range = formatter.string(from: interval.start)
        } else {
            formatter.setLocalizedDateFormatFromTemplate("MMMd")
            let last = interval.end.addingTimeInterval(-1)
            range = "\(formatter.string(from: interval.start)) – \(formatter.string(from: last))"
        }
        let total = studies.reduce(0) { $0 + $1.duration }
        var lines = [L10n.format("%@（%@）", headline, range)]
        if isToday {
            lines.append(L10n.format("合計 %@", WeeklyVlogMaker.durationText(total)))
        } else {
            let days = Set(studies.map { calendar.startOfDay(for: $0.date) }).count
            lines.append(L10n.format("合計 %@ · %d日", WeeklyVlogMaker.durationText(total), days))
        }
        let bySubject = Dictionary(grouping: studies, by: \.subject).mapValues { $0.reduce(0) { $0 + $1.duration } }
        let top = bySubject.sorted { $0.value > $1.value }.prefix(3)
        if !top.isEmpty {
            lines.append(top.map { "\($0.key) \(WeeklyVlogMaker.durationText($0.value))" }.joined(separator: " / "))
        }
        if addsHashtags {
            lines.append(L10n.string("#勉強垢 #勉強記録 #StudyReel"))
        }
        return lines.joined(separator: "\n")
    }

    enum VlogTool: String, CaseIterable, Identifiable {
        case subjects, text, card, music, length, orientation

        var id: String { rawValue }

        var title: String {
            switch self {
            case .subjects: return L10n.string("教科")
            case .card: return L10n.string("カード")
            case .text: return L10n.string("文字")
            case .music: return L10n.string("音楽")
            case .length: return L10n.string("長さ")
            case .orientation: return L10n.string("向き")
            }
        }

        var icon: String {
            switch self {
            case .subjects: return "book.closed"
            case .card: return "checkmark.seal"
            case .text: return "textformat"
            case .music: return "music.note"
            case .length: return "timer"
            case .orientation: return "rectangle.portrait.rotate"
            }
        }
    }

    // 文字の設定。変わったらプレビューの文字だけを描き直す
    private var textSettings: [Bool] {
        [labelOpening, labelWhen, labelSubject, labelDuration, labelTotal, labelBreak, labelNote, showsGoalCard]
    }

    // 場面ごとのひとことと、教科を出さない印
    private var words: [String] {
        showsNotes ? weekSessions.map { "\($0.note ?? "")|\($0.hidesSubject)" } : []
    }

    private var tools: [VlogTool] {
        VlogTool.allCases.filter { goal != nil || ($0 != .subjects && $0 != .card) }
    }

    var body: some View {
        NavigationStack {
            observed
            .background(ReelTheme.background.ignoresSafeArea())
            .navigationTitle(goal?.title ?? "Vlog")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(L10n.string("閉じる")) { dismiss() }
                        .foregroundColor(ReelTheme.ink)
                }
                ToolbarItem(placement: .primaryAction) {
                    Button {
                        preview.pause()
                        showThumbnail = true
                    } label: {
                        Image(systemName: "photo.artframe")
                    }
                    .foregroundColor(ReelTheme.ink)
                    .accessibilityLabel(L10n.string("サムネイルを作る"))
                    .accessibilityIdentifier("vlog.thumbnail")
                }
            }
            .fullScreenCover(isPresented: $showThumbnail) {
                ThumbnailMakerView(
                    sessionID: weekSessions.filter { !$0.isBreak }.max { $0.duration < $1.duration }?.id,
                    shape: weekSessions.isEmpty ? nil : (orientation == .portrait ? .tall : .wide)
                )
            }
            .sheet(isPresented: $showPaywall) {
                PaywallView()
            }
            .sheet(isPresented: $isSharing) {
                if let outputURL {
                    ShareSheet(items: [outputURL, shareMessage])
                        .presentationDetents([.medium, .large])
                }
            }
            .alert(message ?? "", isPresented: Binding(
                get: { message != nil },
                set: { if !$0 { message = nil } }
            )) {
                Button(L10n.string("OK"), role: .cancel) {}
            }
            .onAppear {
                chooseGoalSubjects()
                preview.setBGM(playableBGM)
                open()
            }
            .onDisappear {
                CloudBackup.markChanged()
                prepareTask?.cancel()
                makeTask?.cancel()
                preview.stop()
                resetOutput()
            }
        }
        .tint(ReelTheme.accentDeep)
    }

    // 期間を変えたら、場面を組み直す（型の推論が重くなるので、body から分けておく）
    private var page: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                periodPicker

                if weekSessions.isEmpty {
                    emptyState
                } else {
                    editor
                }

                // 3.1：ホームから移した。今年の何日分がたまっているか
                if goal == nil, week != .thisYear {
                    HomeYearReelRow(sessions: sessions) { week = .thisYear }
                }
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 12)
        }
        .onChange(of: week) {
            userPickedOrientation = false
            open()
        }
        .onChange(of: goalRange) {
            userPickedOrientation = false
            open()
        }
        .onChange(of: goalSubjects) { before, _ in if before != nil { open() } }
        .onChange(of: words) {
            resetOutput()
            preview.update(options: makeOptions())
        }
    }

    private var observed: some View {
        page
            .onChange(of: orientation) { prepare(keepsEdits: true) }
            .onChange(of: length) { prepare(keepsEdits: true) }
            .onChange(of: bgm) {
                resetOutput()
                preview.setBGM(playableBGM)
            }
            .onChange(of: textSettings) {
                resetOutput()
                preview.update(options: makeOptions())
            }
            .onChange(of: preview.scenes) { resetOutput() }
    }

    @ViewBuilder
    private var periodPicker: some View {
        if goal != nil {
            Picker(L10n.string("期間"), selection: $goalRange) {
                ForEach(GoalVlogRange.allCases) { item in
                    Text(item.title).tag(item)
                }
            }
            .pickerStyle(.segmented)
        } else {
            Picker(L10n.string("週"), selection: $week) {
                ForEach(WeeklyVlogWeek.allCases) { item in
                    Text(item.title).tag(item)
                }
            }
            .pickerStyle(.segmented)
        }
    }

    // MARK: - 編集

    private var partLengths: [Double] {
        var lengths = [WeeklyVlogMaker.titleSeconds]
        lengths += preview.scenes.map(\.seconds)
        if goalCard != nil { lengths.append(WeeklyVlogMaker.endingSeconds) }
        return lengths
    }

    private var editor: some View {
        VStack(spacing: 14) {
            editing.disabled(progress != nil)
            output
        }
    }

    private var editing: some View {
        VStack(spacing: 14) {
            VlogStage(
                clock: preview.clock,
                aspect: orientation == .portrait ? 9 / 16 : 16 / 9,
                preparing: preparing,
                onTap: {
                    dragging = nil
                    preview.togglePlay()
                }
            )
            .containerRelativeFrame(.vertical) { height, _ in height * (orientation == .portrait ? (tool == nil ? 0.52 : 0.44) : 0.3) }
            .frame(maxWidth: .infinity)

            HStack(spacing: 12) {
                VlogSeekBar(
                    clock: preview.clock,
                    lengths: partLengths,
                    onSeek: { time in
                        preview.pause()
                        preview.seek(to: time)
                    }
                )
                if preview.canUndo {
                    EditIconButton(icon: "arrow.uturn.backward", label: L10n.string("元に戻す")) {
                        withAnimation(.snappy) { preview.undo() }
                    }
                    .accessibilityIdentifier("vlog.undo")
                }
            }
            .frame(height: 42)
            .opacity(preview.scenes.isEmpty ? 0 : 1)

            sceneStrip

            HStack(spacing: 4) {
                ForEach(tools) { item in
                    EditToolButton(icon: item.icon, title: item.title, isSelected: tool == item) {
                        withAnimation(.snappy(duration: 0.25)) { tool = tool == item ? nil : item }
                    }
                    .accessibilityIdentifier("vlog.tool.\(item.rawValue)")
                }
            }
            toolPanel
        }
    }

    private var sceneStrip: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(spacing: 8) {
                    ForEach(Array(preview.scenes.enumerated()), id: \.element.id) { index, scene in
                        sceneTile(scene, index: index)
                            .onDrag {
                                dragging = scene.id
                                isFirstMove = true
                                preview.pause()
                                return NSItemProvider(object: scene.id as NSString)
                            }
                            .onDrop(of: [.text], delegate: SceneDrop(target: scene.id, dragging: $dragging, isFirstMove: $isFirstMove, preview: preview))
                    }
                }
                .padding(.vertical, 8)
                .padding(.trailing, 8)
            }
            .frame(height: 104)
            .onChange(of: preview.currentID) { _, id in
                guard let id, dragging == nil else { return }
                withAnimation { proxy.scrollTo(id, anchor: .center) }
            }
        }
    }

    private func sceneTile(_ scene: VlogScene, index: Int) -> some View {
        let isCurrent = preview.currentID == scene.id
        return Color.clear
            .frame(width: orientation == .portrait ? 62 : 112, height: 88)
            .background(ReelTheme.accentSoft)
            .overlay {
                if let poster = preview.posters[scene.id] {
                    Image(uiImage: poster).resizable().scaledToFill()
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay {
                if isCurrent {
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .strokeBorder(ReelTheme.accentDeep, lineWidth: 3)
                }
            }
            .contentShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            .onTapGesture {
                dragging = nil
                preview.pause()
                preview.showScene(scene.id)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityAddTraits(isCurrent ? [.isButton, .isSelected] : .isButton)
            .accessibilityLabel(scene.clip.subject)
            .accessibilityIdentifier("vlog.scene.\(index)")
            .overlay(alignment: .topTrailing) {
                if isCurrent, preview.scenes.count > 1 {
                    Button {
                        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                        preview.pause()
                        withAnimation(.snappy) { preview.remove(scene.id) }
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 12, weight: .bold))
                            .foregroundColor(.white)
                            .frame(width: 26, height: 26)
                            .background(Circle().fill(ReelTheme.ink))
                            .padding(6)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .offset(x: 12, y: -12)
                    .accessibilityLabel(L10n.string("消す"))
                    .accessibilityIdentifier("vlog.scene.remove")
                }
            }
            .zIndex(isCurrent ? 1 : 0)
    }

    @ViewBuilder
    private var toolPanel: some View {
        switch tool {
        case .subjects:
            EditChipRow {
                ForEach(studiedSubjects, id: \.self) { subject in
                    let isOn = goalSubjects?.contains(subject) ?? true
                    EditChip(title: subject, icon: isOn ? "checkmark" : nil, isSelected: isOn) {
                        var next = goalSubjects ?? Set(studiedSubjects)
                        if isOn { next.remove(subject) } else { next.insert(subject) }
                        // 全部外すと何も残らないので、最後の1つは外さない
                        if !next.isDisjoint(with: studiedSubjects) { goalSubjects = next }
                    }
                    .accessibilityIdentifier("vlog.subject.\(subject)")
                }
            }
        case .card:
            EditChipRow {
                labelChip(goal?.achievedScore == nil ? L10n.string("勉強時間") : L10n.string("点数"), isOn: $showsGoalCard)
            }
        case .text:
            wordsRow
            EditChipRow {
                labelChip(L10n.string("オープニング"), isOn: $labelOpening)
                labelChip(week == .today ? L10n.string("時間帯") : L10n.string("日付"), isOn: $labelWhen)
                labelChip(L10n.string("教科"), isOn: $labelSubject)
                labelChip(L10n.string("勉強時間"), isOn: $labelDuration)
                labelChip(L10n.string("合計"), isOn: $labelTotal)
                // 休憩が入るのは今日の Vlog だけなので、休憩の記録があるときだけ出す
                if weekSessions.contains(where: \.isBreak) {
                    labelChip(L10n.string("休憩"), isOn: $labelBreak)
                }
                if showsNotes, weekSessions.contains(where: { $0.note?.isEmpty == false && !$0.isBreak }) {
                    labelChip(L10n.string("ひとこと"), isOn: $labelNote)
                }
            }
        case .music:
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
        case .length:
            EditChipRow {
                ForEach(VlogLength.allCases) { item in
                    EditChip(title: item.title, isSelected: length == item) { length = item }
                }
            }
        case .orientation:
            EditChipRow {
                ForEach(WeeklyVlogOrientation.allCases) { item in
                    EditChip(
                        title: item.title,
                        icon: item == .portrait ? "rectangle.portrait" : "rectangle",
                        isSelected: orientation == item
                    ) {
                        userPickedOrientation = true
                        orientation = item
                    }
                }
            }
        case nil:
            EmptyView()
        }
    }

    // 3.1：いまの場面に出す言葉。書くとその場で映る
    @ViewBuilder
    private var wordsRow: some View {
        if showsNotes,
           let id = (preview.scenes.first { $0.id == preview.currentID } ?? preview.scenes.first)?.clip.sessionID,
           let session = sessions.first(where: { $0.id == id }) {
            ClipWordsRow(
                note: Binding {
                    session.note ?? ""
                } set: { value in
                    pauseOnScene(of: id)
                    session.note = value.isEmpty ? nil : value
                },
                hidesSubject: Binding {
                    session.hidesSubject
                } set: { value in
                    pauseOnScene(of: id)
                    session.hidesSubject = value
                },
                subject: session.subject,
                isBreak: session.isBreak
            )
            .id(id)
        }
    }

    private func pauseOnScene(of sessionID: UUID) {
        if preview.clock.isPlaying { preview.pause() }
        let current = preview.scenes.first { $0.id == preview.currentID }
        if current?.clip.sessionID != sessionID, let scene = preview.scenes.first(where: { $0.clip.sessionID == sessionID }) {
            preview.showScene(scene.id)
        }
    }

    // MARK: - 目標

    private func chooseGoalSubjects() {
        guard let goal, goalSubjects == nil else { return }
        goalSubjects = GoalVlogPlan.initialSubjects(
            materials: materials.map { ($0.id, $0.subject) },
            goalMaterials: goal.materialIDs,
            studied: studiedSubjects
        )
    }

    private var goalCard: CGImage? { goal != nil && showsGoalCard ? endingCard : nil }

    // 本番の点数を記録してあれば点数のカード、なければ勉強時間のカード（共有カードと同じもの）
    private func renderGoalCard() {
        guard let goal else { return }
        let studies = sessions.filter { !$0.isBreak && isIncluded($0) && $0.date < (interval?.end ?? .distantFuture) }
        let content = GoalCardContent(
            goal: goal,
            progress: GoalProgress(goal: goal, sessions: studies, papers: papers),
            series: nil,
            photo: studies.last { $0.thumbnailFileName != nil }.flatMap { MediaStore.thumbnail(named: $0.thumbnailFileName) }
        )
        let kind: GoalCardKind = goal.achievedScore != nil && goal.isAchieved ? .achieved : .progress
        let renderer = ImageRenderer(content: GoalShareCard(kind: kind, content: content).frame(width: 360, height: 640))
        renderer.scale = 3
        endingCard = renderer.cgImage
    }

    // 押すたびに出す・出さないが切り替わる
    private func labelChip(_ title: String, isOn: Binding<Bool>) -> some View {
        EditChip(title: title, icon: isOn.wrappedValue ? "checkmark" : nil, isSelected: isOn.wrappedValue) {
            isOn.wrappedValue.toggle()
        }
    }

    // MARK: - 共有と保存

    @ViewBuilder
    private var output: some View {
        if let progress {
            HStack(spacing: 14) {
                ProgressView(value: progress)
                    .tint(ReelTheme.accentDeep)
                Text(verbatim: "\(Int(progress * 100))%")
                    .font(ReelTheme.sans(17, weight: .medium))
                    .foregroundColor(ReelTheme.ink)
                    .monospacedDigit()
                EditIconButton(icon: "xmark", label: L10n.string("キャンセル")) { makeTask?.cancel() }
            }
            .frame(height: 52)
        } else {
            HStack(spacing: 10) {
                Button {
                    export { url in saveToPhotos(url) }
                } label: {
                    Label(L10n.string("保存"), systemImage: "square.and.arrow.down")
                        .font(ReelTheme.sans(16, weight: .semibold))
                        .foregroundColor(ReelTheme.accentDeep)
                        .lineLimit(1)
                        .padding(.horizontal, 22)
                        .frame(minHeight: 52)
                        .background(Capsule().fill(ReelTheme.accentSoft))
                }
                .accessibilityLabel(L10n.string("写真に保存"))
                .accessibilityIdentifier("vlog.save")
                Button {
                    export { _ in isSharing = true }
                } label: {
                    Label(L10n.string("共有する"), systemImage: "square.and.arrow.up")
                        .font(ReelTheme.sans(16, weight: .semibold))
                        .foregroundColor(.white)
                        .frame(maxWidth: .infinity, minHeight: 52)
                        .background(Capsule().fill(ReelTheme.accentDeep))
                }
                .accessibilityIdentifier("vlog.share")
            }
            .buttonStyle(PressScaleStyle(scale: 0.97))
            .disabled(preview.scenes.isEmpty || preparing != nil)
            .opacity(preview.scenes.isEmpty || preparing != nil ? 0.4 : 1)

            Toggle(L10n.string("ハッシュタグをつける"), isOn: $addsHashtags)
                .font(ReelTheme.sans(16))
                .foregroundColor(ReelTheme.ink)
                .tint(ReelTheme.accent)
        }
    }

    private var emptyState: some View {
        VStack(spacing: 10) {
            Image(systemName: "film.stack")
                .font(.system(size: 30, weight: .light))
                .foregroundColor(ReelTheme.accent)
            Text(L10n.string("この期間の動画はまだありません"))
                .font(ReelTheme.serif(18))
                .foregroundColor(ReelTheme.ink)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 60)
    }

    // MARK: - 動作

    private var playableBGM: BGMTrack {
        bgm.isPro && !storeKit.isProUnlocked ? .none : bgm
    }

    private var periodSessions: [StudySession] {
        guard tier != nil, let interval = interval else { return [] }
        return sessions.filter { interval.contains($0.date) && !$0.isBreak && isIncluded($0) }
    }

    private func makeOptions() -> WeeklyVlogOptions {
        let isPro = storeKit.isProUnlocked
        let tier = self.tier
        var options = WeeklyVlogOptions(
            orientation: orientation,
            bgm: playableBGM,
            font: OverlayFont.resolved(rawValue: overlayFontRaw, isPro: isPro),
            showsWatermark: RecordingSettings.showsWatermark(isPro: isPro),
            headline: goal?.title ?? week.openingTitle,
            period: goal == nil ? week.period() : interval.map { GoalVlogPlan.period($0) } ?? "",
            length: length.seconds,
            caption: labelTotal ? caption : nil,
            showsTimeOfDay: tier == nil,
            labels: VlogClipLabels(showsWhen: labelWhen, showsSubject: labelSubject, showsDuration: labelDuration, showsBreak: labelBreak, showsNote: labelNote)
        )
        options.ending = goalCard
        if showsNotes {
            for session in weekSessions {
                if let note = session.note { options.notes[session.id] = note }
                if session.hidesSubject { options.hidesSubjectOf.insert(session.id) }
            }
        }
        options.showsOpeningText = labelOpening
        options.labelsByMonth = tier == .year
        options.showsDateBadge = tier == .year
        if tier != nil {
            // 合計は、その期間の勉強の記録すべてから（Vlog に入れない日の分も）
            let studies = periodSessions
            options.totalStudySeconds = studies.reduce(0) { $0 + $1.duration }
            options.monthStudySeconds = Dictionary(grouping: studies) { WeeklyVlogMaker.monthKey($0.date) }
                .mapValues { $0.reduce(0) { $0 + $1.duration } }
        }
        return options
    }

    // 期間を選んだとき。その期間の記録に多い向きを決めてから、見せる準備をする
    private func open() {
        prepareTask?.cancel()
        makeTask?.cancel()
        resetOutput()
        preview.clear()
        guard !weekSessions.isEmpty else { return }
        preparing = 0
        let names = weekSessions.compactMap(\.thumbnailFileName)
        prepareTask = Task {
            // カードは画面を出してから描く
            await Task.yield()
            guard !Task.isCancelled else { return }
            renderGoalCard()
            if !userPickedOrientation {
                let sizes = await Task.detached(priority: .userInitiated) {
                    names.compactMap { MediaStore.imageSize(named: $0) }
                }.value
                guard !Task.isCancelled else { return }
                let suggested = WeeklyVlogMaker.majorityOrientation(sizes)
                if !sizes.isEmpty, suggested != orientation {
                    // 向きが変わると prepare が呼ばれる
                    startsFresh = true
                    orientation = suggested
                    return
                }
            }
            prepare(keepsEdits: false)
        }
    }

    // 入れる場面を集めて、プレビューに渡す
    private func prepare(keepsEdits: Bool) {
        let keepsEdits = keepsEdits && !startsFresh
        startsFresh = false
        prepareTask?.cancel()
        makeTask?.cancel()
        resetOutput()
        let tier = self.tier
        // 今日は元の動画から。それ以外は日ごとの素材から（素材は日の記録が変わったときだけ作り直す）
        let todayClips = tier == nil ? WeeklyVlogMaker.clips(from: sessions, in: week) : []
        // 素材は1日の記録全部で1つなので、教科でしぼるときも全部の記録で探して、あとから抜き出す
        let allStudies = sessions.filter { !$0.isBreak && (interval?.contains($0.date) ?? false) }
        let sourcesByDay = Dictionary(grouping: allStudies.compactMap(ReelSource.init(session:))) { ReelMaterialPlan.dayKey($0.date) }
        let wanted: Set<UUID>? = goal == nil ? nil : Set(periodSessions.map(\.id))
        // 日が少ないうちは元の動画から作るので、元の動画も日ごとに
        let originalsByDay = Dictionary(grouping: periodSessions.compactMap(WeeklyVlogClip.init(session:))) { ReelMaterialPlan.dayKey($0.date) }
        let options = makeOptions()
        // ユーザーが待っているので、裏で作っている素材づくりより先にする
        ReelMaterialPreparer.cancel()
        preparing = 0
        prepareTask = Task {
            let scenes: [VlogScene]
            if let tier {
                let keys = Set(sourcesByDay.keys).union(originalsByDay.keys).sorted()
                var days: [ReelDay] = []
                for (index, key) in keys.enumerated() {
                    // 作ってある素材を集める。まだない日は、作るのを待たずに元の動画から見せる
                    let material = await ReelMaterialStore.shared.readyMaterial(tier, day: key, sources: sourcesByDay[key] ?? [])?
                        .filtered(keeping: wanted)
                    guard !Task.isCancelled else { return }
                    let originals = originalsByDay[key] ?? []
                    days.append(ReelDay(
                        day: key,
                        studySeconds: max(
                            originals.reduce(0) { $0 + $1.studySeconds },
                            material?.items.reduce(0) { $0 + $1.studySeconds } ?? 0
                        ),
                        materialClips: material.map { WeeklyVlogMaker.clips(from: [$0]) } ?? [],
                        materialFrames: material?.items.reduce(0) { $0 + $1.frames } ?? 0,
                        originalClips: originals
                    ))
                    preparing = Double(index + 1) / Double(max(keys.count, 1))
                }
                // 長さを決めて、日数で分ける（おまかせのときは期間ごとの長さ）
                let policy = ReelLengthPolicy.of(tier)
                let planned = ReelPlanner.plan(days: days, length: options.length ?? policy.target, minPerDay: policy.minPerDay)
                scenes = VlogScene.make(clips: planned.clips, seconds: planned.seconds)
            } else {
                let seconds = await WeeklyVlogMaker.allocatedSeconds(clips: todayClips, length: options.length)
                scenes = VlogScene.make(clips: todayClips, seconds: seconds)
            }
            guard !Task.isCancelled else { return }
            preparing = nil
            guard !scenes.isEmpty else {
                message = L10n.string("Vlogを作れませんでした。空き容量を確認してください。")
                return
            }
            // 待っている間に文字の設定を変えていることがあるので、作り直して渡す
            preview.load(scenes, options: makeOptions(), keepsEdits: keepsEdits)
        }
    }

    // 共有か保存のときだけ書き出す。何も変えていなければ、前に書き出したものを使う
    private func export(then action: @escaping (URL) -> Void) {
        if let outputURL {
            action(outputURL)
            return
        }
        let scenes = preview.scenes
        guard !scenes.isEmpty else { return }
        let options = makeOptions()
        preview.suspendLoading()
        progress = 0
        UIApplication.shared.isIdleTimerDisabled = true
        makeTask = Task {
            let work = Task.detached(priority: .userInitiated) {
                try await WeeklyVlogMaker.make(clips: scenes.map(\.clip), options: options, plan: scenes.map(\.seconds)) { value in
                    Task { @MainActor in
                        if progress != nil { progress = value }
                    }
                }
            }
            let result = await withTaskCancellationHandler { await work.result } onCancel: { work.cancel() }
            UIApplication.shared.isIdleTimerDisabled = false
            progress = nil
            makeTask = nil
            preview.resumeLoading()
            switch result {
            case .success(let url):
                guard !Task.isCancelled else {
                    try? FileManager.default.removeItem(at: url)
                    return
                }
                outputURL = url
                action(url)
            case .failure(let error):
                if !(error is CancellationError) && !Task.isCancelled {
                    message = L10n.string("Vlogを作れませんでした。空き容量を確認してください。")
                }
            }
        }
    }

    private func resetOutput() {
        if let outputURL {
            try? FileManager.default.removeItem(at: outputURL)
        }
        outputURL = nil
    }

    private func saveToPhotos(_ url: URL) {
        Task {
            let status = await PHPhotoLibrary.requestAuthorization(for: .addOnly)
            guard status == .authorized || status == .limited else {
                message = L10n.string("設定アプリで写真への追加を許可してください。")
                return
            }
            do {
                try await PHPhotoLibrary.shared().performChanges {
                    _ = PHAssetChangeRequest.creationRequestForAssetFromVideo(atFileURL: url)
                }
                message = L10n.string("写真に保存しました。")
            } catch {
                message = L10n.string("写真に保存できませんでした。")
            }
        }
    }
}

// MARK: - 見せるところ

// いまのコマと文字。触ると再生と一時停止
private struct VlogStage: View {
    @ObservedObject var clock: VlogClock
    let aspect: CGFloat
    let preparing: Double?
    let onTap: () -> Void

    var body: some View {
        ZStack {
            ReelTheme.accentSoft
            if let picture = clock.picture {
                Image(uiImage: picture).resizable()
                if let text = clock.text {
                    Image(uiImage: text).resizable().opacity(clock.textOpacity)
                }
            }
            if let preparing {
                ProgressView(value: preparing)
                    .progressViewStyle(.circular)
                    .controlSize(.large)
                    .tint(ReelTheme.accentDeep)
            } else if clock.picture != nil, !clock.isPlaying {
                Image(systemName: "play.fill")
                    .font(.system(size: 28))
                    .foregroundColor(.white)
                    .frame(width: 68, height: 68)
                    .background(Circle().fill(Color.black.opacity(0.35)))
            }
        }
        .aspectRatio(aspect, contentMode: .fit)
        .clipShape(RoundedRectangle(cornerRadius: ReelTheme.cornerRadius, style: .continuous))
        .contentShape(Rectangle())
        .onTapGesture(perform: onTap)
        .accessibilityElement(children: .ignore)
        .accessibilityAddTraits(.isButton)
        .accessibilityLabel(clock.isPlaying ? L10n.string("一時停止") : L10n.string("再生"))
        .accessibilityIdentifier("vlog.preview")
    }
}

// 場面ごとに区切った再生の帯。触ったところへ動く
private struct VlogSeekBar: View {
    @ObservedObject var clock: VlogClock
    let lengths: [Double]
    let onSeek: (Double) -> Void

    var body: some View {
        let total = max(lengths.reduce(0, +), 0.1)
        HStack(spacing: 12) {
            GeometryReader { geometry in
                let width = geometry.size.width
                ZStack(alignment: .leading) {
                    Capsule().fill(ReelTheme.line)
                    Capsule().fill(ReelTheme.accentDeep)
                        .frame(width: width * min(clock.time / total, 1))
                    // 多すぎるときは区切らない
                    if lengths.count <= 40 {
                        ForEach(Array(marks(total: total).enumerated()), id: \.offset) { _, mark in
                            Rectangle().fill(ReelTheme.background)
                                .frame(width: 3)
                                .offset(x: width * mark - 1.5)
                        }
                    }
                }
                .frame(height: 8)
                .frame(maxHeight: .infinity)
                .contentShape(Rectangle())
                .gesture(DragGesture(minimumDistance: 0).onChanged { value in
                    onSeek(min(max(value.location.x / max(width, 1), 0), 0.999) * total)
                })
            }
            Text(verbatim: timeText(total))
                .font(ReelTheme.sans(17, weight: .medium))
                .foregroundColor(ReelTheme.ink)
                .monospacedDigit()
                .contentTransition(.numericText())
                .accessibilityIdentifier("vlog.length")
        }
        .animation(.snappy, value: lengths)
    }

    private func marks(total: Double) -> [Double] {
        var sum = 0.0
        return lengths.dropLast().map { length in
            sum += length
            return sum / total
        }
    }

    private func timeText(_ seconds: Double) -> String {
        let value = Int(seconds.rounded())
        return String(format: "%d:%02d", value / 60, value % 60)
    }
}

// 場面を長押しで引いて、並べ替える
private struct SceneDrop: DropDelegate {
    let target: String
    @Binding var dragging: String?
    @Binding var isFirstMove: Bool
    let preview: VlogPreview

    func dropEntered(info: DropInfo) {
        guard let dragging, dragging != target else { return }
        let isFirst = isFirstMove
        isFirstMove = false
        UISelectionFeedbackGenerator().selectionChanged()
        withAnimation(.snappy) { preview.move(dragging, to: target, isFirst: isFirst) }
    }

    func dropUpdated(info: DropInfo) -> DropProposal? { DropProposal(operation: .move) }

    func performDrop(info: DropInfo) -> Bool {
        dragging = nil
        return true
    }
}
