import Foundation

// 2.3：1回の撮影の中の区間。撮影中に教科を切り替えたり、休憩ボタンを押したりすると区間が分かれる
// 保存するときは区間ごとに記録を分け、アプリ内の動画も区間ごとに切り分ける（教科ごとの統計と、今日の Vlog に並べるため）

// 区間の始まりの印。撮影中に積んでいく
struct SegmentMark: Equatable, Codable {
    // 教科。nil は「保存するときに選ぶ」
    var subject: String?
    var isBreak: Bool
    var startedAt: Date
    // その時点の勉強時間（タイマーの経過、秒）。休憩中はタイマーが止まるので進まない
    var elapsedAtStart: Int
    // 素の録画の中の秒。録画なしなら nil
    var videoTime: Double?
}

// 撮影が終わったときの区間。保存画面に渡す
struct RecordedSegment: Identifiable, Equatable {
    let id = UUID()
    var subject: String?
    var isBreak: Bool
    var startedAt: Date
    var endedAt: Date
    // 勉強の区間は勉強時間、休憩の区間は休憩していた時間（秒）
    var seconds: Int

    static func == (lhs: RecordedSegment, rhs: RecordedSegment) -> Bool {
        lhs.id == rhs.id
    }
}

enum RecordingSegments {
    // 切り替えてすぐ（この秒数より前）にまた切り替えたときは、新しい区間を作らずに直前の区間を置き換える
    // （撮り始めてすぐ教科を選んだときに、数秒だけの区間ができないように）
    static let replaceWithinSeconds: TimeInterval = 10

    // 区切りの印を足す。直前の区間が短すぎるときは置き換える
    static func appending(_ mark: SegmentMark, to marks: [SegmentMark]) -> [SegmentMark] {
        var marks = marks
        if let last = marks.last, mark.startedAt.timeIntervalSince(last.startedAt) < replaceWithinSeconds {
            var replaced = mark
            replaced.startedAt = last.startedAt
            replaced.elapsedAtStart = last.elapsedAtStart
            replaced.videoTime = last.videoTime
            marks[marks.count - 1] = replaced
            // 置き換えた結果、ひとつ前と同じ区間になったらまとめる
            if marks.count >= 2, marks[marks.count - 2].subject == replaced.subject, marks[marks.count - 2].isBreak == replaced.isBreak {
                marks.removeLast()
            }
            return marks
        }
        // 同じ区間をもう一度選んだときは何もしない
        if let last = marks.last, last.subject == mark.subject, last.isBreak == mark.isBreak {
            return marks
        }
        marks.append(mark)
        return marks
    }

    // 撮影を止めたときに、区間の一覧を作る
    static func segments(from marks: [SegmentMark], endedAt: Date, finalElapsed: Int) -> [RecordedSegment] {
        marks.enumerated().map { index, mark in
            let next = index + 1 < marks.count ? marks[index + 1] : nil
            let end = next?.startedAt ?? endedAt
            let seconds: Int
            if mark.isBreak {
                seconds = max(0, Int(end.timeIntervalSince(mark.startedAt)))
            } else {
                seconds = max(0, (next?.elapsedAtStart ?? finalElapsed) - mark.elapsedAtStart)
            }
            return RecordedSegment(subject: mark.subject, isBreak: mark.isBreak, startedAt: mark.startedAt, endedAt: end, seconds: seconds)
        }
    }

    // 素の録画の中の、2つ目以降の区間の始まり（秒）。録画していなければ空
    static func videoBoundaries(from marks: [SegmentMark]) -> [Double] {
        guard marks.count > 1 else { return [] }
        let times = marks.dropFirst().compactMap(\.videoTime)
        return times.count == marks.count - 1 ? times : []
    }
}

// 確認画面で選んだカットと速さで、素の録画の秒が書き出した動画の何秒になるか
struct VideoTimeMap {
    var trim: ClosedRange<Double>
    // 全部録画で速さを変えたときだけ
    var speed: SpeedPlan?
    // 3.1：途中で消した部分（順番どおりで、重ならない）
    var removed: [ClosedRange<Double>] = []

    var keptRanges: [ClosedRange<Double>] {
        var result: [ClosedRange<Double>] = []
        var start = trim.lowerBound
        for range in removed where range.upperBound > start && range.lowerBound < trim.upperBound {
            if range.lowerBound > start { result.append(start...range.lowerBound) }
            start = range.upperBound
        }
        if start < trim.upperBound || (result.isEmpty && removed.isEmpty) { result.append(start...trim.upperBound) }
        return result
    }

    func isRemoved(_ time: Double) -> Bool {
        removed.contains { $0.lowerBound <= time && time < $0.upperBound }
    }

    func outputTime(sourceTime: Double) -> Double {
        keptRanges.reduce(0) { total, range in
            let end = min(sourceTime, range.upperBound)
            guard end > range.lowerBound else { return total }
            return total + (speed?.outputTime(at: end, from: range.lowerBound) ?? end - range.lowerBound)
        }
    }

    // 区間の境目（素の録画の秒）から、書き出した動画を切る範囲を作る。長さのない区間は nil
    func outputRanges(boundaries: [Double], outputDuration: Double) -> [ClosedRange<Double>?] {
        let cuts = [0] + boundaries.map(outputTime(sourceTime:)).map { min(max($0, 0), outputDuration) } + [outputDuration]
        return (0..<(cuts.count - 1)).map { index in
            let start = cuts[index]
            let end = max(cuts[index + 1], start)
            // 0.3秒に満たない区間は動画にしない（カットで外した区間など）
            return end - start >= 0.3 ? start...end : nil
        }
    }

    // 区間の真ん中あたりの、素の録画の秒（サムネイル用）。カットで外れていれば nil
    func sourceMidpoint(boundaries: [Double], index: Int, sourceDuration: Double) -> Double? {
        let starts = [0] + boundaries
        let ends = boundaries + [sourceDuration]
        guard index < starts.count else { return nil }
        // 消した部分は避けて、残ったところのいちばん長い部分から
        let parts = keptRanges.compactMap { range -> ClosedRange<Double>? in
            let start = max(starts[index], range.lowerBound)
            let end = min(ends[index], range.upperBound)
            return end - start > 0.1 ? start...end : nil
        }
        guard let part = parts.max(by: { $0.upperBound - $0.lowerBound < $1.upperBound - $1.lowerBound }) else { return nil }
        return (part.lowerBound + part.upperBound) / 2
    }
}

// 区間ごとに切り分けた動画とサムネイル。区間の数と同じだけ並ぶ（切り分けられなかった区間は nil）
struct SegmentMediaFiles: Equatable {
    var thumbnailFileName: String?
    var videoFileName: String?
}
