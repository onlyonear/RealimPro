import Foundation

// MARK: - MET-1a 节拍器拍号网格（纯函数，无 UIKit/SwiftUI/播放器依赖，可离线 harness）

/// 全局单一拍号网格。弱起 / 混合拍 / 逐小节变拍不在 MET-1a 范围（TD-42-2）。
struct MetronomeMeter: Equatable {
    /// 每小节拍数（6/8 => 6）。
    let beatsPerBar: Int
    /// 拍分母（6/8 => 8）。
    let beatUnit: Int

    /// 四分音符 BPM 下，每一拍的秒数。
    ///
    /// 6/8 一期按 6 个八分拍：八分间隔 = 60/bpm × (4/8) = 30/bpm。
    func beatIntervalSeconds(bpm: Int) -> Double {
        let clamped = min(240, max(40, bpm))
        return 60.0 / Double(clamped) * (4.0 / Double(beatUnit))
    }

    /// MET-1b：每次点击对应的播放 slot 间隔。1 个四分拍 = 120 slots；
    /// 分母为 8 时按八分拍点击（6/8、12/8 => 60），与播放时钟同源、与 BPM 无关。
    var slotsPerClick: Double {
        120.0 * 4.0 / Double(beatUnit)
    }

    static let fourFour = MetronomeMeter(beatsPerBar: 4, beatUnit: 4)

    /// 解析拍号文本。主路径接受 `"4/4"` 形式；两位无斜杠 `"44"/"34"/"68"` 仅防御性兜底。
    ///
    /// 注意：`"128"` 等三位原始 iReal 串不在此猜测（标准歌单进入 `JazzSong.timeSignature`
    /// 前已格式化为 `"12/8"`）。无法识别时回退 4/4；调用方可通过
    /// ``parseWithInvalidRaw(_:)`` 区分“显式 4/4 / 空值默认”和“有原文但非法的回退”。
    static func parse(_ text: String?) -> MetronomeMeter {
        parseWithInvalidRaw(text).meter
    }

    /// - Returns: `meter` 为可用网格；`invalidRaw` 仅在原文非空但无法解析时返回（供 DEBUG 记录）。
    ///   `nil`/空串视为“未提供拍号”，静默使用 4/4，不算非法回退。
    static func parseWithInvalidRaw(_ text: String?) -> (meter: MetronomeMeter, invalidRaw: String?) {
        guard let raw = text?.trimmingCharacters(in: .whitespacesAndNewlines),
              !raw.isEmpty else {
            return (.fourFour, nil)
        }

        if let slash = parseSlash(raw) {
            return (slash, nil)
        }
        if let compact = parseTwoDigitCompact(raw) {
            return (compact, nil)
        }
        return (.fourFour, raw)
    }

    private static func parseSlash(_ raw: String) -> MetronomeMeter? {
        let parts = raw.split(separator: "/").compactMap { Int($0) }
        guard parts.count == 2,
              (1...16).contains(parts[0]),
              (1...16).contains(parts[1]) else {
            return nil
        }
        return MetronomeMeter(beatsPerBar: parts[0], beatUnit: parts[1])
    }

    /// 两位原始形态：首字符分子（1...9），末字符分母（4 或 8）。
    private static func parseTwoDigitCompact(_ raw: String) -> MetronomeMeter? {
        guard raw.count == 2,
              let first = raw.first?.wholeNumberValue,
              let last = raw.last?.wholeNumberValue,
              (1...16).contains(first),
              (4...8).contains(last) else {
            return nil
        }
        return MetronomeMeter(beatsPerBar: first, beatUnit: last)
    }
}
