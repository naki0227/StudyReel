import Foundation

// 3.0：期間ごとの Vlog の長さと、日への配り方
// - 長さを決めておいて（おまかせのとき：週 20秒、月 30秒、年 45秒。最初は 30・60・90 秒にしたが、見るとテンポが悪く長く感じたので縮めた）、撮った日数で割る。1日しかなければ、その日だけで全部
// - 1日あたりが短くなりすぎると速すぎて何をしているか分からないので、1日の最低の長さ（月 1秒、年 0.5秒）を決める。
//   それより短くなるときは、勉強時間の長い日を選ぶ（月ごとに、撮った日数の割合で枠を配って偏らないように）
// - 素材のコマが足りないとき（日が少ないうち）は、アプリに残っている元の動画から作る。元の動画がなければ素材をゆっくり見せる
struct ReelLengthPolicy: Equatable {
    // おまかせのときの長さ（タイトル込み、秒）
    let target: Double
    // 1日の最低の長さ（秒）。nil なら決めない
    let minPerDay: Double?

    static func of(_ tier: ReelTier) -> ReelLengthPolicy {
        switch tier {
        case .week: return ReelLengthPolicy(target: 20, minPerDay: nil)
        case .month: return ReelLengthPolicy(target: 30, minPerDay: 1)
        case .year: return ReelLengthPolicy(target: 45, minPerDay: 0.5)
        }
    }
}

// 1日ぶんの材料
struct ReelDay {
    let day: String
    let studySeconds: Int
    // 作ってある素材（日ごとに続いたコマ）
    let materialClips: [WeeklyVlogClip]
    let materialFrames: Int
    // アプリに残っている元の動画（休憩は除く）
    let originalClips: [WeeklyVlogClip]
}

enum ReelPlanner {
    static let frameRate = 30.0

    // 1日の最低の長さを守れるだけの日を選ぶ（日付の順で返す）
    static func selectDays(_ days: [ReelDay], available: Double, minPerDay: Double?) -> [ReelDay] {
        guard let minPerDay, minPerDay > 0, !days.isEmpty else { return days }
        let capacity = max(1, Int((available / minPerDay).rounded(.down)))
        guard days.count > capacity else { return days }
        let byMonth = Dictionary(grouping: days) { String($0.day.prefix(7)) }
        let months = byMonth.keys.sorted()
        let quotas = ReelMaterialPlan.allocate(frames: capacity, weights: months.map { byMonth[$0]?.count ?? 0 })
        var picked: [ReelDay] = []
        for (month, quota) in zip(months, quotas) where quota > 0 {
            let ranked = (byMonth[month] ?? []).sorted {
                $0.studySeconds != $1.studySeconds ? $0.studySeconds > $1.studySeconds : $0.day < $1.day
            }
            picked += ranked.prefix(quota)
        }
        return picked.sorted { $0.day < $1.day }
    }

    // クリップと、それぞれに使う秒数
    static func plan(days: [ReelDay], length: Double, minPerDay: Double?) -> (clips: [WeeklyVlogClip], seconds: [Double]) {
        let available = max(1, length - WeeklyVlogMaker.titleSeconds)
        let usable = days.filter { !$0.materialClips.isEmpty || !$0.originalClips.isEmpty }
        let picked = selectDays(usable.sorted { $0.day < $1.day }, available: available, minPerDay: minPerDay)
        guard !picked.isEmpty else { return ([], []) }
        let perDay = available / Double(picked.count)
        let neededFrames = perDay * frameRate

        var clips: [WeeklyVlogClip] = []
        var seconds: [Double] = []
        for day in picked {
            // 素材のコマが要る数の半分に届かないなら、元の動画から（素材を2倍より遅く見せない）
            let useOriginals = !day.originalClips.isEmpty
                && (day.materialClips.isEmpty || Double(day.materialFrames) < neededFrames * 0.5)
            var source = useOriginals ? day.originalClips : day.materialClips
            // 1日が短いとき（1.5秒未満）は、その日でいちばん長い記録だけにする（1日の中でも場面が切り替わると速すぎるので）
            if perDay < 1.5, let longest = source.max(by: { $0.studySeconds < $1.studySeconds }) {
                source = [longest]
            }
            let weights = source.map { Double(max($0.studySeconds, 60)) }
            let sum = weights.reduce(0, +)
            for (clip, weight) in zip(source, weights) {
                clips.append(clip)
                seconds.append(perDay * weight / sum)
            }
        }
        return (clips, seconds)
    }
}
