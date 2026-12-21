import SwiftUI

// 3.0：ホームの「今年の Reel」。今年の何日分が1年の Reel にたまっているかを見せる
// 元旦から1年分をためて、年末に見返す楽しみにする（数えるのは、動画のある勉強の記録の日と、作ってある素材の日）
struct HomeYearReelRow: View {
    let sessions: [StudySession]
    var onOpen: () -> Void

    @State private var collectedOnDisk = 0

    private var calendar: Calendar { .current }
    // 年は数字として整形しない（地域の書式だと「2,026」になる）
    private var year: Int { calendar.component(.year, from: Date()) }

    // 今年、動画のある勉強の記録がある日（素材にまだしていない日も含む）
    private var daysWithVideo: Set<String> {
        guard let interval = calendar.dateInterval(of: .year, for: Date()) else { return [] }
        return Set(sessions
            .filter { !$0.isBreak && $0.videoFileName != nil && interval.contains($0.date) }
            .map { ReelMaterialPlan.dayKey($0.date) })
    }

    private var days: Int {
        max(daysWithVideo.count, collectedOnDisk)
    }

    // 今年が何日目か（進み具合の分母。年の途中で始めた人も、今日までのうち何日たまったかが分かるように）
    private var dayOfYear: Int {
        calendar.ordinality(of: .day, in: .year, for: Date()) ?? 1
    }

    var body: some View {
        Button(action: onOpen) {
            HStack(spacing: 12) {
                Image(systemName: "film.stack")
                    .font(.system(size: 18, weight: .light))
                    .foregroundColor(ReelTheme.accentDeep)
                    .frame(width: 36, height: 36)
                    .background(Circle().fill(ReelTheme.accentSoft))
                VStack(alignment: .leading, spacing: 5) {
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Text(L10n.format("%@年の Reel", String(year)))
                            .font(ReelTheme.sans(13, weight: .medium))
                            .foregroundColor(ReelTheme.ink)
                        Spacer(minLength: 4)
                        Text(L10n.format("%d日分", days))
                            .font(ReelTheme.sans(13, weight: .semibold))
                            .foregroundColor(ReelTheme.accentDeep)
                            .monospacedDigit()
                            .contentTransition(.numericText())
                    }
                    ProgressView(value: Double(min(days, dayOfYear)), total: Double(max(dayOfYear, 1)))
                        .tint(ReelTheme.accentDeep)
                    Text(days == 0
                         ? L10n.string("撮った日がたまって、年末に1本の Reel になります")
                         : L10n.string("撮った日がたまっています。年末に1本の Reel になります"))
                        .font(ReelTheme.sans(11))
                        .foregroundColor(ReelTheme.secondary)
                        .lineLimit(2)
                }
            }
            .padding(14)
            .background(RoundedRectangle(cornerRadius: ReelTheme.cornerRadius, style: .continuous).fill(ReelTheme.card))
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(L10n.format("%@年の Reel", String(year)))
        .accessibilityValue(L10n.format("%d日分", days))
        .task(id: sessions.count) {
            let year = year
            collectedOnDisk = await Task.detached(priority: .utility) {
                ReelMaterialStore.collectedDays(year: year)
            }.value
        }
    }
}
