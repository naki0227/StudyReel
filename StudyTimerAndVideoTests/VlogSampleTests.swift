import AVFoundation
import Foundation
import Testing
@testable import StudyTimerAndVideo

// 3.0 の Vlog を実際に書き出して見るためのもの（CI の vlog-samples.yml から、VLOG_SAMPLES=1 のときだけ動く）
// デモの写真から記録ごとの動画を作り、日ごとの素材（ReelMaterials）を通して、週・月・年の Vlog を書き出す。
// 書き出した動画と、かかった時間はアプリの Documents/vlog-samples に置く（CI がシミュレータから取り出す）
@MainActor
struct VlogSampleTests {
    nonisolated static var enabled: Bool { ProcessInfo.processInfo.environment["VLOG_SAMPLES"] == "1" }

    @Test(.enabled(if: VlogSampleTests.enabled), .timeLimit(.minutes(50)))
    func writeSamples() async throws {
        let output = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("vlog-samples", isDirectory: true)
        try? FileManager.default.removeItem(at: output)
        try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
        var report: [String] = []
        let clock = ContinuousClock()
        let reportURL = output.appendingPathComponent("report.txt")
        // 途中で止まってもどこまで進んだか分かるよう、1行ずつすぐに書き足す
        func log(_ line: String) {
            report.append(line)
            print("VLOGSAMPLE \(line)")
            try? report.joined(separator: "\n").write(to: reportURL, atomically: true, encoding: .utf8)
        }

        // 記録を作る：今週は毎日、今月はほぼ毎日、今年は5日おき。1日1〜2本、教科はいろいろ
        let calendar = Calendar.current
        let now = Date()
        let subjects = ["数学", "英語", "物理", "国語"]
        var days: Set<Date> = []
        for offset in 0..<7 { days.insert(calendar.startOfDay(for: calendar.date(byAdding: .day, value: -offset, to: now)!)) }
        if let month = calendar.dateInterval(of: .month, for: now) {
            var day = month.start
            while day < now { days.insert(day); day = calendar.date(byAdding: .day, value: 2, to: day)! }
        }
        if let year = calendar.dateInterval(of: .year, for: now) {
            var day = year.start
            while day < now { days.insert(day); day = calendar.date(byAdding: .day, value: 5, to: day)! }
        }

        var sources: [ReelSource] = []
        var names: [String] = []
        let start = clock.now
        for (index, day) in days.sorted().enumerated() {
            for part in 0..<(index % 3 == 0 ? 2 : 1) {
                let name = "vlog-sample-\(UUID().uuidString).mov"
                let scenes = Array((DemoArt.scenes + DemoArt.scenes).dropFirst((index + part) % DemoArt.scenes.count).prefix(3))
                // 4日に1回は横向きで撮った記録（縦横が混ざったときの見え方を確かめる。縦の Vlog では切り抜かれる）
                let size = index % 4 == 1 ? CGSize(width: 960, height: 540) : CGSize(width: 540, height: 960)
                guard DemoArt.writeVideo(to: MediaStore.url(for: name), scenes: scenes, size: size, mosaic: true) else { continue }
                names.append(name)
                let date = calendar.date(bySettingHour: part == 0 ? 10 : 19, minute: 0, second: 0, of: day)!
                sources.append(ReelSource(
                    sessionID: UUID(),
                    date: date,
                    studySeconds: (40 + (index * 17 + part * 23) % 90) * 60,
                    subject: subjects[(index + part) % subjects.count],
                    videoFileName: name,
                    startedAt: date.addingTimeInterval(-3600),
                    endedAt: date
                ))
            }
        }
        log("記録 \(sources.count) 本（\(days.count) 日）を作った: \(clock.now - start)")
        defer {
            for name in names { MediaStore.delete(name) }
        }
        let byDay = Dictionary(grouping: sources) { ReelMaterialPlan.dayKey($0.date) }

        for week in [WeeklyVlogWeek.thisWeek, .thisMonth, .thisYear] {
            guard let tier = week.materialTier, let interval = week.interval() else { continue }
            let keys = byDay.keys.filter { key in byDay[key]!.contains { interval.contains($0.date) } }.sorted()

            // 1回目：素材を作る（裏で前もって作っていないとき）
            let buildStart = clock.now
            var materials: [ReelMaterialDay] = []
            for (index, key) in keys.enumerated() {
                let dayStart = clock.now
                if let material = await ReelMaterialStore.shared.material(tier, day: key, sources: byDay[key] ?? []) {
                    materials.append(material)
                }
                if index < 3 || index % 20 == 0 {
                    log("  \(tier.rawValue) \(key)（\(index + 1)/\(keys.count)）素材 \(clock.now - dayStart)")
                }
            }
            let buildTime = clock.now - buildStart
            log("\(week.rawValue): 素材を作った \(buildTime)")

            // 2回目：作ってある素材を読むだけ（ふだんはこちら）
            let readStart = clock.now
            for key in keys {
                _ = await ReelMaterialStore.shared.material(tier, day: key, sources: byDay[key] ?? [])
            }
            let readTime = clock.now - readStart

            var options = WeeklyVlogOptions(
                orientation: .portrait,
                bgm: .lofiStudy,
                font: .defaultFont,
                showsWatermark: true,
                headline: week.headline,
                caption: "\(week.title) \(WeeklyVlogMaker.durationText(materials.flatMap(\.items).reduce(0) { $0 + $1.studySeconds }))"
            )
            options.usesWholeClips = true
            options.labelsByMonth = tier == .year
            let clips = WeeklyVlogMaker.clips(from: materials)
            let renderStart = clock.now
            let name = week.rawValue
            // 進み具合は別スレッドから来るので、書き換える変数は持たない（10% ごとに出す）
            let url = try await WeeklyVlogMaker.make(clips: clips, options: options) { value in
                let percent = Int(value * 100)
                if percent % 10 == 0 {
                    print("VLOGSAMPLE   \(name) 書き出し \(percent)% \(clock.now - renderStart)")
                }
            }
            let renderTime = clock.now - renderStart
            let target = output.appendingPathComponent("\(week.rawValue).mp4")
            try? FileManager.default.removeItem(at: target)
            try FileManager.default.moveItem(at: url, to: target)
            let duration = try await AVURLAsset(url: target).load(.duration).seconds
            let size = (try? FileManager.default.attributesOfItem(atPath: target.path)[.size] as? Int) ?? 0
            let materialBytes = materials.flatMap { day in day.items.map { ReelMaterialStore.fileURL(tier, item: $0, day: day.day) } }
                .compactMap { try? FileManager.default.attributesOfItem(atPath: $0.path)[.size] as? Int }
                .reduce(0, +)
            log("\(week.rawValue)（\(tier.rawValue)）: \(keys.count) 日・\(clips.count) 本 → \(String(format: "%.1f", duration)) 秒の動画（\(size / 1024) KB）")
            log("  素材を作る \(buildTime) / 作ってある素材を読む \(readTime) / 書き出し \(renderTime) / 素材の合計 \(materialBytes / 1024) KB")
            #expect(duration > 1)

            // 後片付け（素材も消す）
            for key in keys { try? FileManager.default.removeItem(at: ReelMaterialStore.folder(tier, day: key)) }
        }

        log("おわり")
    }
}
