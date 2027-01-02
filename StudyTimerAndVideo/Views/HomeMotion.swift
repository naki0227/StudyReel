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

// 保存したばかりの記録
struct SessionArrival: Equatable {
    let sessionID: UUID
    let image: UIImage
    var isFlying = false
}

// 録画の画面を閉じた直後に、撮った1枚を大きく見せてから、ホームの並びの場所（target）まで縮めて運ぶ
struct ArrivingClip: View {
    let arrival: SessionArrival
    // 並びの中の場所（画面全体の座標）。まだ分からないときは .zero
    let target: CGRect

    var body: some View {
        GeometryReader { geometry in
            let origin = geometry.frame(in: .global).origin
            let start = startRect(in: geometry.size)
            let rect = arrival.isFlying && !target.isEmpty ? target.offsetBy(dx: -origin.x, dy: -origin.y) : start
            ZStack {
                ReelTheme.background
                    .opacity(arrival.isFlying ? 0 : 1)
                Image(uiImage: arrival.image)
                    .resizable()
                    .scaledToFill()
                    .frame(width: rect.width, height: rect.height)
                    .clipShape(RoundedRectangle(cornerRadius: arrival.isFlying ? 10 : 16, style: .continuous))
                    .position(x: rect.midX, y: rect.midY)
                    // 場所が分からないときは、その場で消す
                    .opacity(arrival.isFlying && target.isEmpty ? 0 : 1)
            }
        }
        .ignoresSafeArea()
        .allowsHitTesting(!arrival.isFlying)
        .accessibilityHidden(true)
    }

    // 画面の中央に、元の縦横比のまま収める
    private func startRect(in size: CGSize) -> CGRect {
        let image = arrival.image.size
        guard image.width > 0, image.height > 0 else { return .zero }
        let scale = min(size.width * 0.86 / image.width, size.height * 0.6 / image.height)
        let width = image.width * scale
        let height = image.height * scale
        return CGRect(x: (size.width - width) / 2, y: (size.height - height) / 2, width: width, height: height)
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
