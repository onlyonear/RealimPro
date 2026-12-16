import Foundation

/// 可视化逻辑时值解析，复刻 JazzMidiPlayer.playSoloTrackWithGraces 的 mathDuration：
/// w=4 拍, h=2, q=1, 8=0.5, 16=0.25, 32=0.125；附点 d ×1.5；
/// `_t3` ×2/3、`_t5` ×4/5；否则 isTriplet ×2/3。
/// 仅用于卷帘块布局；不参与发声、swing 偏移或调度（那些仍由播放器/SwingPlanner 决定）。
enum RollDurationParser {
    static func beats(duration: String, isTriplet: Bool) -> Double {
        let parts = duration.components(separatedBy: "_t")
        let raw = parts[0]
        let tuplet = parts.count > 1 ? Int(parts[1]) ?? 0 : 0

        // 休止前缀 "r" 与附点 "d" 从音名码中剔除（附点判断仍用 raw.contains("d")）。
        let clean = raw
            .replacingOccurrences(of: "r", with: "")
            .replacingOccurrences(of: "d", with: "")

        var value: Double
        switch clean {
        case "w": value = 4.0
        case "h": value = 2.0
        case "q": value = 1.0
        case "8": value = 0.5
        case "16": value = 0.25
        case "32": value = 0.125
        default: value = 0.5
        }

        if raw.contains("d") { value *= 1.5 }

        if tuplet == 3 {
            value *= 2.0 / 3.0
        } else if tuplet == 5 {
            value *= 4.0 / 5.0
        } else if isTriplet {
            value *= 2.0 / 3.0
        }
        return value
    }
}
