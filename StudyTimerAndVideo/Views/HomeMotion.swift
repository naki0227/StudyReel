import SwiftUI

// 3.1：ホームの動き。撮影ボタンからカメラが開くところと、保存した記録がホームの並びに入るところ

// 押すと少し沈むボタン
struct PressScaleStyle: ButtonStyle {
    var scale: CGFloat = 0.92

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? scale : 1)
            .animation(.spring(duration: 0.25, bounce: 0.3), value: configuration.isPressed)
    }
}

// 保存したばかりの記録と、今日どこまで進んだか
struct SessionArrival: Equatable {
    let sessionID: UUID
    let image: UIImage
    // 今日のこれまでの記録（秒、古い順）と、いま保存した分。今日の記録でなければ current は 0
    var earlier: [Int] = []
    var current = 0
    // 1日の目標（秒）。決めていなければ 0
    var goal = 0
    // 達成したときに回す、今日の写真
    var pictures: [UIImage] = []
    var isFlying = false

    var before: Int { earlier.reduce(0, +) }
    var total: Int { before + current }
    // この1本で目標に届いた
    var reachesGoal: Bool { goal > 0 && before < goal && total >= goal }

    var message: String? {
        guard goal > 0, current > 0 else { return nil }
        if reachesGoal { return L10n.string("今日の目標達成") }
        // 1分に満たない残りも「1分」と出す
        let left = (goal - total + 59) / 60 * 60
        return left > 0 ? L10n.format("目標まであと%@", WeeklyVlogMaker.durationText(left)) : nil
    }
}

// フィルムの輪。1本がその長さのフィルムになってつながり、1周で今日の目標
struct FilmRing: View, Animatable {
    let earlier: [Double]
    let current: Double
    // いま保存した分がどこまで伸びたか（0〜1）
    var grow: Double
    // 達成してつなぎ目が細くなり、全体が濃い色になる（0〜1）
    var closed: Double
    // 輪の幅に対するフィルムの太さ
    var thickness: CGFloat = 0.075

    var animatableData: AnimatablePair<Double, Double> {
        get { AnimatablePair(grow, closed) }
        set {
            grow = newValue.first
            closed = newValue.second
        }
    }

    var body: some View {
        Canvas { context, size in
            let width = size.width * thickness
            let radius = (size.width - width) / 2
            let center = CGPoint(x: size.width / 2, y: size.height / 2)
            func arc(_ from: Double, _ to: Double) -> Path {
                Path { $0.addArc(center: center, radius: radius, startAngle: .degrees(from * 360 - 90), endAngle: .degrees(to * 360 - 90), clockwise: false) }
            }
            let style = StrokeStyle(lineWidth: width)
            context.stroke(arc(0, 1), with: .color(ReelTheme.accentSoft), style: style)

            // 達成しても、つなぎ目は細く残す（全部つながると、回っているのが見えない）
            let gap = 0.0045 * (1 - 0.4 * closed)
            var start = 0.0
            for (index, share) in (earlier + [current]).enumerated() {
                let isCurrent = index == earlier.count
                let end = min(1, start + share * (isCurrent ? grow : 1))
                if end - start > gap {
                    let path = arc(start + gap / 2, end - gap / 2)
                    context.stroke(path, with: .color(isCurrent ? ReelTheme.accentDeep : ReelTheme.accent), style: style)
                    if !isCurrent, closed > 0 {
                        context.stroke(path, with: .color(ReelTheme.accentDeep.opacity(closed)), style: style)
                    }
                }
                start = min(1, start + share)
            }
            // フィルムの穴
            let hole = CGSize(width: width * 0.16, height: width * 0.24)
            for index in 0..<60 {
                for offset in [-0.29, 0.29] {
                    var copy = context
                    copy.translateBy(x: center.x, y: center.y)
                    copy.rotate(by: .degrees((Double(index) + 0.5) * 6))
                    let x = radius + width * offset
                    let rect = CGRect(x: x - hole.width / 2, y: -hole.height / 2, width: hole.width, height: hole.height)
                    copy.fill(Path(roundedRect: rect, cornerRadius: hole.width * 0.35), with: .color(ReelTheme.background))
                }
            }
        }
    }
}

// 保存したあとの1画面。撮った1枚のまわりにフィルムがたまり、そのあとホームの並び（target）へ運ぶ。押すとすぐホームへ
struct ArrivingClip: View {
    let arrival: SessionArrival
    // 並びの中の場所（画面全体の座標）。まだ分からないときは .zero
    let target: CGRect
    let onFinish: () -> Void

    @State private var isGathered = false
    @State private var grow = 0.0
    @State private var closed = 0.0
    @State private var spin = 0.0
    @State private var swell = 1.0
    @State private var seconds: Int
    @State private var showsMessage = false
    @State private var picture: UIImage?
    @State private var reached = false

    init(arrival: SessionArrival, target: CGRect, onFinish: @escaping () -> Void) {
        self.arrival = arrival
        self.target = target
        self.onFinish = onFinish
        _seconds = State(initialValue: arrival.before)
    }

    var body: some View {
        GeometryReader { geometry in
            let origin = geometry.frame(in: .global).origin
            let size = geometry.size
            let ring = min(size.width * 0.66, size.height * 0.34)
            let center = CGPoint(x: size.width / 2, y: size.height * 0.38)
            let circle = CGRect(x: center.x - ring * 0.37, y: center.y - ring * 0.37, width: ring * 0.74, height: ring * 0.74)
            let rect = arrival.isFlying && !target.isEmpty
                ? target.offsetBy(dx: -origin.x, dy: -origin.y)
                : isGathered ? circle : startRect(in: size)
            ZStack {
                ReelTheme.background
                    .opacity(arrival.isFlying ? 0 : 1)

                if arrival.current > 0 {
                    Group {
                        if arrival.goal > 0 {
                            FilmRing(
                                earlier: arrival.earlier.map { Double($0) / Double(arrival.goal) },
                                current: Double(arrival.current) / Double(arrival.goal),
                                grow: grow,
                                closed: closed
                            )
                            .frame(width: ring, height: ring)
                            .rotationEffect(.degrees(spin))
                            .scaleEffect(swell)
                            .position(center)
                        }
                        VStack(spacing: ring * 0.07) {
                            Text(Self.durationText(seconds))
                                .font(ReelTheme.serif(min(64, ring * 0.24)))
                                .foregroundColor(ReelTheme.accentDeep)
                                .contentTransition(.numericText(value: Double(seconds)))
                            if let message = arrival.message {
                                Text(message)
                                    .font(ReelTheme.serif(min(arrival.reachesGoal ? 38 : 30, ring * 0.145), weight: .medium))
                                    .foregroundColor(ReelTheme.ink)
                                    .opacity(showsMessage ? 1 : 0)
                                    .offset(y: showsMessage ? 0 : 12)
                                    .accessibilityIdentifier("reel.message")
                            }
                        }
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                        .frame(width: size.width * 0.9)
                        .position(x: size.width / 2, y: center.y + ring * 0.9)
                    }
                    .opacity(isGathered && !arrival.isFlying ? 1 : 0)
                }

                Image(uiImage: picture ?? arrival.image)
                    .resizable()
                    .scaledToFill()
                    .frame(width: rect.width, height: rect.height)
                    .clipShape(RoundedRectangle(cornerRadius: arrival.isFlying ? 10 : isGathered ? circle.width / 2 : 16, style: .circular))
                    .position(x: rect.midX, y: rect.midY)
                    // 場所が分からないときは、その場で消す
                    .opacity(arrival.isFlying && target.isEmpty ? 0 : 1)
                    .accessibilityHidden(true)
            }
        }
        .ignoresSafeArea()
        .contentShape(Rectangle())
        .onTapGesture { onFinish() }
        .allowsHitTesting(!arrival.isFlying)
        .sensoryFeedback(.success, trigger: reached)
        .task { await play() }
    }

    private func play() async {
        do {
            try await Task.sleep(for: .seconds(0.3))
            guard arrival.current > 0 else {
                onFinish()
                return
            }
            withAnimation(.spring(duration: 0.55, bounce: 0.12)) { isGathered = true }
            try await Task.sleep(for: .seconds(0.55))
            withAnimation(.easeOut(duration: 1)) {
                grow = 1
                seconds = arrival.total
            }
            try await Task.sleep(for: .seconds(0.7))
            if arrival.reachesGoal {
                withAnimation(.easeOut(duration: 0.35)) { closed = 1 }
                withAnimation(.spring(duration: 0.3, bounce: 0.3)) { swell = 1.06 }
                reached = true
                try await Task.sleep(for: .seconds(0.3))
                withAnimation(.spring(duration: 0.4, bounce: 0.3)) { swell = 1 }
                withAnimation(.easeInOut(duration: 1.3)) { spin = 360 }
                withAnimation(.easeOut(duration: 0.4)) { showsMessage = true }
                // 今日撮った映像が、だんだんゆっくり回って、いまの1枚で止まる
                let reel = arrival.pictures.count > 1 ? arrival.pictures + arrival.pictures : []
                for (index, image) in reel.enumerated() {
                    picture = image
                    try await Task.sleep(for: .seconds(0.07 + 0.1 * Double(index) / Double(reel.count)))
                }
                picture = nil
                try await Task.sleep(for: .seconds(1.5))
            } else {
                withAnimation(.easeOut(duration: 0.4)) { showsMessage = true }
                try await Task.sleep(for: .seconds(1.5))
            }
            onFinish()
        } catch {}
    }

    private static func durationText(_ seconds: Int) -> String {
        WeeklyVlogMaker.compactDuration(seconds)
    }

    // 画面の中央に、元の縦横比のまま収める
    private func startRect(in size: CGSize) -> CGRect {
        let image = arrival.image.size
        guard image.width > 0, image.height > 0 else { return .zero }
        let scale = min(size.width * 0.86 / image.width, size.height * 0.5 / image.height)
        let width = image.width * scale
        let height = image.height * scale
        return CGRect(x: (size.width - width) / 2, y: size.height * 0.38 - height / 2, width: width, height: height)
    }
}

// 撮影ボタンの場所から広がる黒い丸。広がりきったところでカメラの画面に替わる
struct ShutterIris: View {
    let center: CGPoint
    let isOpen: Bool

    var body: some View {
        GeometryReader { geometry in
            let origin = geometry.frame(in: .global).origin
            let reach = hypot(geometry.size.width, geometry.size.height) * 2
            Circle()
                .fill(Color.black)
                .frame(width: 48, height: 48)
                .scaleEffect(isOpen ? reach / 48 : 1)
                .opacity(isOpen ? 1 : 0)
                .position(x: center.x - origin.x, y: center.y - origin.y)
        }
        .ignoresSafeArea()
        .allowsHitTesting(isOpen)
        .accessibilityHidden(true)
    }
}
