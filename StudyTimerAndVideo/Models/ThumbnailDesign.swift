import CoreGraphics
import Foundation
import UIKit

// 3.1：サムネイル（動画の表紙）の中身。場所と大きさは画像に対する割合で持ち、画面でも書き出しでも同じ絵になる

enum ThumbnailShape: String, CaseIterable, Identifiable {
    case wide, tall, square

    var id: String { rawValue }

    var pixelSize: CGSize {
        switch self {
        case .wide: return CGSize(width: 1920, height: 1080)
        case .tall: return CGSize(width: 1080, height: 1920)
        case .square: return CGSize(width: 1080, height: 1080)
        }
    }

    var title: String {
        switch self {
        case .wide: return L10n.string("横")
        case .tall: return L10n.string("縦")
        case .square: return L10n.string("正方形")
        }
    }

    var icon: String {
        switch self {
        case .wide: return "rectangle"
        case .tall: return "rectangle.portrait"
        case .square: return "square"
        }
    }
}

enum ThumbnailColor: String, CaseIterable, Identifiable {
    case white, sky, ink
    var id: String { rawValue }
}

// 自分の記録から作るスタンプ
enum RecordSticker: Hashable {
    // その日の記録（秒）。1本がその長さのフィルムになる
    case ring([Int])
    case clock(Int)
    case streak(Int)
    case dDay(String)
    case date(String)

    var id: String {
        switch self {
        case .ring: return "ring"
        case .clock: return "clock"
        case .streak: return "streak"
        case .dDay: return "dday"
        case .date: return "date"
        }
    }
}

struct ThumbnailItem: Identifiable, Equatable {
    enum Content: Equatable {
        case text(String, ThumbnailColor)
        // 自分のスタンプ（StickerStore のファイル名）
        case own(String)
        case record(RecordSticker)
    }

    var id = UUID()
    var content: Content
    // 画像に対する真ん中の位置（0〜1）
    var center: CGPoint
    // 画像の短い辺に対する大きさ。文字は字の大きさ、スタンプは幅
    var size: CGFloat
    var angle: Double = 0

    var text: String? {
        if case .text(let text, _) = content { return text }
        return nil
    }

    static let sizeRange: ClosedRange<CGFloat> = 0.06...1.6

    // 角のつまみを引いたとき。真ん中からの距離で大きさ、向きで傾きを決める（画面の座標）
    func resized(center origin: CGPoint, from start: CGPoint, to end: CGPoint) -> ThumbnailItem {
        let before = CGVector(dx: start.x - origin.x, dy: start.y - origin.y)
        let after = CGVector(dx: end.x - origin.x, dy: end.y - origin.y)
        let length = hypot(before.dx, before.dy)
        guard length > 1 else { return self }
        let turn = (atan2(after.dy, after.dx) - atan2(before.dy, before.dx)) * 180 / .pi
        return scaled(by: hypot(after.dx, after.dy) / length, turn: turn)
    }

    func scaled(by factor: CGFloat, turn: Double) -> ThumbnailItem {
        var item = self
        item.size = min(max(size * factor, Self.sizeRange.lowerBound), Self.sizeRange.upperBound)
        var angle = (self.angle + turn).truncatingRemainder(dividingBy: 360)
        if angle > 180 { angle -= 360 }
        if angle < -180 { angle += 360 }
        // まっすぐに近いときは、まっすぐにする
        item.angle = abs(angle) < 3 ? 0 : angle
        return item
    }

    // 真ん中に近いときは、真ん中に吸い付く。画像の外には出さない
    func moved(to point: CGPoint) -> ThumbnailItem {
        func snap(_ value: CGFloat) -> CGFloat {
            abs(value - 0.5) < 0.018 ? 0.5 : min(max(value, 0), 1)
        }
        var item = self
        item.center = CGPoint(x: snap(point.x), y: snap(point.y))
        return item
    }
}

struct ThumbnailDesign: Equatable {
    var shape: ThumbnailShape
    var items: [ThumbnailItem] = []
    // 後ろの画像のどこを見せるか（0 は左・上、1 は右・下）と、どれだけ寄るか
    var focus = CGPoint(x: 0.5, y: 0.5)
    var zoom: CGFloat = 1

    static let title = "study with me"

    // はじめの形。大きい文字と、その日の勉強時間の輪
    static func starting(shape: ThumbnailShape, ring: RecordSticker?) -> ThumbnailDesign {
        var design = ThumbnailDesign(shape: shape)
        design.items.append(ThumbnailItem(
            content: .text(title(for: shape), .white),
            center: titleSpot(for: shape),
            size: shape == .wide ? 0.25 : 0.2
        ))
        if let ring {
            design.items.append(ThumbnailItem(
                content: .record(ring),
                center: ringSpot(for: shape),
                size: shape == .wide ? 0.34 : 0.32,
                angle: -8
            ))
        }
        return design
    }

    // 顔は真ん中あたりに来るので、文字は上（縦）か下（横・正方形）に置く
    static func titleSpot(for shape: ThumbnailShape) -> CGPoint {
        switch shape {
        case .tall: return CGPoint(x: 0.5, y: 0.19)
        case .wide: return CGPoint(x: 0.42, y: 0.81)
        case .square: return CGPoint(x: 0.5, y: 0.76)
        }
    }

    static func ringSpot(for shape: ThumbnailShape) -> CGPoint {
        switch shape {
        case .tall: return CGPoint(x: 0.74, y: 0.82)
        case .wide: return CGPoint(x: 0.87, y: 0.25)
        case .square: return CGPoint(x: 0.8, y: 0.2)
        }
    }

    // スタンプを続けて貼るときの置き場所。文字と、はじめのリングをよける
    static func stickerSpots(for shape: ThumbnailShape) -> [CGPoint] {
        switch shape {
        case .tall: return [CGPoint(x: 0.5, y: 0.5), CGPoint(x: 0.26, y: 0.78), CGPoint(x: 0.76, y: 0.56), CGPoint(x: 0.24, y: 0.56), CGPoint(x: 0.5, y: 0.68)]
        case .wide: return [CGPoint(x: 0.5, y: 0.4), CGPoint(x: 0.14, y: 0.28), CGPoint(x: 0.87, y: 0.7), CGPoint(x: 0.34, y: 0.24), CGPoint(x: 0.66, y: 0.26)]
        case .square: return [CGPoint(x: 0.5, y: 0.4), CGPoint(x: 0.2, y: 0.2), CGPoint(x: 0.82, y: 0.46), CGPoint(x: 0.18, y: 0.46), CGPoint(x: 0.5, y: 0.16)]
        }
    }

    static func title(for shape: ThumbnailShape) -> String {
        shape == .wide ? title : "study\nwith me"
    }

    // 形を変える。はじめの文字のままなら、改行も合わせる
    func reshaped(_ shape: ThumbnailShape) -> ThumbnailDesign {
        var design = self
        design.shape = shape
        design.items = items.map { item in
            var item = item
            // 動かしていないものは、新しい形の置き場所へ
            if item.center == Self.ringSpot(for: self.shape) { item.center = Self.ringSpot(for: shape) }
            if item.center == Self.titleSpot(for: self.shape) { item.center = Self.titleSpot(for: shape) }
            if case .text(let text, let color) = item.content, text == Self.title(for: self.shape) {
                item.content = .text(Self.title(for: shape), color)
            }
            return item
        }
        return design
    }

    // はじめに見せるところ。縦の動画を横の形に入れるときは、頭から手元までが入るところ
    static func startingFocus(image: CGSize, shape: ThumbnailShape) -> CGPoint {
        let canvas = shape.pixelSize
        let isTaller = image.height * canvas.width > canvas.height * image.width * 1.2
        return CGPoint(x: 0.5, y: isTaller ? (shape == .wide ? 0.46 : 0.55) : 0.5)
    }

    // 後ろの画像を置く枠。すき間なく埋める
    func backgroundRect(image: CGSize, canvas: CGSize) -> CGRect {
        guard image.width > 0, image.height > 0 else { return CGRect(origin: .zero, size: canvas) }
        let scale = max(canvas.width / image.width, canvas.height / image.height) * max(zoom, 1)
        let width = image.width * scale, height = image.height * scale
        return CGRect(x: (canvas.width - width) * focus.x, y: (canvas.height - height) * focus.y, width: width, height: height)
    }

    // 後ろの画像を指で動かす
    func panned(by offset: CGSize, image: CGSize, canvas: CGSize) -> ThumbnailDesign {
        let rect = backgroundRect(image: image, canvas: canvas)
        let extraWidth = rect.width - canvas.width, extraHeight = rect.height - canvas.height
        var design = self
        if extraWidth > 1 { design.focus.x = min(max(focus.x - offset.width / extraWidth, 0), 1) }
        if extraHeight > 1 { design.focus.y = min(max(focus.y - offset.height / extraHeight, 0), 1) }
        return design
    }

    // はみ出さない字の大きさ
    static func fontSize(_ text: String, size: CGFloat, canvas: CGSize) -> CGFloat {
        let wanted = size * min(canvas.width, canvas.height)
        let font = UIFont.systemFont(ofSize: 100, weight: .regular).withSerifDesign()
        let widest = text.components(separatedBy: "\n").map { ($0 as NSString).size(withAttributes: [.font: font]).width }.max() ?? 0
        guard widest > 0 else { return wanted }
        return min(wanted, canvas.width * 0.94 / widest * 100)
    }
}

// サムネイルに使う、その日の数字
struct ThumbnailFacts: Equatable {
    var stickers: [RecordSticker] = []

    init() {}

    init(date: Date, sessions: [(date: Date, seconds: Int)], deadlines: [Date], calendar: Calendar = .current) {
        let today = sessions.filter { calendar.isDate($0.date, inSameDayAs: date) && $0.seconds > 0 }.sorted { $0.date < $1.date }
        let total = today.reduce(0) { $0 + $1.seconds }
        if total >= 60 {
            stickers.append(.ring(today.map(\.seconds)))
            stickers.append(.clock(total))
        }
        let streak = StudyStreak.count(days: Set(sessions.map { calendar.startOfDay(for: $0.date) }), now: date, calendar: calendar)
        if streak >= 2 { stickers.append(.streak(streak)) }
        let day = calendar.startOfDay(for: date)
        if let deadline = deadlines.map({ calendar.startOfDay(for: $0) }).filter({ $0 >= day }).min() {
            let left = calendar.dateComponents([.day], from: day, to: deadline).day ?? 0
            stickers.append(.dDay(left == 0 ? "D-day" : "D-\(left)"))
        }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.calendar = calendar
        formatter.timeZone = calendar.timeZone
        formatter.dateFormat = "M.d EEE"
        stickers.append(.date(formatter.string(from: date).lowercased()))
    }

    // そのまま文字にもできる
    var phrases: [String] {
        [ThumbnailDesign.title] + stickers.compactMap { sticker in
            switch sticker {
            case .ring: return nil
            case .clock(let seconds): return Self.short(seconds)
            case .streak(let days): return "day \(days)"
            case .dDay(let text), .date(let text): return text
            }
        }
    }

    static func short(_ seconds: Int) -> String {
        let hours = seconds / 3600, minutes = seconds % 3600 / 60
        if hours == 0 { return "\(minutes)m" }
        return minutes == 0 ? "\(hours)h" : "\(hours)h \(minutes)m"
    }
}
