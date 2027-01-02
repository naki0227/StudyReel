import Foundation
import Testing
import UIKit
@testable import StudyTimerAndVideo

// サムネイルとスタンプ
struct ThumbnailDesignTests {
    @Test func backgroundFillsAndStaysInside() {
        var design = ThumbnailDesign(shape: .wide)
        let image = CGSize(width: 1080, height: 1920), canvas = CGSize(width: 1920, height: 1080)
        design.focus = ThumbnailDesign.startingFocus(image: image, shape: .wide)
        #expect(design.focus.y == 0.46)
        #expect(ThumbnailDesign.startingFocus(image: image, shape: .tall).y == 0.5)
        for offset in [CGSize(width: 9000, height: 9000), CGSize(width: -9000, height: -9000)] {
            let rect = design.panned(by: offset, image: image, canvas: canvas).backgroundRect(image: image, canvas: canvas)
            #expect(rect.minX <= 0.01 && rect.minY <= 0.01 && rect.maxX >= canvas.width - 0.01 && rect.maxY >= canvas.height - 0.01)
        }
        // 指と同じだけ動く
        let before = design.backgroundRect(image: image, canvas: canvas).minY
        let after = design.panned(by: CGSize(width: 0, height: -40), image: image, canvas: canvas).backgroundRect(image: image, canvas: canvas).minY
        #expect(abs(after - before + 40) < 0.01)
    }

    @Test func handleTurnsAndResizes() {
        let item = ThumbnailItem(content: .own("a"), center: CGPoint(x: 0.5, y: 0.5), size: 0.2)
        let center = CGPoint(x: 100, y: 100)
        let bigger = item.resized(center: center, from: CGPoint(x: 120, y: 100), to: CGPoint(x: 140, y: 100))
        #expect(abs(bigger.size - 0.4) < 0.0001 && bigger.angle == 0)
        let turned = item.resized(center: center, from: CGPoint(x: 120, y: 100), to: CGPoint(x: 100, y: 120))
        #expect(abs(turned.size - 0.2) < 0.0001 && abs(turned.angle - 90) < 0.0001)
        #expect(item.scaled(by: 1, turn: 2).angle == 0)
        #expect(item.scaled(by: 100, turn: 0).size == ThumbnailItem.sizeRange.upperBound)
        #expect(item.moved(to: CGPoint(x: 0.51, y: 1.4)).center == CGPoint(x: 0.5, y: 1))
    }

    @Test func titleFitsEveryShape() {
        for shape in ThumbnailShape.allCases {
            let text = ThumbnailDesign.title(for: shape)
            let size = ThumbnailDesign.fontSize(text, size: 1.6, canvas: shape.pixelSize)
            let font = UIFont.systemFont(ofSize: size, weight: .regular).withSerifDesign()
            let widest = text.components(separatedBy: "\n").map { ($0 as NSString).size(withAttributes: [.font: font]).width }.max() ?? 0
            #expect(widest <= shape.pixelSize.width)
        }
        let design = ThumbnailDesign.starting(shape: .wide, ring: nil).reshaped(.tall)
        #expect(design.items.first?.center == ThumbnailDesign.titleSpot(for: .tall))
        #expect(design.items.first?.text == "study\nwith me")
        #expect(design.reshaped(.wide).items.first?.text == "study with me")
    }

    @Test func factsComeFromRecords() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Tokyo")!
        let day = calendar.date(from: DateComponents(year: 2027, month: 1, day: 2, hour: 12))!
        let sessions = (0..<3).map { (date: calendar.date(byAdding: .day, value: -$0, to: day)!, seconds: 3600) }
            + [(date: day.addingTimeInterval(3600), seconds: 1200)]
        let facts = ThumbnailFacts(date: day, sessions: sessions, deadlines: [day.addingTimeInterval(86400 * 14), day.addingTimeInterval(-86400)], calendar: calendar)
        #expect(facts.stickers == [.ring([3600, 1200]), .clock(4800), .streak(3), .dDay("D-14"), .date("1.2 sat")])
        #expect(facts.phrases == ["study with me", "1h 20m", "day 3", "D-14", "1.2 sat"])
    }

    @MainActor
    @Test func stickerGetsWhiteEdgeAndIsKept() throws {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = false
        let circle = UIGraphicsImageRenderer(size: CGSize(width: 200, height: 200), format: format).image { context in
            UIColor.blue.setFill()
            context.cgContext.fillEllipse(in: CGRect(x: 50, y: 50, width: 100, height: 100))
        }
        let sticker = StickerStore.outlined(circle)
        // まわりの余白は切り落とし、ふちの分だけ広い
        #expect(sticker.size.width > 100 && sticker.size.width < 130)
        // 上から見ていって、絵より先に白いふちが来る
        let column = (0..<20).map { pixel(sticker, x: Int(sticker.size.width / 2), y: $0) }
        let edge = try #require(column.first { $0.alpha > 200 })
        #expect(edge.red > 240 && edge.blue > 240, "\(column)")
        #expect(pixel(sticker, x: 0, y: 0).alpha < 20)

        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let name = try #require(StickerStore(folder: folder).add(sticker))
        let reopened = StickerStore(folder: folder)
        #expect(reopened.names == [name] && reopened.image(name) != nil)
        reopened.remove(name)
        #expect(StickerStore(folder: folder).names.isEmpty)
    }

    @MainActor
    @Test func rendersAtFullSize() throws {
        let photo = DemoArt.image(size: CGSize(width: 1080, height: 1920), scene: DemoArt.scenes[0], mosaic: true)
        for shape in ThumbnailShape.allCases {
            let design = ThumbnailDesign.starting(shape: shape, ring: .ring([3000, 5700]))
            let image = try #require(ThumbnailCanvas.render(design, background: photo))
            #expect(image.size == shape.pixelSize && image.scale == 1)
        }
    }

    private func pixel(_ image: UIImage, x: Int, y: Int) -> (red: UInt8, blue: UInt8, alpha: UInt8) {
        var data = [UInt8](repeating: 0, count: 4)
        let context = CGContext(data: &data, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4,
                                space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        if let cropped = image.cgImage?.cropping(to: CGRect(x: x, y: y, width: 1, height: 1)) {
            context?.draw(cropped, in: CGRect(x: 0, y: 0, width: 1, height: 1))
        }
        return (data[0], data[2], data[3])
    }
}
