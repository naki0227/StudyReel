import Foundation

// 集中と休憩のくり返し。休憩の間はタイマーを止めるので、保存する勉強時間には集中した時間だけが入る（3.1 から撮影は続けて、休憩の区間として残す）
// 既定は 25/5。どれが一番よいかは研究でも決まっていないので、長めの型も選べるようにする（docs/research/science.md）
enum PomodoroPlan: String, CaseIterable, Identifiable {
    case off
    case classic   // 25分・5分、4回ごとに15分
    case long      // 50分・10分
    case deep      // 90分・15分

    static let storageKey = "pomodoro_plan"

    var id: String { rawValue }

    var focusSeconds: Int {
        if DemoMode.shortPomodoro, self != .off { return 6 }
        switch self {
        case .off: return 0
        case .classic: return 25 * 60
        case .long: return 50 * 60
        case .deep: return 90 * 60
        }
    }

    // round は終わった集中の回数（1から）
    func breakSeconds(after round: Int) -> Int {
        if DemoMode.shortPomodoro, self != .off { return 14 }
        switch self {
        case .off: return 0
        case .classic: return round % 4 == 0 ? 15 * 60 : 5 * 60
        case .long: return 10 * 60
        case .deep: return 15 * 60
        }
    }

    var title: String {
        switch self {
        case .off: return L10n.string("休憩なし")
        case .classic: return L10n.string("25分＋5分休憩")
        case .long: return L10n.string("50分＋10分休憩")
        case .deep: return L10n.string("90分＋15分休憩")
        }
    }

    var shortTitle: String {
        switch self {
        case .off: return ""
        case .classic: return "25/5"
        case .long: return "50/10"
        case .deep: return "90/15"
        }
    }

    static var saved: PomodoroPlan {
        PomodoroPlan(rawValue: UserDefaults.standard.string(forKey: storageKey) ?? "") ?? .off
    }

    // 3.1：休憩もカメラをつけて撮るか。電池が2割より少ない（充電中は除く）か、熱いときは休ませる
    static func recordsBreak(batteryLevel: Float, isCharging: Bool, thermalState: ProcessInfo.ThermalState) -> Bool {
        let isLow = batteryLevel >= 0 && batteryLevel < 0.2 && !isCharging
        return !isLow && thermalState.rawValue < ProcessInfo.ThermalState.serious.rawValue
    }
}
