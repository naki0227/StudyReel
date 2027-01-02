import Foundation

// 3.1：目標の Vlog（試験に向けた勉強を1本に）。いつからいつまで、どの教科を入れるか
enum GoalVlogRange: String, CaseIterable, Identifiable {
    case all, month, week

    var id: String { rawValue }

    var title: String {
        switch self {
        case .all: return L10n.string("全部")
        case .month: return L10n.format("%d日", 30)
        case .week: return L10n.format("%d日", 7)
        }
    }

    private var days: Int? {
        switch self {
        case .all: return nil
        case .month: return 30
        case .week: return 7
        }
    }

    // 目標を作った日から、達成した日・試験の日・今日のいちばん早い日まで。短い期間は、その終わりから数える
    func interval(createdAt: Date, deadline: Date, achievedAt: Date?, now: Date = Date(), calendar: Calendar = .current) -> DateInterval {
        let start = calendar.startOfDay(for: createdAt)
        let last = max(calendar.startOfDay(for: min(achievedAt ?? deadline, now)), start)
        let end = calendar.date(byAdding: .day, value: 1, to: last) ?? last
        guard let days, let from = calendar.date(byAdding: .day, value: -days, to: end) else { return DateInterval(start: start, end: end) }
        return DateInterval(start: max(start, from), end: end)
    }
}

enum GoalVlogPlan {
    // 日数に合わせて、週・月・年のどの作り方を使うか
    static func tier(_ interval: DateInterval, calendar: Calendar = .current) -> ReelTier {
        let days = calendar.dateComponents([.day], from: interval.start, to: interval.end).day ?? 0
        return days <= 7 ? .week : (days <= 31 ? .month : .year)
    }

    static func period(_ interval: DateInterval, calendar: Calendar = .current) -> String {
        func day(_ date: Date) -> String {
            let parts = calendar.dateComponents([.month, .day], from: date)
            return "\(parts.month ?? 0).\(parts.day ?? 0)"
        }
        let first = day(interval.start), last = day(interval.end.addingTimeInterval(-1))
        return first == last ? first : "\(first) – \(last)"
    }

    // はじめに入れる教科。目標に教材を登録してあればその教科、なければ全部
    static func initialSubjects(materials: [(id: UUID, subject: String)], goalMaterials: [UUID], studied: [String]) -> Set<String> {
        let linked = Set(materials.filter { goalMaterials.contains($0.id) }.map(\.subject)).intersection(studied)
        return linked.isEmpty ? Set(studied) : linked
    }
}
