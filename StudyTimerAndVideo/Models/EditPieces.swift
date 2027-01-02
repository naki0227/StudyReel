import Foundation

// 3.1：確認画面の編集。動画を再生位置で分けて、分けた部分ごとに「消す」「モザイクを外す」「速さ」を決める。
// 時刻はどれも素の録画の秒
struct EditPiece: Equatable {
    var range: ClosedRange<Double>
    var isRemoved = false
    var isPlain = false
    var rate = 1.0
}

struct EditPieces: Equatable {
    // これより短くは分けない・残さない
    static let minimumLength = 0.5

    private(set) var items: [EditPiece]
    private(set) var trim: ClosedRange<Double>

    init(duration: Double) {
        let whole = 0...max(duration, 0)
        items = [EditPiece(range: whole)]
        trim = whole
    }

    var duration: Double { items.last?.range.upperBound ?? 0 }

    func index(at time: Double) -> Int {
        items.lastIndex { $0.range.lowerBound <= time } ?? 0
    }

    func canSplit(at time: Double) -> Bool {
        let range = items[index(at: time)].range
        return trim.contains(time)
            && time - range.lowerBound >= Self.minimumLength
            && range.upperBound - time >= Self.minimumLength
    }

    mutating func split(at time: Double) {
        guard canSplit(at: time) else { return }
        let index = index(at: time)
        var left = items[index], right = items[index]
        left.range = left.range.lowerBound...time
        right.range = time...right.range.upperBound
        items.replaceSubrange(index...index, with: [left, right])
    }

    mutating func setTrim(_ range: ClosedRange<Double>) {
        var next = self
        next.trim = max(0, range.lowerBound)...min(duration, range.upperBound)
        // 残る部分がなくなる端の動かし方はしない
        if next.keptSeconds >= Self.minimumLength { self = next }
    }

    // 全部は消せない
    func canRemove(at index: Int) -> Bool {
        var next = self
        next.items[index].isRemoved = true
        return next.keptSeconds >= Self.minimumLength
    }

    mutating func toggleRemoved(at index: Int) {
        guard items[index].isRemoved || canRemove(at: index) else { return }
        items[index].isRemoved.toggle()
    }

    mutating func setPlain(_ isPlain: Bool, at index: Int) {
        items[index].isPlain = isPlain
    }

    mutating func setRate(_ rate: Double, at index: Int) {
        items[index].rate = rate
    }

    var removedRanges: [ClosedRange<Double>] { Self.merged(items.filter(\.isRemoved).map(\.range)) }
    var plainRanges: [ClosedRange<Double>] { Self.merged(items.filter(\.isPlain).map(\.range)) }

    var speedPlan: SpeedPlan {
        SpeedPlan(base: 1, segments: items.filter { $0.rate != 1 }.map { SpeedSegment(range: $0.range, rate: $0.rate) })
    }

    // 使う部分（端のカットと、消した部分を除いたもの）
    var keptRanges: [ClosedRange<Double>] { VideoTimeMap(trim: trim, speed: nil, removed: removedRanges).keptRanges }
    private var keptSeconds: Double { keptRanges.reduce(0) { $0 + $1.upperBound - $1.lowerBound } }

    // となり合う部分はつなげる
    private static func merged(_ ranges: [ClosedRange<Double>]) -> [ClosedRange<Double>] {
        ranges.reduce(into: []) { result, range in
            if let last = result.last, last.upperBound >= range.lowerBound {
                result[result.count - 1] = last.lowerBound...range.upperBound
            } else {
                result.append(range)
            }
        }
    }
}
