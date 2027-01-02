import SwiftUI
import UIKit

// 3.1：自分のスタンプ。写真の切り抜きか手描きを、白いふち付きの PNG でアプリの中に置く
@MainActor
final class StickerStore: ObservableObject {
    static let shared = StickerStore()

    // 新しい順
    @Published private(set) var names: [String] = []
    private let folder: URL
    private var cache: [String: UIImage] = [:]

    init(folder: URL? = nil) {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        self.folder = folder ?? base.appendingPathComponent("Stickers", isDirectory: true)
        try? FileManager.default.createDirectory(at: self.folder, withIntermediateDirectories: true)
        let files = (try? FileManager.default.contentsOfDirectory(at: self.folder, includingPropertiesForKeys: [.creationDateKey])) ?? []
        names = files.filter { $0.pathExtension == "png" }
            .map { ($0.lastPathComponent, (try? $0.resourceValues(forKeys: [.creationDateKey]))?.creationDate ?? .distantPast) }
            .sorted { $0.1 > $1.1 }
            .map(\.0)
    }

    func image(_ name: String) -> UIImage? {
        if let image = cache[name] { return image }
        guard let image = UIImage(contentsOfFile: folder.appendingPathComponent(name).path) else { return nil }
        cache[name] = image
        return image
    }

    // ふちを付けた画像を登録する
    func add(_ sticker: UIImage) -> String? {
        let name = "\(UUID().uuidString).png"
        guard let data = sticker.pngData(),
              (try? data.write(to: folder.appendingPathComponent(name), options: .atomic)) != nil else { return nil }
        cache[name] = sticker
        names.insert(name, at: 0)
        return name
    }

    func remove(_ name: String) {
        try? FileManager.default.removeItem(at: folder.appendingPathComponent(name))
        names.removeAll { $0 == name }
        // 置いてあるサムネイルからは消さないので、画像は画面を閉じるまで残す
    }

    // 写真に写っているものだけを切り抜いて、ふちを付ける
    nonisolated static func cutOut(_ photo: UIImage) -> UIImage {
        let lifted = CustomDigits.liftSubject(from: resized(photo, longest: 1600))
        return outlined(lifted)
    }

    // 形にそって白いふちを付ける（シールのように見せる）
    nonisolated static func outlined(_ image: UIImage, longest: CGFloat = 720) -> UIImage {
        let small = resized(image, longest: longest)
        let art = CustomDigits.trim(small) ?? small
        let border = max(art.size.width, art.size.height) * 0.035
        let silhouette = art.withTintColor(.white, renderingMode: .alwaysOriginal)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = false
        let size = CGSize(width: art.size.width + border * 2, height: art.size.height + border * 2)
        return UIGraphicsImageRenderer(size: size, format: format).image { _ in
            for step in 0..<36 {
                let angle = CGFloat(step) * .pi / 18
                silhouette.draw(at: CGPoint(x: border + cos(angle) * border, y: border + sin(angle) * border))
            }
            art.draw(at: CGPoint(x: border, y: border))
        }
    }

    // 1ポイント＝1ピクセルで、向きも直した画像にする
    nonisolated static func resized(_ image: UIImage, longest: CGFloat) -> UIImage {
        let pixels = CGSize(width: image.size.width * image.scale, height: image.size.height * image.scale)
        let scale = min(1, longest / max(pixels.width, pixels.height, 1))
        let size = CGSize(width: max(1, (pixels.width * scale).rounded()), height: max(1, (pixels.height * scale).rounded()))
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = false
        return UIGraphicsImageRenderer(size: size, format: format).image { _ in
            image.draw(in: CGRect(origin: .zero, size: size))
        }
    }
}
