import SwiftUI
import SwiftData
import UIKit
import WidgetKit

// MARK: - ホーム（勉強記録のギャラリー）
struct StartView: View {
    @Environment(\.modelContext) private var modelContext
    @EnvironmentObject private var storeKit: StoreKitManager
    @State private var showFirstVideoPaywall = false
    @Query private var goals: [DailyGoal]
    @Query(filter: StudySession.studyOnly, sort: \StudySession.date, order: .reverse) private var sessions: [StudySession]
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var showStatsView = false
    @State private var showGoalSetting = false
    @State private var showCalendar = false
    @State private var showSettings = false
    @State private var showPaywall = false
    @State private var showWeeklyVlog = false
    // 長い目標と過去問
    @State private var showNewGoal = false
    @State private var editingGoal: StudyGoal?
    @State private var sharingGoal: StudyGoal?
    @State private var vlogGoal: StudyGoal?
    @State private var showScoreRecord = false
    @State private var drillScore: ExamDrill.Awaiting?
    @State private var showPapers = false
    @State private var showBuddies = false
    @State private var buddyJoinLink: BuddyJoinLink?
    @State private var showWatch = false
    @State private var watchJoinLink: WatchJoinLink?

    @StateObject var subjectManager = SubjectManager()
    @StateObject var permissionManager = PermissionManager()
    @StateObject private var draftStore = CurrentSessionDraftStore()

    @State private var showPermissionAlert = false
    @State private var showShare = false
    @State private var showMaterials = false
    @State private var showRewardShop = false
    @AppStorage(OnboardingView.storageKey) private var hasSeenOnboarding = false
    @AppStorage(CoachTour.homeKey) private var hasSeenHomeTour = false
    @AppStorage(ThemeColor.storageKey) private var themeRaw = ThemeColor.sky.rawValue
    @State private var showHomeTour = false
    // いま照らしている1つ（ホームに来たときに、使えるようになったものを1つずつ）
    @State private var homeTip: [CoachStep] = []
    @State private var sessionBootstrap: SessionBootstrap?

    // 3.1：撮影ボタンからカメラが開く動きと、保存した記録がホームに入る動き
    @State private var shutterFrame: CGRect = .zero
    @State private var irisOpen = false
    @State private var arrival: SessionArrival?
    @State private var arrivalFrame: CGRect = .zero
    @State private var landedCount = 0

    var today: Date {
        Calendar.current.startOfDay(for: Date())
    }

    var todayGoal: DailyGoal? {
        goals.first { Calendar.current.isDate($0.date, inSameDayAs: today) }
    }

    var todayStudyTime: Int {
        sessions.filter { Calendar.current.isDate($0.date, inSameDayAs: today) }
            .map { $0.duration }
            .reduce(0, +)
    }

    var progress: Double {
        guard let goal = todayGoal, goal.targetDuration > 0 else { return 0 }
        return Double(todayStudyTime) / Double(goal.targetDuration)
    }

    var body: some View {
        // 主役の色をここで決める。ホームとここから開く画面は、この色で描く
        let theme = ThemeColor.apply(rawValue: themeRaw)
        NavigationStack {
            ScrollViewReader { scroll in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    header
                        .padding(.bottom, 14)

                    HomeGoalCard(
                        sessions: sessions,
                        onCreate: { showNewGoal = true },
                        onEdit: { editingGoal = $0 },
                        onRecordScore: { showScoreRecord = true },
                        onPapers: { showPapers = true },
                        onShare: { sharingGoal = $0 },
                        onVlog: { vlogGoal = $0 }
                    )
                    .padding(.top, 6)
                    .padding(.bottom, DemoMode.isActive ? 18 : 10)

                    // クエスト（スクショ用のデモでは出さない）。「やってみる」でその画面を開く
                    if !DemoMode.isActive {
                        HomeQuestCard(onAction: openQuest, onShop: { showRewardShop = true })
                            .padding(.bottom, 10)
                    }

                    // 勉強仲間（スクショ用のデモでは出さない）
                    if !DemoMode.isActive {
                        HomeBuddiesRow { showBuddies = true }
                            .padding(.bottom, 8)
                        // 保護者・塾に共有しているあいだは必ず出す
                        HomeWatchRow { showWatch = true }
                            .padding(.bottom, 8)
                    }

                    todayStrip
                        .coachMark("home.today")
                        .id("home.todayStrip")
                        .padding(.top, 2)
                        .padding(.bottom, 20)

                    if sessions.isEmpty {
                        emptyState
                            .coachMark("home.gallery")
                    } else {
                        ForEach(monthSections) { section in
                            Text(monthTitle(section.month))
                                .font(ReelTheme.sans(13))
                                .foregroundColor(ReelTheme.secondary)
                                .padding(.bottom, 10)
                                .padding(.top, 6)

                            ForEach(Array(section.sessions.enumerated()), id: \.element.id) { index, session in
                                let showsDay = index == 0 || !Calendar.current.isDate(section.sessions[index - 1].date, inSameDayAs: session.date)
                                NavigationLink {
                                    SessionDetailView(session: session, subjectManager: subjectManager)
                                } label: {
                                    galleryRow(session, showsDay: showsDay)
                                }
                                .coachMarkIf(session.id == sessions.first?.id, "home.gallery")
                                .buttonStyle(.plain)
                                .padding(.bottom, 14)
                                .id("session.\(session.id)")
                            }
                        }
                    }
                }
                .padding(.horizontal, 20)
                .padding(.top, 8)
                .frame(maxWidth: 640)
                .frame(maxWidth: .infinity)
            }
            // 色が変わったらホームを描き直す。開いている設定の画面は閉じない
            .id(theme)
            .background(ReelTheme.background.ignoresSafeArea())
            .toolbar(.hidden, for: .navigationBar)
            .safeAreaInset(edge: .bottom, spacing: 0) { bottomBar }
            // スクロールした中身が時計や電池の表示と重ならないようにする
            .safeAreaInset(edge: .top, spacing: 0) {
                Color.clear.frame(height: 0)
                    .frame(maxWidth: .infinity)
                    .background(ReelTheme.background, ignoresSafeAreaEdges: .top)
            }
            // 保存した記録が入る場所を、先に画面の中へ出しておく
            .onChange(of: arrival?.sessionID) { _, id in
                guard let id else { return }
                // いちばん新しい記録なら「今日」の下に入る。日時が前の記録は、入る場所まで送る
                if sessions.first(where: { !$0.isBreak })?.id == id {
                    scroll.scrollTo("home.todayStrip", anchor: .top)
                } else {
                    scroll.scrollTo("session.\(id)", anchor: .center)
                }
            }
            }
            .coachTour(homeTip, isPresented: $showHomeTour) {
                CoachTips.markSeen(homeTip.map(\.id), screen: CoachTips.home)
                if CoachTips.remaining(homeTourSteps, screen: CoachTips.home) == 0 {
                    hasSeenHomeTour = true
                }
            }
            .onAppear {
                startHomeTourIfNeeded()
                openDemoScreenIfNeeded()
            }
            .onChange(of: hasSeenOnboarding) { startHomeTourIfNeeded() }
            .onChange(of: hasSeenHomeTour) { startHomeTourIfNeeded() }
            // 記録が増えるたびに、使えるようになったものを1つ教える
            .onChange(of: sessions.count) { startHomeTourIfNeeded() }
            // 録画の設定そのものを渡して開く。設定が届く前に空の画面が出て真っ暗になるのを防ぐ
            .fullScreenCover(item: $sessionBootstrap) { bootstrap in
                ContentView(
                    subjectManager: subjectManager,
                    totalSeconds: bootstrap.totalSeconds,
                    onFinish: { saved in
                        closeRecorder(saved: saved)
                        // 本番の時間で解いた回は、ホームに戻ったら点数の記録を開く
                        if let awaiting = ExamDrill.consumeAwaiting() {
                            afterArrival { drillScore = awaiting }
                            return
                        }
                        // 記録を保存してホームに戻った、いちばん気分のよいところでレビューを頼む（保存せずに閉じたときは頼まない）
                        // 初めてタイムラプスを保存したときだけは、レビューの代わりに Pro を1回見せる
                        if let latest = sessions.first, let saved = latest.recordedAt, Date().timeIntervalSince(saved) < 10 * 60 {
                            let videoCount = sessions.filter { $0.videoFileName != nil }.count
                            if latest.videoFileName != nil, FirstVideoOffer.shouldShow(videoSessionCount: videoCount, isPro: storeKit.isProUnlocked) {
                                FirstVideoOffer.markShown()
                                afterArrival { showFirstVideoPaywall = true }
                            } else {
                                let hasVideo = latest.videoFileName != nil
                                let seconds = latest.duration
                                afterArrival {
                                    ReviewRequest.askIfDeserved(sessionCount: sessions.count, latestHasVideo: hasVideo, latestSeconds: seconds)
                                }
                            }
                        }
                    },
                    mode: bootstrap.mode,
                    bootstrap: bootstrap
                )
            }
            .sheet(isPresented: $showStatsView) {
                StudyStatsView(subjectManager: subjectManager)
            }
            .sheet(isPresented: $showWeeklyVlog) {
                WeeklyVlogView()
                    .onAppear { QuestBook.mark(.weeklyVlog) }
            }
            .sheet(isPresented: $showRewardShop) {
                RewardShopView()
            }
            .sheet(isPresented: $showMaterials) {
                MaterialsView()
            }
            .sheet(isPresented: $showShare) {
                StudyShareView()
                    .onAppear { QuestBook.mark(.share) }
            }
            .sheet(isPresented: $showGoalSetting) {
                GoalSettingView()
            }
            .sheet(isPresented: $showNewGoal) {
                // 作ったらすぐ宣言カードを開く
                GoalEditView(goal: nil) { created in
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { sharingGoal = created }
                }
            }
            .sheet(item: $editingGoal) { goal in
                GoalEditView(goal: goal)
            }
            .sheet(item: $sharingGoal) { goal in
                GoalShareView(goal: goal, initialKind: goal.isAchieved ? .achieved : (goal.dayNumber() <= 1 ? .declaration : ((0...14).contains(goal.daysLeft()) ? .eve : .progress)))
            }
            .sheet(item: $vlogGoal) { goal in
                WeeklyVlogView(goal: goal)
            }
            .sheet(isPresented: $showScoreRecord) {
                ScoreRecordSheet(result: nil, paperName: nil)
            }
            .sheet(item: $drillScore) { awaiting in
                ScoreRecordSheet(result: nil, paperName: awaiting.paperName, initialSeconds: awaiting.seconds, initialMaxScore: awaiting.maxScore)
            }
            .sheet(isPresented: $showPapers) {
                PastPapersView()
            }
            .sheet(isPresented: $showBuddies, onDismiss: { buddyJoinLink = nil }) {
                BuddiesView(joinLink: buddyJoinLink)
            }
            .sheet(isPresented: $showWatch, onDismiss: { watchJoinLink = nil }) {
                WatchView(joinLink: watchJoinLink)
            }
            // 記録が増えたり消えたりしたら、勉強仲間に見せる今日・今週の合計を更新する
            .onChange(of: sessions.count) {
                BuddyCloud.shared.updateTotals(sessions)
                updateTodayWidget()
                // 3.0：記録が増えたら、過去の日の Reel の素材を空いているときに作っておく
                ReelMaterialPreparer.prepare(sessions: sessions)
            }
            .onChange(of: todayGoal?.targetDuration) { updateTodayWidget() }
            .onChange(of: storeKit.isProUnlocked) { updateTodayWidget() }
            .task {
                BuddyCloud.shared.updateTotals(sessions)
                updateTodayWidget()
                // 3.0：過去の日の Reel の素材を、空いているときに前もって作っておく（今年の分はさかのぼって）
                ReelMaterialPreparer.prepare(sessions: sessions)
                // 保護者・塾に共有中の表示と、見守っている人の様子
                await WatchCloud.shared.refresh()
                // 週の最後の日の夜の「今週の勉強」を、いまの記録で予約し直す
                await StudyNotificationManager.shared.scheduleWeeklySummary(with: sessions, isPro: storeKit.isProUnlocked)
            }
            .sheet(isPresented: $showCalendar) {
                CalendarView(subjectManager: subjectManager)
            }
            .sheet(isPresented: $showSettings) {
                SettingsView(subjectManager: subjectManager)
            }
            .sheet(isPresented: $showFirstVideoPaywall) {
                PaywallView(lead: L10n.string("1本目のタイムラプス、おつかれさまでした。Pro なら、ロゴなしの動画や全部録画、教科ごとの先週比も使えます。"))
            }
            .sheet(isPresented: $showPaywall) {
                PaywallView()
            }
            .alert(isPresented: $showPermissionAlert) {
                Alert(
                    title: Text(L10n.string("権限が必要です")),
                    message: Text(L10n.string("カメラと写真へのアクセスを許可してください。")),
                    primaryButton: .default(Text(L10n.string("設定を開く")), action: {
                        permissionManager.openSettings()
                    }),
                    secondaryButton: .cancel()
                )
            }
            .onAppear {
                permissionManager.checkPermissions()
                consumePendingSessionDraftIfNeeded()
            }
            .onReceive(NotificationCenter.default.publisher(for: UIApplication.didBecomeActiveNotification)) { _ in
                permissionManager.checkPermissions()
                consumePendingSessionDraftIfNeeded()
            }
            .onOpenURL { url in
                handleIncomingURL(url)
            }
            // 前回の勉強中にアプリが終了していたら、そこまでの記録を保存できるようにする
            .sessionRecoveryPrompt(subjectManager: subjectManager, isEnabled: hasSeenOnboarding)
        }
        .overlay {
            ShutterIris(center: CGPoint(x: shutterFrame.midX, y: shutterFrame.midY), isOpen: irisOpen)
        }
        .overlay {
            if let arrival {
                ArrivingClip(arrival: arrival, target: arrivalFrame) { landArrival() }
            }
        }
        .sensoryFeedback(.success, trigger: landedCount)
    }

    // MARK: - Subviews

    private var header: some View {
        HStack(alignment: .center, spacing: 16) {
            Text("StudyReel")
                .font(ReelTheme.serif(30))
                .foregroundColor(ReelTheme.ink)

            Spacer()

            HStack(spacing: 6) {
                headerIcon("calendar", label: L10n.string("カレンダー")) { showCalendar = true }
                headerIcon("gearshape", label: L10n.string("設定・情報")) { showSettings = true }
            }
            .padding(.trailing, -10)
        }
    }

    // 3.1：片手で届く下に、よく使う3つ。撮影ボタンは前回の時間と教材でカメラを開く
    private var bottomBar: some View {
        HStack(alignment: .center) {
            barItem("chart.bar", title: L10n.string("統計"), label: L10n.string("統計")) { showStatsView = true }
                .coachMark("home.tools")
            Spacer()
            Button(action: beginSession) {
                ZStack {
                    Circle()
                        .stroke(ReelTheme.accent, lineWidth: 3)
                        .frame(width: 60, height: 60)
                    Circle()
                        .fill(ReelTheme.accentDeep)
                        .frame(width: 48, height: 48)
                    Image(systemName: "video.fill")
                        .font(.system(size: 17))
                        .foregroundColor(.white)
                }
                .contentShape(Circle())
            }
            .buttonStyle(PressScaleStyle())
            .accessibilityLabel(L10n.string("新しい記録"))
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { shutterFrame = $0 }
            .coachMark("home.new")
            Spacer()
            barItem("film.stack", title: "Vlog", label: L10n.string("1週間のVlog")) { showWeeklyVlog = true }
        }
        .padding(.horizontal, 28)
        .padding(.top, 8)
        .padding(.bottom, 4)
        .frame(maxWidth: 640)
        .frame(maxWidth: .infinity)
        .background(ReelTheme.card.ignoresSafeArea(edges: .bottom))
        .overlay(alignment: .top) {
            Rectangle().fill(ReelTheme.line).frame(height: 0.5)
        }
    }

    private func barItem(_ icon: String, title: String, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 4) {
                Image(systemName: icon)
                    .font(.system(size: 20, weight: .light))
                    .foregroundColor(ReelTheme.accentDeep)
                    .frame(height: 24)
                Text(title)
                    .font(ReelTheme.sans(11))
                    .foregroundColor(ReelTheme.ink)
            }
            .frame(width: 76, height: 52)
            .contentShape(Rectangle())
        }
        .buttonStyle(PressScaleStyle())
        .accessibilityLabel(label)
        .accessibilityIdentifier(icon)
    }

    // 録画の画面を閉じる。動画を保存したときは、撮った1枚をホームの並びまで運ぶ
    private func closeRecorder(saved: StudySession?) {
        guard !reduceMotion, let saved, !saved.isBreak, let image = MediaStore.thumbnail(named: saved.thumbnailFileName) else {
            sessionBootstrap = nil
            return
        }
        arrivalFrame = .zero
        var arrival = SessionArrival(sessionID: saved.id, image: image)
        if Calendar.current.isDateInToday(saved.date) {
            // 教科の切り替えや休憩で区切った回は、いっしょに保存した分をまとめて1本として数える
            let today = sessions.filter { $0.id != saved.id && !$0.isBreak && Calendar.current.isDateInToday($0.date) }
            let together = today.filter { session in
                guard let recorded = session.recordedAt, let savedAt = saved.recordedAt else { return false }
                return abs(recorded.timeIntervalSince(savedAt)) < 2
            }
            let earlier = today
                .filter { session in !together.contains { $0.id == session.id } }
                .sorted { $0.date < $1.date }
            arrival.earlier = earlier.map(\.duration)
            arrival.current = together.reduce(saved.duration) { $0 + $1.duration }
            arrival.goal = todayGoal?.targetDuration ?? 0
            if arrival.reachesGoal {
                arrival.pictures = earlier.suffix(5).compactMap { MediaStore.thumbnail(named: $0.thumbnailFileName) } + [image]
            }
        }
        self.arrival = arrival
        withoutAnimation { sessionBootstrap = nil }
    }

    // ゲージを見せ終わったら（押して飛ばしたときも）、撮った1枚をホームの並びへ
    private func landArrival() {
        guard let current = arrival, !current.isFlying else { return }
        withAnimation(.spring(duration: 0.6, bounce: 0.15)) { arrival?.isFlying = true }
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(0.6))
            arrival = nil
            landedCount += 1
        }
    }

    // 保存したあとの動きが終わってから
    private func afterArrival(_ action: @escaping @MainActor () -> Void) {
        Task { @MainActor in
            repeat { try? await Task.sleep(for: .seconds(0.8)) } while arrival != nil
            action()
        }
    }

    private func withoutAnimation(_ body: () -> Void) {
        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction, body)
    }

    // 今日の目標まであとどれだけか
    private var todayRemainingText: String {
        guard let goal = todayGoal, goal.targetDuration > 0 else { return L10n.string("目標を決める") }
        let left = goal.targetDuration - todayStudyTime
        return left > 0 ? L10n.format("あと %@", compactDuration(left)) : L10n.string("今日の分は達成")
    }

    private func headerIcon(_ name: String, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: name)
                .font(.system(size: 17, weight: .light))
                .foregroundColor(ReelTheme.secondary)
                .frame(width: 40, height: 44)
                .contentShape(Rectangle())
        }
        .accessibilityLabel(label)
    }

    // スクショ用のデモ表示で、指定された画面をすぐ開く
    private func openDemoScreenIfNeeded() {
        guard let screen = DemoMode.screen else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
            switch screen {
            case "share": showShare = true
            case "materials": showMaterials = true
            case "papers": showPapers = true
            case "goalShare": sharingGoal = try? modelContext.fetch(FetchDescriptor<StudyGoal>()).first
            case "buddies":
                BuddyCloud.shared.loadDemo()
                showBuddies = true
            default: break
            }
        }
    }

    // 今日の勉強時間と目標。タップで目標を設定する
    private var todayStrip: some View {
        Button {
            showGoalSetting = true
        } label: {
            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .firstTextBaseline) {
                    Image(systemName: "clock")
                        .font(.system(size: 13, weight: .light))
                        .foregroundColor(ReelTheme.accentDeep)
                    Text(L10n.string("今日"))
                        .font(ReelTheme.sans(12))
                        .foregroundColor(ReelTheme.secondary)
                    Text(compactDuration(todayStudyTime))
                        .font(ReelTheme.serif(24))
                        .foregroundColor(ReelTheme.accentDeep)
                        .contentTransition(.numericText(value: Double(todayStudyTime)))
                    Spacer()
                    Text(todayRemainingText)
                        .font(ReelTheme.sans(12))
                        .foregroundColor(ReelTheme.secondary)
                }
                GeometryReader { geometry in
                    ZStack(alignment: .leading) {
                        Capsule().fill(ReelTheme.accentSoft)
                        Capsule().fill(ReelTheme.accent)
                            .frame(width: geometry.size.width * min(progress, 1))
                    }
                }
                .frame(height: 10)
                // しばらく休んでいた人を責めずに迎える（戻ったことに意味がある。docs/research/science.md）
                if todayStudyTime == 0, StudyStreak.daysAway(days: Set(sessions.map { Calendar.current.startOfDay(for: $0.date) })) != nil {
                    Text(L10n.string("おかえりなさい。今日の1回から、また始めましょう"))
                        .font(ReelTheme.sans(12))
                        .foregroundColor(ReelTheme.accentDeep)
                }
            }
        }
        .buttonStyle(.plain)
    }

    // MARK: - 初回の案内

    // 記録がいくつたまったら教えるか。最初は「始め方」だけ
    private var homeTourSteps: [CoachStep] {
        let count = sessions.count
        var steps = [
            CoachStep(id: "home.new", title: L10n.string("ここから記録を始めます"), message: L10n.string("押すとカメラが開きます。時間と教材は、撮影の画面で変えられます。"))
        ]
        if count >= 1 {
            steps.append(CoachStep(id: "home.gallery", title: L10n.string("撮った記録が並びます"), message: L10n.string("タップすると動画を見返したり、メモを書き足したりできます。")))
            steps.append(CoachStep(id: "home.today", title: L10n.string("今日の勉強時間"), message: L10n.string("タップすると、1日の目標を決められます。")))
        }
        if count >= 3 {
            steps.append(CoachStep(id: "home.tools", title: L10n.string("Vlog・統計・カレンダー・設定"), message: L10n.string("下の左が統計（教材・共有も）、右がVlog作りです。カレンダーと設定は右上にあります。")))
        }
        return steps
    }

    // ウィジェット「今日の目標まであと◯分」に今日の数字を渡す
    private func updateTodayWidget() {
        TodayWidgetData.update(todaySeconds: todayStudyTime, goalSeconds: todayGoal?.targetDuration, isPro: storeKit.isProUnlocked)
        // ウィジェット「試験まであと◯日」に、いまの目標を渡す
        let descriptor = FetchDescriptor<StudyGoal>(predicate: #Predicate { $0.archivedAt == nil }, sortBy: [SortDescriptor(\.createdAt, order: .reverse)])
        let goal = (try? modelContext.fetch(descriptor))?.first
        ExamCountdownData.update(title: goal?.isAchieved == true ? nil : goal?.title, deadline: goal?.isAchieved == true ? nil : goal?.deadline)
    }

    private func openQuest(_ action: QuestAction) {
        switch action {
        case .settings: showSettings = true
        case .dailyGoal: showGoalSetting = true
        case .materials: showMaterials = true
        case .newSession: beginSession()
        case .share: showShare = true
        case .weeklyVlog: showWeeklyVlog = true
        case .buddies: showBuddies = true
        }
    }

    private func startHomeTourIfNeeded() {
        guard hasSeenOnboarding, !hasSeenHomeTour, !showHomeTour, SessionRecovery.pendingSession == nil else { return }
        // 初回の案内やスプラッシュ、Pro の案内やレビューのお願いが消えてから出す
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.4) {
            guard !hasSeenHomeTour, !showHomeTour, sessionBootstrap == nil, !showFirstVideoPaywall,
                  let step = CoachTips.next(homeTourSteps, screen: CoachTips.home) else { return }
            homeTip = [step]
            withAnimation(.easeOut(duration: 0.3)) {
                showHomeTour = true
            }
        }
    }

    private func galleryRow(_ session: StudySession, showsDay: Bool) -> some View {
        HStack(alignment: .top, spacing: 14) {
            VStack(alignment: .leading, spacing: 2) {
                if showsDay {
                    Text(dayNumber(session.date))
                        .font(ReelTheme.serif(20))
                        .foregroundColor(ReelTheme.ink)
                    Text(weekday(session.date))
                        .font(ReelTheme.sans(11))
                        .foregroundColor(ReelTheme.secondary)
                }
            }
            .frame(width: 34, alignment: .leading)
            .padding(.top, 4)

            ZStack(alignment: .bottomTrailing) {
                SessionThumbnail(fileName: session.thumbnailFileName, subject: session.subject)
                    .aspectRatio(16 / 10, contentMode: .fit)

                Text(compactDuration(session.duration))
                    .font(ReelTheme.sans(12, weight: .medium))
                    .foregroundColor(.white)
                    .shadow(color: .black.opacity(0.35), radius: 4)
                    .padding(8)
            }
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            .opacity(arrival?.sessionID == session.id ? 0 : 1)
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { frame in
                if arrival?.sessionID == session.id { arrivalFrame = frame }
            }

            Menu {
                Button(role: .destructive) {
                    deleteSession(session)
                } label: {
                    Label(L10n.string("削除"), systemImage: "trash")
                }
            } label: {
                Image(systemName: "ellipsis")
                    .font(.system(size: 14))
                    .foregroundColor(ReelTheme.secondary)
                    .frame(width: 24, height: 24)
            }
        }
    }

    private var emptyState: some View {
        VStack(spacing: 16) {
            Text(L10n.string("勉強した時間が、ひとつのVlogになる。"))
                .font(ReelTheme.serif(17))
                .foregroundColor(ReelTheme.ink)
                .multilineTextAlignment(.center)
            Button {
                beginSession()
            } label: {
                Text(L10n.string("はじめての記録をつける"))
                    .font(ReelTheme.sans(14, weight: .medium))
                    .foregroundColor(.white)
                    .padding(.horizontal, 22)
                    .padding(.vertical, 12)
                    .background(Capsule().fill(ReelTheme.accentDeep))
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 60)
    }

    // MARK: - Helpers

    private struct MonthSection: Identifiable {
        let month: Date
        let sessions: [StudySession]
        var id: Date { month }
    }

    private var monthSections: [MonthSection] {
        let calendar = Calendar.current
        let grouped = Dictionary(grouping: sessions) { calendar.dateInterval(of: .month, for: $0.date)?.start ?? $0.date }
        return grouped.keys.sorted(by: >).map { month in
            MonthSection(month: month, sessions: (grouped[month] ?? []).sorted { $0.date > $1.date })
        }
    }

    private func monthTitle(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy.MM"
        return formatter.string(from: date)
    }

    private func dayNumber(_ date: Date) -> String {
        String(format: "%02d", Calendar.current.component(.day, from: date))
    }

    private func weekday(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "EEE"
        return formatter.string(from: date)
    }

    private func compactDuration(_ seconds: Int) -> String {
        let h = seconds / 3600
        let m = (seconds % 3600) / 60
        return h > 0 ? "\(h)h \(String(format: "%02d", m))m" : "\(m)m"
    }

    private func deleteSession(_ session: StudySession) {
        let sessionID = session.id
        let sessionDate = session.date
        // 3.0：Reel の素材からも消す（顔が映っているかもしれない映像を残さない）
        Task { await ReelMaterialStore.shared.forget(sessionID: sessionID, date: sessionDate) }
        MediaStore.delete(session.thumbnailFileName, session.videoFileName)
        modelContext.delete(session)
    }

    // 撮影の許可を確認してから録画画面を開く
    private func beginSession() {
        // 紹介動画用のデモ表示ではカメラを使わないので、許可を求めずに始める
        if DemoMode.isActive {
            startSession(recordTimelapse: true)
            return
        }
        Task {
            if permissionManager.hasRequiredPermissions {
                startSession(recordTimelapse: true)
                return
            }

            await permissionManager.requestRequiredPermissionsIfNeeded()

            if permissionManager.hasRequiredPermissions {
                startSession(recordTimelapse: true)
            } else if permissionManager.needsSettingsRedirect {
                showPermissionAlert = true
            } else {
                startSession(recordTimelapse: false)
            }
        }
    }

    private func startSession(recordTimelapse: Bool) {
        // 二度押しで2回開かない
        guard sessionBootstrap == nil, !irisOpen else { return }
        let bootstrap = SessionBootstrap(
            totalSeconds: SessionSetup.seconds,
            mode: SessionSetup.mode,
            startedAt: nil,
            autoStart: false,
            initialRecordingEnabled: recordTimelapse,
            source: .app,
            materialID: MaterialSelection.lastID
        )
        guard !reduceMotion else {
            sessionBootstrap = bootstrap
            return
        }
        withAnimation(.easeIn(duration: 0.3)) { irisOpen = true }
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(0.3))
            withoutAnimation { sessionBootstrap = bootstrap }
            try? await Task.sleep(for: .seconds(0.4))
            withoutAnimation { irisOpen = false }
        }
    }

    private func consumePendingSessionDraftIfNeeded() {
        guard sessionBootstrap == nil, let draft = draftStore.consumePendingDraft() else { return }

        let canRecordTimelapse = permissionManager.cameraPermissionGranted && permissionManager.photoLibraryPermissionGranted
        sessionBootstrap = SessionBootstrap(
            totalSeconds: draft.plannedDurationSeconds,
            mode: draft.resolvedMode,
            startedAt: draft.startedAt,
            autoStart: true,
            initialRecordingEnabled: draft.shouldRecordTimelapse && canRecordTimelapse,
            source: draft.source
        )
    }

    private func handleIncomingURL(_ url: URL) {
        guard url.scheme == "studyreel" else { return }

        if url.host == "start" {
            consumePendingSessionDraftIfNeeded()
            if sessionBootstrap != nil { return }

            let components = URLComponents(url: url, resolvingAgainstBaseURL: false)
            let modeValue = components?.queryItems?.first(where: { $0.name == "mode" })?.value ?? "timer"
            let minutesValue = Int(components?.queryItems?.first(where: { $0.name == "minutes" })?.value ?? "")
            let shouldRecord = (components?.queryItems?.first(where: { $0.name == "record" })?.value ?? "1") != "0"

            let mode: Mode = modeValue == "stopwatch" ? .stopwatch : .timer
            let totalSeconds = max(0, (minutesValue ?? 25) * 60)
            syncWidgetTimerState(mode: mode, totalSeconds: totalSeconds)

            sessionBootstrap = SessionBootstrap(
                totalSeconds: mode == .timer ? totalSeconds : 0,
                mode: mode,
                startedAt: Date(),
                autoStart: true,
                initialRecordingEnabled: shouldRecord,
                source: .widget
            )
        } else if url.host == "paywall" {
            showPaywall = true
        } else if url.host == "buddies", let link = BuddyJoinLink(url: url) {
            buddyJoinLink = link
            showBuddies = true
        } else if url.host == "watch", let link = WatchJoinLink(url: url) {
            watchJoinLink = link
            showWatch = true
        }
    }

    private func syncWidgetTimerState(mode: Mode, totalSeconds: Int) {
        let userDefaults = UserDefaults(suiteName: CurrentSessionDraftStore.appGroupKey) ?? .standard
        if mode == .timer, totalSeconds > 0 {
            let endDate = Date().addingTimeInterval(TimeInterval(totalSeconds))
            userDefaults.set(endDate.timeIntervalSince1970, forKey: "pomodoro_timer_end_timestamp")
        } else {
            userDefaults.removeObject(forKey: "pomodoro_timer_end_timestamp")
        }
        WidgetCenter.shared.reloadAllTimelines()
    }
}
