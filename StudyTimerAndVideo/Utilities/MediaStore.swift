import AVFoundation
import CoreImage
import ImageIO
import UIKit

// アプリ内に残すサムネイルと動画。どちらも端末の中だけに置き、外部には送らない
enum MediaStore {
    static let keepVideoKey = "keep_video_in_app"

    static var keepsVideoInApp: Bool {
        UserDefaults.standard.object(forKey: keepVideoKey) as? Bool ?? true
    }

    static var directory: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        let url = base.appendingPathComponent("Media", isDirectory: true)
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    static func url(for name: String) -> URL {
        directory.appendingPathComponent(name)
    }

    private static let cache = NSCache<NSString, UIImage>()

    static func thumbnail(named name: String?) -> UIImage? {
        guard let name else { return nil }
        if let cached = cache.object(forKey: name as NSString) {
            return cached
        }
        guard let image = UIImage(contentsOfFile: url(for: name).path) else { return nil }
        cache.setObject(image, forKey: name as NSString)
        return image
    }

    // 画像の大きさだけを読む（中身は読み込まない）。サムネイルから動画の縦横を知るのに使う
    static func imageSize(named name: String?) -> CGSize? {
        guard let name,
              let source = CGImageSourceCreateWithURL(url(for: name) as CFURL, nil),
              let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let width = properties[kCGImagePropertyPixelWidth] as? CGFloat,
              let height = properties[kCGImagePropertyPixelHeight] as? CGFloat else { return nil }
        let orientation = properties[kCGImagePropertyOrientation] as? UInt32 ?? 1
        // 5〜8 は90度回っている
        return orientation >= 5 ? CGSize(width: height, height: width) : CGSize(width: width, height: height)
    }

    static func videoURL(named name: String?) -> URL? {
        guard let name else { return nil }
        let url = url(for: name)
        return FileManager.default.fileExists(atPath: url.path) ? url : nil
    }

    static func delete(_ names: String?...) {
        for name in names.compactMap({ $0 }) {
            cache.removeObject(forKey: name as NSString)
            try? FileManager.default.removeItem(at: url(for: name))
        }
    }

    // 教材の表紙など、画像をアプリ内に保存する
    static func storeImage(_ image: UIImage) -> String? {
        guard let data = image.jpegData(compressionQuality: 0.85) else { return nil }
        let name = "\(UUID().uuidString).jpg"
        do {
            try data.write(to: url(for: name), options: .atomic)
            return name
        } catch {
            return nil
        }
    }

    // 書き出した動画をアプリ内にコピーする（写真アプリから消しても見返せるように）
    static func storeVideo(copying source: URL) -> String? {
        let name = "\(UUID().uuidString).mov"
        do {
            try FileManager.default.copyItem(at: source, to: url(for: name))
            return name
        } catch {
            return nil
        }
    }

    // 素の録画から真ん中あたりの1コマを取り出し、顔にモザイクをかけて保存する
    static func makeThumbnail(from result: RecordingResult, at time: Double? = nil, completion: @escaping (String?) -> Void) {
        DispatchQueue.global(qos: .userInitiated).async {
            let name = renderThumbnail(from: result, at: time)
            DispatchQueue.main.async { completion(name) }
        }
    }

    // 2.3：区間ごとの動画を作る。書き出した動画（アプリ内）を区間ごとに切り分け、サムネイルは素の録画の区間の真ん中から作る
    // 切り分けられなかった区間は nil のまま。ひとつも切り分けられなければ空を返し、呼び出し元は元の1本を使う
    static func makeSegmentMedia(
        result: RecordingResult,
        storedVideoName: String?,
        timeMap: VideoTimeMap
    ) async -> [SegmentMediaFiles] {
        let boundaries = result.segmentBoundaries
        guard !boundaries.isEmpty else { return [] }
        let count = boundaries.count + 1
        let sourceDuration = (try? await AVURLAsset(url: result.url).load(.duration).seconds) ?? 0
        var files = Array(repeating: SegmentMediaFiles(), count: count)

        for index in 0..<count {
            if let mid = timeMap.sourceMidpoint(boundaries: boundaries, index: index, sourceDuration: sourceDuration) {
                files[index].thumbnailFileName = renderThumbnail(from: result, at: mid)
            }
        }

        guard let storedVideoName, let source = videoURL(named: storedVideoName) else { return files }
        let asset = AVURLAsset(url: source)
        guard let outputDuration = try? await asset.load(.duration).seconds, outputDuration > 0 else { return files }
        let ranges = timeMap.outputRanges(boundaries: boundaries, outputDuration: outputDuration)
        var splitAny = false
        for (index, range) in ranges.enumerated() {
            guard let range,
                  let session = AVAssetExportSession(asset: asset, presetName: AVAssetExportPresetPassthrough) else { continue }
            session.timeRange = CMTimeRange(
                start: CMTime(seconds: range.lowerBound, preferredTimescale: 600),
                end: CMTime(seconds: range.upperBound, preferredTimescale: 600)
            )
            let name = "\(UUID().uuidString).mov"
            do {
                try await session.export(to: url(for: name), as: .mov)
                files[index].videoFileName = name
                splitAny = true
            } catch {
                print("❌ split error: \(error)")
            }
        }
        if splitAny {
            // 切り分けられた区間がひとつでもあれば元の1本は消す（同じ映像を二重に持たない）
            delete(storedVideoName)
        } else {
            for file in files { delete(file.thumbnailFileName) }
            return []
        }
        return files
    }

    private static func renderThumbnail(from result: RecordingResult, at requestedTime: Double? = nil) -> String? {
        let asset = AVURLAsset(url: result.url)
        let duration = asset.duration.seconds
        guard duration.isFinite, duration > 0 else { return nil }

        let time = min(max(requestedTime ?? duration * 0.5, 0), duration)
        let generator = AVAssetImageGenerator(asset: asset)
        generator.requestedTimeToleranceBefore = .zero
        generator.requestedTimeToleranceAfter = .zero
        guard let frame = try? generator.copyCGImage(at: CMTime(seconds: time, preferredTimescale: 600), actualTime: nil) else {
            return nil
        }

        let size = CGSize(width: frame.width, height: frame.height)
        var image = CIImage(cgImage: frame)
        // サムネイルは常に顔を隠す。少し広めにとる
        // 「この場面はモザイクなし」にしていても、アプリ内のサムネイルは顔を隠しておく
        if let base = result.track.baseRect(at: time) {
            let rect = FaceTrack.apply(result.track.adjustments[base.1] ?? FaceAdjustment(), to: base.0)
            let wider = FaceTrack.apply(FaceAdjustment(scale: 1.15), to: rect)
            image = VideoExporter.mosaic(image, in: VideoExporter.ciRect(for: wider, canvasSize: size), canvasSize: size)
        }

        let scale = 640 / max(size.width, size.height)
        let scaled = image.cropped(to: CGRect(origin: .zero, size: size))
            .transformed(by: CGAffineTransform(scaleX: scale, y: scale))
        guard let output = CIContext().createCGImage(scaled, from: scaled.extent),
              let data = UIImage(cgImage: output).jpegData(compressionQuality: 0.82) else { return nil }

        let name = "\(UUID().uuidString).jpg"
        do {
            try data.write(to: url(for: name), options: .atomic)
            return name
        } catch {
            return nil
        }
    }
}

// 録画後に保存画面へ渡すもの
struct SessionMedia {
    var thumbnailFileName: String?
    var videoFileName: String?
    // 撮影中に机を離れていた時間（秒）。記録に残す
    var awaySeconds: Int?
    // 2.3：区間ごとに切り分けた動画とサムネイル。区切らなかった、または切り分けられなかったときは空
    var segments: [SegmentMediaFiles] = []

    func discard() {
        MediaStore.delete(thumbnailFileName, videoFileName)
        for segment in segments {
            MediaStore.delete(segment.thumbnailFileName, segment.videoFileName)
        }
    }
}
