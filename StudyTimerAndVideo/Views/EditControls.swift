import SwiftUI

// 3.1：タイムラプスの確認画面と Vlog の画面で使う、編集の部品

// 道具のボタン（絵と名前）。選んでいるものをもう一度押すと閉じる
struct EditToolButton: View {
    let icon: String
    let title: String
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 5) {
                Image(systemName: icon)
                    .font(.system(size: 20, weight: isSelected ? .regular : .light))
                    .frame(height: 24)
                Text(title)
                    .font(ReelTheme.sans(12, weight: .medium))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            .foregroundColor(isSelected ? ReelTheme.accentDeep : ReelTheme.ink)
            .frame(maxWidth: .infinity, minHeight: 54)
            .background(
                RoundedRectangle(cornerRadius: ReelTheme.cornerRadius, style: .continuous)
                    .fill(isSelected ? ReelTheme.accentSoft : Color.clear)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(PressScaleStyle(scale: 0.95))
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

// 選ぶボタン（曲・長さ・向き・出す文字）
struct EditChip: View {
    let title: String
    var icon: String?
    let isSelected: Bool
    var isLocked = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                if let icon {
                    Image(systemName: icon).font(.system(size: 13))
                }
                Text(title)
                if isLocked {
                    Text("PRO").font(ReelTheme.sans(10, weight: .bold)).opacity(0.7)
                }
            }
            .font(ReelTheme.sans(15, weight: .medium))
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .padding(.horizontal, 12)
            .frame(height: 40)
            .foregroundColor(isSelected ? .white : ReelTheme.ink)
            .background(Capsule().fill(isSelected ? ReelTheme.accentDeep : ReelTheme.accentSoft))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

extension EnvironmentValues {
    // 横向きの画面では、選ぶものを横に流さず、折り返して全部見せる
    @Entry var wrapsEditChoices = false
}

// 横に並べて、はみ出したら流せる
struct EditChipRow<Content: View>: View {
    @Environment(\.wrapsEditChoices) private var wraps
    var minimumWidth: CGFloat = 130
    @ViewBuilder let content: Content

    var body: some View {
        if wraps {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: minimumWidth), spacing: 8, alignment: .leading)], alignment: .leading, spacing: 8) { content }
        } else {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) { content }
            }
        }
    }
}

// 丸い絵だけのボタン
struct EditIconButton: View {
    let icon: String
    let label: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 17))
                .foregroundColor(ReelTheme.ink)
                .frame(width: 42, height: 42)
                .background(Circle().fill(ReelTheme.accentSoft))
        }
        .buttonStyle(PressScaleStyle())
        .accessibilityLabel(label)
    }
}

// MARK: - 1本の帯

// 再生位置・使う範囲・分けた部分を、1本のコマの帯にまとめて見せる。
// 端のつまみを引くと範囲が縮み、ほかのところを触ると再生位置が動く
struct EditStrip: View {
    enum Mark { case none, mosaic, speed }

    let cuts: EditPieces
    let current: Double
    let frames: [UIImage]
    let mark: Mark
    let onScrub: (Double) -> Void
    let onTrim: (ClosedRange<Double>, _ isFirst: Bool) -> Void

    private enum Drag { case scrub, start, end }
    @State private var drag: Drag?

    private let handleWidth: CGFloat = 18
    private let overhang: CGFloat = 6
    private let minimumTrim = 1.0

    var body: some View {
        GeometryReader { geometry in
            let inner = max(geometry.size.width - handleWidth * 2, 1)
            let height = geometry.size.height - overhang * 2
            let total = max(cuts.duration, 0.1)
            let x = { (seconds: Double) in handleWidth + CGFloat(min(max(seconds / total, 0), 1)) * inner }
            let startX = x(cuts.trim.lowerBound), endX = x(cuts.trim.upperBound)

            ZStack(alignment: .topLeading) {
                filmstrip(height: height)
                    .frame(width: inner, height: height)
                    .offset(x: handleWidth)

                ForEach(Array(cuts.items.enumerated()), id: \.offset) { index, piece in
                    let left = x(piece.range.lowerBound), width = max(x(piece.range.upperBound) - left, 1)
                    pieceMark(piece, width: width, height: height, isCurrent: cuts.items.count > 1 && index == cuts.index(at: current))
                        .frame(width: width, height: height)
                        .offset(x: left)
                }

                // 分けたところは、すき間に見せる
                ForEach(Array(cuts.items.dropFirst().enumerated()), id: \.offset) { _, piece in
                    Rectangle()
                        .fill(ReelTheme.background)
                        .frame(width: 4, height: height)
                        .offset(x: x(piece.range.lowerBound) - 2)
                }

                // 使わない両端
                Rectangle().fill(ReelTheme.background.opacity(0.82))
                    .frame(width: max(startX - handleWidth, 0), height: height)
                    .offset(x: handleWidth)
                Rectangle().fill(ReelTheme.background.opacity(0.82))
                    .frame(width: max(handleWidth + inner - endX, 0), height: height)
                    .offset(x: endX)

                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .strokeBorder(ReelTheme.accentDeep, lineWidth: 3)
                    .frame(width: endX - startX + handleWidth * 2, height: height)
                    .offset(x: startX - handleWidth)
                handle("chevron.compact.left", isLeading: true, height: height).offset(x: startX - handleWidth)
                handle("chevron.compact.right", isLeading: false, height: height).offset(x: endX)

                // 再生位置
                Capsule()
                    .fill(Color.white)
                    .frame(width: 5, height: height + overhang * 2)
                    .shadow(color: .black.opacity(0.45), radius: 2)
                    .offset(x: x(current) - 2.5, y: -overhang)
            }
            .offset(y: overhang)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { value in
                        let isFirst = drag == nil
                        let kind = drag ?? Self.kind(at: value.startLocation.x, startX: startX, endX: endX, handleWidth: handleWidth)
                        drag = kind
                        let seconds = { (offset: CGFloat) in
                            min(max(Double((value.location.x - handleWidth + offset) / inner) * total, 0), total)
                        }
                        switch kind {
                        case .scrub:
                            onScrub(min(max(seconds(0), cuts.trim.lowerBound), cuts.trim.upperBound))
                        case .start:
                            let end = cuts.trim.upperBound
                            onTrim(min(seconds(handleWidth / 2), max(0, end - minimumTrim))...end, isFirst)
                        case .end:
                            let start = cuts.trim.lowerBound
                            onTrim(start...max(seconds(-handleWidth / 2), min(total, start + minimumTrim)), isFirst)
                        }
                    }
                    .onEnded { _ in drag = nil }
            )
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(L10n.string("再生位置"))
        .accessibilityValue(Text(verbatim: String(format: "%d:%02d", Int(current) / 60, Int(current) % 60)))
        .accessibilityAdjustableAction { direction in
            let step = max(cuts.duration / 20, 0.5) * (direction == .increment ? 1 : -1)
            onScrub(min(max(current + step, cuts.trim.lowerBound), cuts.trim.upperBound))
        }
    }

    // つまみの外側は広めに、内側は少しだけ
    private static func kind(at x: CGFloat, startX: CGFloat, endX: CGFloat, handleWidth: CGFloat) -> Drag {
        if x <= startX + 4 { return .start }
        if x >= endX - 4 { return .end }
        return .scrub
    }

    private func filmstrip(height: CGFloat) -> some View {
        HStack(spacing: 0) {
            // 画像の大きさで列の幅が広がらないよう、枠を先に決めてから画像を重ねる
            ForEach(Array(frames.enumerated()), id: \.offset) { _, image in
                Color.clear
                    .frame(maxWidth: .infinity)
                    .frame(height: height)
                    .overlay(Image(uiImage: image).resizable().scaledToFill())
                    .clipped()
            }
        }
        .frame(maxWidth: .infinity)
        .background(ReelTheme.accentSoft)
    }

    private func pieceMark(_ piece: EditPiece, width: CGFloat, height: CGFloat, isCurrent: Bool) -> some View {
        ZStack {
            if piece.isRemoved {
                Rectangle().fill(ReelTheme.background.opacity(0.82))
                if width > 24 {
                    Image(systemName: "trash").font(.system(size: 15)).foregroundColor(ReelTheme.secondary)
                }
            } else if mark == .mosaic, !piece.isPlain {
                ReelTheme.accentDeep.opacity(0.35)
                if width > 24 {
                    Image(systemName: "face.dashed").font(.system(size: 18)).foregroundColor(.white)
                }
            } else if mark == .speed, width > 34 {
                Text(SpeedPlan.title(for: piece.rate))
                    .font(ReelTheme.sans(12, weight: .semibold))
                    .foregroundColor(.white)
                    .shadow(color: .black.opacity(0.6), radius: 2)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
            }
            if isCurrent {
                RoundedRectangle(cornerRadius: 4, style: .continuous)
                    .strokeBorder(Color.white, lineWidth: 3)
                    .padding(.horizontal, 2)
                    .padding(.vertical, 3)
            }
        }
    }

    private func handle(_ icon: String, isLeading: Bool, height: CGFloat) -> some View {
        UnevenRoundedRectangle(
            topLeadingRadius: isLeading ? 9 : 0,
            bottomLeadingRadius: isLeading ? 9 : 0,
            bottomTrailingRadius: isLeading ? 0 : 9,
            topTrailingRadius: isLeading ? 0 : 9,
            style: .continuous
        )
        .fill(ReelTheme.accentDeep)
        .frame(width: handleWidth, height: height)
        .overlay(Image(systemName: icon).font(.system(size: 18, weight: .semibold)).foregroundColor(.white))
    }
}

// 共有の画面
struct ShareSheet: UIViewControllerRepresentable {
    let items: [Any]

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }

    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}
