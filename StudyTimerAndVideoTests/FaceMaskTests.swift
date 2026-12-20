import CoreImage
import Foundation
import Testing
@testable import StudyTimerAndVideo

// 3.0：顔が画面の端にかかったときのモザイク（レビュー「角に顔が写る場合対応してくれません」）
struct FaceMaskTests {
    // 枠は画面の外にはみ出してよい。内側へ押し戻さない
    @Test func clampKeepsPositionAtEdge() {
        let rect = FaceTrack.clamp(CGRect(x: 0.7, y: -0.2, width: 0.4, height: 0.5))
        #expect(abs(rect.minX - 0.7) < 0.0001)
        #expect(abs(rect.minY + 0.2) < 0.0001)
        // 真ん中は画面の中に置く
        let far = FaceTrack.clamp(CGRect(x: 1.2, y: -0.8, width: 0.4, height: 0.4))
        #expect(abs(far.midX - 1) < 0.0001)
        #expect(abs(far.midY) < 0.0001)
    }

    // 端にかかった顔は、その側をさらに広げる
    @Test func expandFaceGrowsTowardEdge() {
        let middle = FaceTracker.expandFace(CGRect(x: 0.4, y: 0.4, width: 0.2, height: 0.2))
        let top = FaceTracker.expandFace(CGRect(x: 0.4, y: 0.0, width: 0.2, height: 0.2))
        #expect(top.height > middle.height + 0.05)
        #expect(top.minY < 0)
        let right = FaceTracker.expandFace(CGRect(x: 0.8, y: 0.4, width: 0.2, height: 0.2))
        #expect(right.maxX > 1)
    }

    @Test func edgeFillsOnlyOnTouchingSides() {
        let bounds = CGRect(x: 0, y: 0, width: 400, height: 300)
        #expect(VideoExporter.edgeFills(CGRect(x: 100, y: 100, width: 100, height: 100), bounds: bounds).isEmpty)
        // 右上の角（CIImage は下が原点なので上は maxY）
        let corner = VideoExporter.edgeFills(CGRect(x: 330, y: 230, width: 100, height: 100), bounds: bounds)
        #expect(corner.count == 2)
    }

    // 右の端にかかった顔：丸のモザイクでも、枠の右上の隅（楕円の外）まで隠れる
    @Test func ovalCoversCornerAtEdge() throws {
        let size = CGSize(width: 400, height: 300)
        let bounds = CGRect(origin: .zero, size: size)
        let checker = CIFilter(name: "CICheckerboardGenerator", parameters: [
            "inputCenter": CIVector(x: 0, y: 0),
            "inputColor0": CIColor(red: 0, green: 0, blue: 0),
            "inputColor1": CIColor(red: 1, green: 1, blue: 1),
            "inputWidth": 2,
            "inputSharpness": 1
        ])!.outputImage!.cropped(to: bounds)
        let rect = CGRect(x: 300, y: 150, width: 120, height: 120)
        let context = CIContext()

        func corner(_ shape: FaceMaskShape, fills: Bool) -> [UInt8] {
            let image = fills
                ? VideoExporter.mosaic(checker, in: rect, canvasSize: size, shape: shape)
                : checker
            var pixel = [UInt8](repeating: 0, count: 4)
            context.render(image, toBitmap: &pixel, rowBytes: 4, bounds: CGRect(x: 398, y: 267, width: 1, height: 1),
                           format: .RGBA8, colorSpace: nil)
            return pixel
        }
        let original = corner(.oval, fills: false)
        // 細かい市松模様は、モザイクにすると灰色に混ざる。隅が元のまま（黒か白）なら隠れていない
        for shape in FaceMaskShape.allCases {
            let hidden = corner(shape, fills: true)
            #expect(hidden != original, "\(shape) で枠の右上の隅が隠れていません")
            #expect(hidden[0] > 20 && hidden[0] < 235, "\(shape): \(hidden)")
        }
    }
}
