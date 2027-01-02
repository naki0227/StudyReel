import AVKit
import Photos
import SwiftData
import SwiftUI

// 1週間ぶんの動画を、BGM付きの短いVlogにまとめる画面
struct WeeklyVlogView: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var storeKit: StoreKitManager
    @AppStorage(OverlayFont.storageKey) private var overlayFontRaw = OverlayFont.defaultFont.rawValue
    @Query(sort: \StudySession.date) private var sessions: [StudySession]
    @AppStorage(VlogClipLabels.whenKey) private var labelWhen = true
    @AppStorage(VlogClipLabels.subjectKey) private var labelSubject = true
    @AppStorage(VlogClipLabels.durationKey) private var labelDuration = true
    @AppStorage(VlogClipLabels.breakKey) private var labelBreak = true
    // 3.1：下に出す合計。オープニングにも出るので、はじめは出さない
    @AppStorage("vlog_label_total") private var labelTotal = false
    // 3.1：オープニングの文字
    @AppStorage("vlog_label_opening") private var labelOpening = true

    @State private var week: WeeklyVlogWeek

    // 3.0：ホームの「今年の Reel」から開いたときは、今年を選んだ状態で開く
    init(initialWeek: WeeklyVlogWeek = .thisWeek) {
        _week = State(initialValue: initialWeek)
    }
    @State private var orientation: WeeklyVlogOrientation = .portrait
    // 3.0：向きの初期値は、その期間の記録に多い向き。自分で選んだあとは変えない
    @State private var userPickedOrientation = false
    @State private var bgm: BGMTrack = .lofiStudy
    @State private var length: VlogLength = .auto
    @State private var progress: Double?
    @State private var makeTask: Task<Void, Never>?
    @State private var outputURL: URL?
    @State private var player: AVPlayer?
    @State private var showPaywall = false
    @State private var message: String?
    // 共有カードと同じ設定（「ハッシュタグをつける」）
    @AppStorage(StudyShareView.hashtagKey) private var addsHashtags = true

    private var weekSessions: [StudySession] {
        guard let interval = week.interval() else { return [] }
        return sessions.filter {
            interval.contains($0.date)
                && (week.includesBreaks || !$0.isBreak)
                && MediaStore.videoURL(named: $0.videoFileName) != nil
        }
    }

    // 休憩は Vlog に入っても、勉強時間の合計には数えない。
    // 動画のない記録も含めて、その期間の記録をすべて数える（タイトルの合計と同じ数にする。動画がある記録だけだと、1本の中に違う数字が2つ出た）
    private var totalStudy: Int {
        guard let interval = week.interval() else {
            return weekSessions.filter { !$0.isBreak }.reduce(0) { $0 + $1.duration }
        }
        return sessions.filter { interval.contains($0.date) && !$0.isBreak }.reduce(0) { $0 + $1.duration }
    }

    // 動画の下にずっと出す一言。「今日 3時間12分 · 12日連続」
    private var caption: String {
        let streak = StudyStreak.count(days: Set(sessions.filter { !$0.isBreak }.map { Calendar.current.startOfDay(for: $0.date) }))
        let total = "\(week.title) \(WeeklyVlogMaker.durationText(totalStudy))"
        return streak >= 2 ? L10n.format("%@ · %d日連続", total, streak) : total
    }

    // 3.0：共有するとき、動画と一緒に渡す文。共有カード（StudyShareSummary.message）と同じ形。
    // X のように文章も受け取れるアプリでは、そのまま投稿の文になる（Instagram などは動画だけ）
    //   今週の勉強（1月3日 – 1月9日）
    //   合計 5時間45分 · 6日
    //   数学 3時間35分 / 物理 1時間20分 / 英語 50分
    //   #勉強垢 #勉強記録 #StudyReel
    private var shareMessage: String {
        guard let interval = week.interval() else { return week.headline }
        let calendar = Calendar.current
        let studies = sessions.filter { interval.contains($0.date) && !$0.isBreak }
        let formatter = DateFormatter()
        formatter.locale = Locale.current
        let range: String
        if week == .today {
            formatter.setLocalizedDateFormatFromTemplate("MMMdEEE")
            range = formatter.string(from: interval.start)
        } else {
            formatter.setLocalizedDateFormatFromTemplate("MMMd")
            let last = interval.end.addingTimeInterval(-1)
            range = "\(formatter.string(from: interval.start)) – \(formatter.string(from: last))"
        }
        let total = studies.reduce(0) { $0 + $1.duration }
        var lines = [L10n.format("%@（%@）", week.headline, range)]
        if week == .today {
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

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    Picker(L10n.string("週"), selection: $week) {
                        ForEach(WeeklyVlogWeek.allCases) { item in
                            Text(item.isPro && !storeKit.isProUnlocked ? "\(item.title) Pro" : item.title).tag(item)
                        }
                    }
                    .pickerStyle(.segmented)

                    if weekSessions.isEmpty {
                        emptyState
                    } else if let outputURL, let player {
                        result(url: outputURL, player: player)
                    } else {
                        summary
                        settings
                        makeButton
                    }

                    // 3.1：ホームから移した。今年の何日分がたまっているか
                    if week != .thisYear {
                        HomeYearReelRow(sessions: sessions) { week = .thisYear }
                    }
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 12)
            }
            .background(ReelTheme.background.ignoresSafeArea())
            .navigationTitle(L10n.string("Vlog・SNS用の動画"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(L10n.string("閉じる")) { dismiss() }
                        .foregroundColor(ReelTheme.ink)
                }
            }
            .sheet(isPresented: $showPaywall) {
                PaywallView()
            }
            .alert(message ?? "", isPresented: Binding(
                get: { message != nil },
                set: { if !$0 { message = nil } }
            )) {
                Button(L10n.string("OK"), role: .cancel) {}
            }
            .onChange(of: week) {
                resetOutput()
                userPickedOrientation = false
                suggestOrientation()
            }
            .onAppear { suggestOrientation() }
            .onChange(of: orientation) { resetOutput() }
            .onChange(of: bgm) { resetOutput() }
            .onChange(of: length) { resetOutput() }
            .onChange(of: labelWhen) { resetOutput() }
            .onChange(of: labelSubject) { resetOutput() }
            .onChange(of: labelDuration) { resetOutput() }
            .onChange(of: labelBreak) { resetOutput() }
            .onChange(of: labelTotal) { resetOutput() }
            .onChange(of: labelOpening) { resetOutput() }
            .onDisappear {
                makeTask?.cancel()
                resetOutput()
            }
        }
        .tint(ReelTheme.accentDeep)
    }

    // MARK: - 作る前

    private var summary: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text(week.headline)
                    .font(ReelTheme.serif(22))
                    .foregroundColor(ReelTheme.ink)
                Spacer()
                Text(L10n.format("%d本 · 合計 %@", weekSessions.count, WeeklyVlogMaker.durationText(totalStudy)))
                    .font(ReelTheme.sans(12))
                    .foregroundColor(ReelTheme.secondary)
            }

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(weekSessions) { session in
                        SessionThumbnail(fileName: session.thumbnailFileName, subject: session.subject)
                            .frame(width: 96, height: 60)
                            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                    }
                }
            }
        }
    }

    private var settings: some View {
        ReelCard {
            VStack(alignment: .leading, spacing: 16) {
                VStack(alignment: .leading, spacing: 8) {
                    Text(L10n.string("向き"))
                        .font(ReelTheme.sans(12))
                        .foregroundColor(ReelTheme.secondary)
                    Picker(L10n.string("向き"), selection: Binding(
                        get: { orientation },
                        set: {
                            userPickedOrientation = true
                            orientation = $0
                        }
                    )) {
                        ForEach(WeeklyVlogOrientation.allCases) { item in
                            Text(item.title).tag(item)
                        }
                    }
                    .pickerStyle(.segmented)
                }

                VStack(alignment: .leading, spacing: 8) {
                    Text(L10n.string("長さ"))
                        .font(ReelTheme.sans(12))
                        .foregroundColor(ReelTheme.secondary)
                    Picker(L10n.string("長さ"), selection: $length) {
                        ForEach(VlogLength.allCases) { item in
                            Text(item.title).tag(item)
                        }
                    }
                    .pickerStyle(.segmented)
                }

                VStack(alignment: .leading, spacing: 8) {
                    Text(L10n.string("動画に出す文字"))
                        .font(ReelTheme.sans(12))
                        .foregroundColor(ReelTheme.secondary)
                    ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        labelChip(L10n.string("オープニング"), isOn: $labelOpening)
                        labelChip(week == .today ? L10n.string("時間帯") : L10n.string("日付"), isOn: $labelWhen)
                        labelChip(L10n.string("教科"), isOn: $labelSubject)
                        labelChip(L10n.string("勉強時間"), isOn: $labelDuration)
                        labelChip(L10n.string("合計"), isOn: $labelTotal)
                        // 休憩が入るのは今日の Vlog だけなので、休憩の記録があるときだけ出す
                        if weekSessions.contains(where: \.isBreak) {
                            labelChip(L10n.string("休憩"), isOn: $labelBreak)
                        }
                    }
                    }
                }

                VStack(alignment: .leading, spacing: 8) {
                    Text(L10n.string("BGM"))
                        .font(ReelTheme.sans(12))
                        .foregroundColor(ReelTheme.secondary)
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 6) {
                            ForEach(BGMTrack.allCases) { track in
                                bgmChip(track)
                            }
                        }
                    }
                }
            }
            .padding(16)
        }
    }

    // 押すたびに出す・出さないが切り替わる
    private func labelChip(_ title: String, isOn: Binding<Bool>) -> some View {
        Button {
            isOn.wrappedValue.toggle()
        } label: {
            HStack(spacing: 4) {
                if isOn.wrappedValue {
                    Image(systemName: "checkmark")
                        .font(.system(size: 10, weight: .bold))
                }
                Text(title)
            }
            .font(ReelTheme.sans(13, weight: .medium))
            .padding(.horizontal, 12)
            .padding(.vertical, 7)
            .foregroundColor(isOn.wrappedValue ? .white : ReelTheme.ink)
            .background(Capsule().fill(isOn.wrappedValue ? ReelTheme.accentDeep : ReelTheme.accentSoft))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isOn.wrappedValue ? .isSelected : [])
    }

    private func bgmChip(_ track: BGMTrack) -> some View {
        let locked = track.isPro && !storeKit.isProUnlocked
        let selected = bgm == track
        return Button {
            if locked {
                showPaywall = true
            } else {
                bgm = track
            }
        } label: {
            HStack(spacing: 4) {
                Text(track.title)
                if locked {
                    Text("PRO")
                        .font(.system(size: 9, weight: .heavy))
                        .opacity(0.7)
                }
            }
            .font(ReelTheme.sans(13, weight: .medium))
            .padding(.horizontal, 12)
            .padding(.vertical, 7)
            .foregroundColor(selected ? .white : ReelTheme.ink)
            .background(Capsule().fill(selected ? ReelTheme.accentDeep : ReelTheme.accentSoft))
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private var makeButton: some View {
        if let progress {
            VStack(spacing: 10) {
                ProgressView(value: progress)
                    .tint(ReelTheme.accentDeep)
                HStack {
                    Text(L10n.string("Vlogを作っています"))
                        .font(ReelTheme.sans(12))
                        .foregroundColor(ReelTheme.secondary)
                    Spacer()
                    Button(L10n.string("キャンセル")) {
                        makeTask?.cancel()
                    }
                    .font(ReelTheme.sans(13))
                }
            }
            .padding(.top, 6)
        } else {
            Button {
                make()
            } label: {
                Text(L10n.string("Vlogを作る"))
                    .font(ReelTheme.sans(16, weight: .semibold))
                    .foregroundColor(.white)
                    .frame(maxWidth: .infinity, minHeight: 52)
                    .background(Capsule().fill(ReelTheme.accentDeep))
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("vlog.make")
            .padding(.top, 6)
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
            Text(L10n.string("録画した動画をアプリ内に残しておくと、ここで1本にまとめられます。"))
                .font(ReelTheme.sans(13))
                .foregroundColor(ReelTheme.secondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 60)
    }

    // MARK: - できたあと

    private func result(url: URL, player: AVPlayer) -> some View {
        VStack(spacing: 14) {
            VideoPlayer(player: player)
                .aspectRatio(orientation == .portrait ? 9 / 16 : 16 / 9, contentMode: .fit)
                .frame(maxHeight: 520)
                .clipShape(RoundedRectangle(cornerRadius: ReelTheme.cornerRadius, style: .continuous))
                .frame(maxWidth: .infinity)
                .onAppear { player.play() }
                .accessibilityIdentifier("vlog.player")

            ShareLink(item: url, message: Text(shareMessage)) {
                Label(L10n.string("共有する"), systemImage: "square.and.arrow.up")
                    .font(ReelTheme.sans(16, weight: .semibold))
                    .foregroundColor(.white)
                    .frame(maxWidth: .infinity, minHeight: 52)
                    .background(Capsule().fill(ReelTheme.accentDeep))
            }
            Toggle(L10n.string("ハッシュタグをつける"), isOn: $addsHashtags)
                .font(ReelTheme.sans(14))
                .foregroundColor(ReelTheme.ink)
                .tint(ReelTheme.accent)

            HStack(spacing: 10) {
                Button {
                    saveToPhotos(url)
                } label: {
                    Label(L10n.string("写真に保存"), systemImage: "photo.on.rectangle")
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .background(Capsule().fill(ReelTheme.accentSoft))
                }
                Button {
                    resetOutput()
                } label: {
                    Label(L10n.string("作り直す"), systemImage: "arrow.counterclockwise")
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .background(Capsule().fill(ReelTheme.accentSoft))
                }
            }
            .font(ReelTheme.sans(14, weight: .medium))
            .foregroundColor(ReelTheme.accentDeep)
            .buttonStyle(.plain)
        }
    }

    // MARK: - 動作

    private func make() {
        let isPro = storeKit.isProUnlocked
        let tier = week.materialTier
        // 今日は元の動画から。それ以外は日ごとの素材から（素材は日の記録が変わったときだけ作り直す）
        let todayClips = tier == nil ? WeeklyVlogMaker.clips(from: sessions, in: week) : []
        if tier == nil && todayClips.isEmpty { return }
        let periodSessions: [StudySession] = {
            guard tier != nil, let interval = week.interval() else { return [] }
            return sessions.filter { interval.contains($0.date) && !$0.isBreak }
        }()
        let sourcesByDay = Dictionary(grouping: periodSessions.compactMap(ReelSource.init(session:))) { ReelMaterialPlan.dayKey($0.date) }
        // 日が少ないうちは元の動画から作るので、元の動画も日ごとに
        let originalsByDay = Dictionary(grouping: periodSessions.compactMap(WeeklyVlogClip.init(session:))) { ReelMaterialPlan.dayKey($0.date) }
        var options = WeeklyVlogOptions(
            orientation: orientation,
            bgm: bgm.isPro && !isPro ? .none : bgm,
            font: OverlayFont.resolved(rawValue: overlayFontRaw, isPro: isPro),
            showsWatermark: RecordingSettings.showsWatermark(isPro: isPro),
            headline: week.openingTitle,
            period: week.period(),
            length: length.seconds,
            caption: labelTotal ? caption : nil,
            showsTimeOfDay: week == .today,
            labels: VlogClipLabels(showsWhen: labelWhen, showsSubject: labelSubject, showsDuration: labelDuration, showsBreak: labelBreak)
        )
        options.showsOpeningText = labelOpening
        options.labelsByMonth = tier == .year
        options.showsDateBadge = tier == .year
        if tier != nil {
            // 合計は、その期間の勉強の記録すべてから（Vlog に入れない日の分も）
            options.totalStudySeconds = periodSessions.reduce(0) { $0 + $1.duration }
            options.monthStudySeconds = Dictionary(grouping: periodSessions) { WeeklyVlogMaker.monthKey($0.date) }
                .mapValues { $0.reduce(0) { $0 + $1.duration } }
        }
        // ユーザーが待っているので、裏で作っている素材づくりより先にする
        ReelMaterialPreparer.cancel()
        let finalOptions = options

        progress = 0
        UIApplication.shared.isIdleTimerDisabled = true
        makeTask = Task.detached(priority: .userInitiated) {
            do {
                var clips = todayClips
                var plan: [Double]?
                // 素材を集める（作ってある日はすぐ。足りない日だけ作る）。進み具合の前半に数える
                let share = tier == nil ? 0.0 : 0.35
                if let tier {
                    let keys = Set(sourcesByDay.keys).union(originalsByDay.keys).sorted()
                    var days: [ReelDay] = []
                    for (index, key) in keys.enumerated() {
                        try Task.checkCancellation()
                        let material = await ReelMaterialStore.shared.material(tier, day: key, sources: sourcesByDay[key] ?? [])
                        let originals = originalsByDay[key] ?? []
                        let materialClips = material.map { WeeklyVlogMaker.clips(from: [$0]) } ?? []
                        let study = max(
                            originals.reduce(0) { $0 + $1.studySeconds },
                            material?.items.reduce(0) { $0 + $1.studySeconds } ?? 0
                        )
                        days.append(ReelDay(
                            day: key,
                            studySeconds: study,
                            materialClips: materialClips,
                            materialFrames: material?.items.reduce(0) { $0 + $1.frames } ?? 0,
                            originalClips: originals
                        ))
                        let value = share * Double(index + 1) / Double(max(keys.count, 1))
                        await MainActor.run { if progress != nil { progress = value } }
                    }
                    // 長さを決めて、日数で分ける（おまかせのときは期間ごとの長さ）
                    let policy = ReelLengthPolicy.of(tier)
                    let planned = ReelPlanner.plan(days: days, length: finalOptions.length ?? policy.target, minPerDay: policy.minPerDay)
                    clips = planned.clips
                    plan = planned.seconds
                }
                guard !clips.isEmpty else { throw WeeklyVlogError.noClips }
                let url = try await WeeklyVlogMaker.make(clips: clips, options: finalOptions, plan: plan) { value in
                    Task { @MainActor in
                        if progress != nil { progress = share + (1 - share) * value }
                    }
                }
                await MainActor.run {
                    UIApplication.shared.isIdleTimerDisabled = false
                    progress = nil
                    if Task.isCancelled {
                        try? FileManager.default.removeItem(at: url)
                        return
                    }
                    outputURL = url
                    player = AVPlayer(url: url)
                }
            } catch {
                let cancelled = error is CancellationError
                await MainActor.run {
                    UIApplication.shared.isIdleTimerDisabled = false
                    progress = nil
                    if !cancelled {
                        message = L10n.string("Vlogを作れませんでした。空き容量を確認してください。")
                    }
                }
            }
        }
    }

    // その期間の記録に多い向きを、向きの初期値にする（サムネイルの大きさだけ読むので軽い）
    private func suggestOrientation() {
        guard !userPickedOrientation else { return }
        let names = weekSessions.compactMap(\.thumbnailFileName)
        Task.detached(priority: .userInitiated) {
            let sizes = names.compactMap { MediaStore.imageSize(named: $0) }
            guard !sizes.isEmpty else { return }
            let suggested = WeeklyVlogMaker.majorityOrientation(sizes)
            await MainActor.run {
                if !userPickedOrientation { orientation = suggested }
            }
        }
    }

    private func resetOutput() {
        player?.pause()
        player = nil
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
