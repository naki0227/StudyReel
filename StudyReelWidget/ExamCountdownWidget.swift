import SwiftUI
import WidgetKit

// 「試験まであと◯日」（2.2、無料）。アプリで決めた目標の名前と期日を、ホーム画面とロック画面に出す
struct ExamCountdownEntry: TimelineEntry {
    let date: Date
    let title: String
    let deadline: Date?

    // 今日を0として、期日まであと何日か（過ぎたらマイナス）
    var daysLeft: Int? {
        guard let deadline else { return nil }
        let calendar = Calendar.current
        return calendar.dateComponents([.day], from: calendar.startOfDay(for: date), to: calendar.startOfDay(for: deadline)).day
    }
}

struct ExamCountdownProvider: TimelineProvider {
    private static let suiteName = "group.com.ni.StudyTimerAndVideo"

    func placeholder(in context: Context) -> ExamCountdownEntry {
        ExamCountdownEntry(date: Date(), title: "共通テスト 8割", deadline: Calendar.current.date(byAdding: .day, value: 46, to: Date()))
    }

    func getSnapshot(in context: Context, completion: @escaping (ExamCountdownEntry) -> Void) {
        completion(context.isPreview ? placeholder(in: context) : entry(at: Date()))
    }

    // 日付が変わるたびに1日ずつ減らす。1週間分を先に作っておく
    func getTimeline(in context: Context, completion: @escaping (Timeline<ExamCountdownEntry>) -> Void) {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())
        var entries = [entry(at: Date())]
        for offset in 1...7 {
            if let day = calendar.date(byAdding: .day, value: offset, to: today) {
                entries.append(entry(at: day.addingTimeInterval(30)))
            }
        }
        completion(Timeline(entries: entries, policy: .atEnd))
    }

    private func entry(at date: Date) -> ExamCountdownEntry {
        let defaults = UserDefaults(suiteName: Self.suiteName)
        let seconds = defaults?.double(forKey: "exam_widget_deadline") ?? 0
        return ExamCountdownEntry(
            date: date,
            title: defaults?.string(forKey: "exam_widget_title") ?? "",
            deadline: seconds > 0 ? Date(timeIntervalSince1970: seconds) : nil
        )
    }
}

struct ExamCountdownWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: ExamCountdownEntry

    var body: some View {
        if let days = entry.daysLeft, days >= 0 {
            switch family {
            case .accessoryCircular:
                VStack(spacing: 0) {
                    Text("あと")
                        .font(.system(size: 10))
                    Text("\(days)")
                        .font(.system(size: 20, weight: .semibold))
                        .minimumScaleFactor(0.6)
                    Text("日")
                        .font(.system(size: 10))
                }
            case .accessoryInline:
                if days == 0 { Text("今日は本番 \(entry.title)") } else { Text("\(entry.title)まで あと \(days) 日") }
            case .accessoryRectangular:
                VStack(alignment: .leading, spacing: 2) {
                    Text(entry.title)
                        .font(.caption)
                        .lineLimit(1)
                    Group {
                        if days == 0 { Text("今日は本番") } else { Text("あと \(days) 日") }
                    }
                    .font(.headline)
                }
            default:
                VStack(alignment: .leading, spacing: 4) {
                    Text(entry.title)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(WidgetTheme.accentDeep)
                        .lineLimit(2)
                    Spacer(minLength: 0)
                    if days == 0 {
                        Text("今日は本番")
                            .font(.system(size: 24, weight: .semibold, design: .serif))
                            .foregroundStyle(WidgetTheme.ink)
                            .minimumScaleFactor(0.6)
                        Text("ここまでの毎日が味方です")
                            .font(.system(size: 11))
                            .foregroundStyle(WidgetTheme.secondary)
                    } else {
                        Text("あと")
                            .font(.system(size: 12))
                            .foregroundStyle(WidgetTheme.secondary)
                        Text("\(days) 日")
                            .font(.system(size: 34, weight: .semibold, design: .serif))
                            .foregroundStyle(WidgetTheme.ink)
                            .minimumScaleFactor(0.6)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        } else {
            VStack(alignment: .leading, spacing: 4) {
                Image(systemName: "calendar")
                Text("アプリで目標と試験日を決めてください")
                    .font(.caption)
                    .minimumScaleFactor(0.7)
            }
        }
    }
}

struct ExamCountdownWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "StudyReelExamCountdown", provider: ExamCountdownProvider()) { entry in
            ExamCountdownWidgetView(entry: entry)
                .fontDesign(.serif)
                .containerBackground(for: .widget) {
                    WidgetTheme.background
                }
        }
        .configurationDisplayName("試験まであと何日")
        .description("目標の試験日まであと何日かを、ホーム画面やロック画面に出します。")
        .supportedFamilies([.systemSmall, .accessoryRectangular, .accessoryCircular, .accessoryInline])
    }
}
