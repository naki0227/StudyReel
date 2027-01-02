import SwiftUI

// 3.1：サムネイルの絵そのもの。編集の画面と書き出しで同じものを使う
struct ThumbnailCanvas: View {
    let design: ThumbnailDesign
    let background: UIImage?
    let size: CGSize

    var body: some View {
        ZStack(alignment: .topLeading) {
            if let background {
                let rect = design.backgroundRect(image: background.size, canvas: size)
                Image(uiImage: background)
                    .resizable()
                    .interpolation(.high)
                    .frame(width: rect.width, height: rect.height)
                    .offset(x: rect.minX, y: rect.minY)
            } else {
                ReelTheme.accentSoft
            }
            ForEach(design.items) { item in
                ThumbnailItemArt(item: item, canvas: size)
                    .rotationEffect(.degrees(item.angle))
                    .position(x: item.center.x * size.width, y: item.center.y * size.height)
                    .transition(.scale(scale: 1.5).combined(with: .opacity))
            }
        }
        .frame(width: size.width, height: size.height, alignment: .topLeading)
        .clipped()
    }

    // 写真や共有に渡す画像
    @MainActor
    static func render(_ design: ThumbnailDesign, background: UIImage?) -> UIImage? {
        let renderer = ImageRenderer(content: ThumbnailCanvas(design: design, background: background, size: design.shape.pixelSize))
        renderer.scale = 1
        renderer.isOpaque = true
        return renderer.uiImage
    }
}

struct ThumbnailItemArt: View {
    let item: ThumbnailItem
    let canvas: CGSize

    var body: some View {
        let width = item.size * min(canvas.width, canvas.height)
        switch item.content {
        case .text(let text, let color):
            let font = ThumbnailDesign.fontSize(text, size: item.size, canvas: canvas)
            Text(verbatim: text.isEmpty ? " " : text)
                .font(.system(size: font, design: .serif))
                .multilineTextAlignment(.center)
                .foregroundColor(color.color)
                .fixedSize()
                .shadow(color: .black.opacity(color == .white ? 0.4 : 0), radius: font * 0.09)
        case .own(let name):
            if let image = StickerStore.shared.image(name) {
                Image(uiImage: image)
                    .resizable()
                    .interpolation(.high)
                    .scaledToFit()
                    .frame(width: width, height: width)
                    .shadow(color: .black.opacity(0.22), radius: width * 0.02, y: width * 0.012)
            }
        case .record(let sticker):
            RecordStickerArt(sticker: sticker, width: width)
        }
    }
}

extension ThumbnailColor {
    var color: Color {
        switch self {
        case .white: return .white
        case .sky: return ReelTheme.accentDeep
        case .ink: return ReelTheme.ink
        }
    }
}

// 自分の記録のスタンプ。フィルム・録画の表示・日めくり・テープ
struct RecordStickerArt: View {
    let sticker: RecordSticker
    let width: CGFloat

    private var edge: CGFloat { width * 0.03 }

    var body: some View {
        art.shadow(color: .black.opacity(0.22), radius: width * 0.02, y: width * 0.012)
    }

    private func serif(_ size: CGFloat, _ weight: Font.Weight = .regular) -> Font {
        .system(size: width * size, weight: weight, design: .serif)
    }

    @ViewBuilder
    private var art: some View {
        switch sticker {
        case .ring(let sessions):
            let total = Double(max(sessions.reduce(0, +), 1))
            let shares = sessions.map { Double($0) / total }
            ZStack {
                Circle().fill(Color.white)
                FilmRing(earlier: Array(shares.dropLast()), current: shares.last ?? 1, grow: 1, closed: 0, thickness: 0.15)
                    .padding(edge)
                Text(verbatim: ThumbnailFacts.short(Int(total)))
                    .font(serif(0.17))
                    .foregroundColor(ReelTheme.ink)
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                    .frame(width: width * 0.58)
            }
            .frame(width: width, height: width)
        case .clock(let seconds):
            HStack(spacing: width * 0.06) {
                Circle().fill(ReelTheme.accentDeep).frame(width: width * 0.1, height: width * 0.1)
                Text(verbatim: String(format: "%d:%02d:%02d", seconds / 3600, seconds % 3600 / 60, seconds % 60))
                    .font(serif(0.19))
                    .monospacedDigit()
                    .foregroundColor(ReelTheme.ink)
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
            }
            .padding(.horizontal, width * 0.08)
            .frame(width: width, height: width * 0.33)
            .background(Capsule().fill(Color.white))
        case .streak(let days):
            VStack(spacing: 0) {
                holes
                Text(verbatim: "day \(days)")
                    .font(serif(0.25))
                    .foregroundColor(.white)
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                    .frame(maxHeight: .infinity)
                holes
            }
            .padding(.vertical, width * 0.025)
            .frame(width: width - edge * 2, height: width * 0.5)
            .background(ReelTheme.accentDeep)
            .clipShape(RoundedRectangle(cornerRadius: width * 0.03, style: .continuous))
            .padding(edge)
            .background(RoundedRectangle(cornerRadius: width * 0.055, style: .continuous).fill(Color.white))
        case .dDay(let text):
            VStack(spacing: 0) {
                HStack(spacing: width * 0.34) {
                    Circle().fill(Color.white).frame(width: width * 0.07)
                    Circle().fill(Color.white).frame(width: width * 0.07)
                }
                .frame(maxWidth: .infinity)
                .frame(height: width * 0.17)
                .background(ReelTheme.accentDeep)
                Text(verbatim: text)
                    .font(serif(0.3))
                    .foregroundColor(ReelTheme.ink)
                    .lineLimit(1)
                    .minimumScaleFactor(0.4)
                    .padding(.horizontal, width * 0.06)
                    .frame(maxHeight: .infinity)
            }
            .frame(width: width - edge * 2, height: width * 0.7)
            .background(Color.white)
            .clipShape(RoundedRectangle(cornerRadius: width * 0.06, style: .continuous))
            .padding(edge)
            .background(RoundedRectangle(cornerRadius: width * 0.085, style: .continuous).fill(Color.white))
        case .date(let text):
            Text(verbatim: text)
                .font(serif(0.19))
                .foregroundColor(ReelTheme.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.5)
                .padding(.horizontal, width * 0.1)
                .frame(width: width, height: width * 0.3)
                .background(TapeShape().fill(ReelTheme.accentSoft.opacity(0.94)))
        }
    }

    private var holes: some View {
        HStack(spacing: width * 0.045) {
            ForEach(0..<10, id: \.self) { _ in
                RoundedRectangle(cornerRadius: width * 0.008).fill(Color.white).frame(width: width * 0.042, height: width * 0.05)
            }
        }
    }
}

// 手でちぎったテープ。両端がぎざぎざ
private struct TapeShape: Shape {
    func path(in rect: CGRect) -> Path {
        let teeth = 7
        let depth = rect.height * 0.09
        let step = rect.height / CGFloat(teeth)
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
        for index in 0..<teeth {
            path.addLine(to: CGPoint(x: rect.maxX - depth, y: rect.minY + (CGFloat(index) + 0.5) * step))
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY + CGFloat(index + 1) * step))
        }
        path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
        for index in (0..<teeth).reversed() {
            path.addLine(to: CGPoint(x: rect.minX + depth, y: rect.minY + (CGFloat(index) + 0.5) * step))
            path.addLine(to: CGPoint(x: rect.minX, y: rect.minY + CGFloat(index) * step))
        }
        path.closeSubpath()
        return path
    }
}
