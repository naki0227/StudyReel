import Foundation

// 3.1：タイムラプスのコマを、動画の何秒に置くか。
// ふだんは interval 秒に1枚を 1/10 秒ずつ並べる。普通の速さで撮る間は、来たコマを全部、撮った間隔のまま並べる
struct TimelapseClock {
    static let frameDuration = 0.1

    struct Frame: Equatable {
        let time: Double
        let duration: Double
    }

    let interval: Double
    // 次のコマを置く秒（いまの動画の長さ）
    private(set) var nextTime = 0.0
    private var sinceLast: Double?

    init(interval: Double) {
        self.interval = interval
    }

    // gap は前のコマからの秒。書くコマなら置く場所を返す
    mutating func step(gap: Double, isRealTime: Bool) -> Frame? {
        if isRealTime {
            sinceLast = 0
            return Frame(time: nextTime, duration: min(max(gap, 1.0 / 60), Self.frameDuration / 2))
        }
        if let waited = sinceLast, waited + gap < interval {
            sinceLast = waited + gap
            return nil
        }
        sinceLast = 0
        return Frame(time: nextTime, duration: Self.frameDuration)
    }

    // 書けたときだけ進める
    mutating func advance(by duration: Double) {
        nextTime += duration
    }
}

// 3.1：動画の中の「普通の速さで撮ったところ」。コマの間隔で分かるので、印を別に残さなくてよい
enum RealTimeMoments {
    // times はコマの秒（順番どおり）。タイムラプスのコマがない動画（全部録画）は、全部が普通の速さなので空を返す
    static func ranges(frameTimes times: [Double]) -> [ClosedRange<Double>] {
        guard times.count > 2 else { return [] }
        let gaps = zip(times.dropFirst(), times).map { $0 - $1 }
        guard gaps.contains(where: { $0 > 0.075 }) else { return [] }
        var result: [ClosedRange<Double>] = []
        var start: Double?
        for (index, gap) in gaps.enumerated() {
            if gap <= 0.075 {
                if start == nil { start = times[index] }
            } else if let from = start {
                result.append(from...times[index])
                start = nil
            }
        }
        if let from = start, let last = times.last { result.append(from...last) }
        return result.filter { $0.upperBound - $0.lowerBound >= 0.5 }
    }
}

// 3.1：Vlog に縮めるとき、普通の速さで撮ったところは速くしない。残りを縮めて長さを合わせる
struct VlogPace {
    // (元の秒, 出力の秒) の折れ線
    private let points: [(source: Double, output: Double)]

    init(sourceDuration: Double, outputDuration: Double, moments: [ClosedRange<Double>]) {
        let clipped = moments
            .map { max(0, $0.lowerBound)...max(max(0, $0.lowerBound), min(sourceDuration, $0.upperBound)) }
            .filter { $0.upperBound > $0.lowerBound }
        let momentTotal = clipped.reduce(0) { $0 + $1.upperBound - $1.lowerBound }
        let rest = sourceDuration - momentTotal
        // 元より長く見せるときや、全部が普通の速さのときは、ならして使う
        guard outputDuration < sourceDuration, momentTotal > 0, rest > 0.01 else {
            points = [(0, 0), (max(sourceDuration, 0.001), outputDuration)]
            return
        }
        // 長すぎるときは、全体の7割まで
        let kept = min(momentTotal, outputDuration * 0.7)
        let momentRate = kept / momentTotal
        let restRate = (outputDuration - kept) / rest
        var line: [(source: Double, output: Double)] = [(0, 0)]
        var source = 0.0, output = 0.0
        for moment in clipped {
            output += max(0, moment.lowerBound - source) * restRate
            line.append((moment.lowerBound, output))
            output += (moment.upperBound - moment.lowerBound) * momentRate
            source = moment.upperBound
            line.append((source, output))
        }
        line.append((sourceDuration, outputDuration))
        points = line
    }

    func output(at time: Double) -> Double {
        guard let last = points.last, time < last.source else { return points.last?.output ?? 0 }
        for (a, b) in zip(points, points.dropFirst()) where time <= b.source {
            guard b.source > a.source else { continue }
            return a.output + (b.output - a.output) * max(0, time - a.source) / (b.source - a.source)
        }
        return last.output
    }

    // 出力の秒に出すのは、元の何秒のコマか
    func source(at time: Double) -> Double {
        guard let last = points.last, time < last.output else { return points.last?.source ?? 0 }
        for (a, b) in zip(points, points.dropFirst()) where time <= b.output {
            guard b.output > a.output else { continue }
            return a.source + (b.source - a.source) * max(0, time - a.output) / (b.output - a.output)
        }
        return last.source
    }
}
