import Foundation

/// [M3-b1a] 卷帘播放头位置的无 SwiftUI 依赖解析（普通 clamp / Trading 单遍 fold / 缺源语义）。
///
/// 只做“原始 slot → 当前轴显示 slot”的纯换算，不读取播放器、不持有状态、不改变时钟。
/// Trading 折叠数学仍唯一来自 `PianoRollTradingFold`，本类型不重新实现取模规则。
enum PianoRollHeadResolver {
    /// 解析当前应显示的播放头。
    /// - Parameters:
    ///   - isTrading: 是否处于 Trading 单遍传输代际。
    ///   - rawNormal: 普通链路由播放器得到的原始 slot。
    ///   - tradingRaw: Trading 会话时钟原始 slot；`nil` 表示 clock 已停/拆除间隙。
    ///   - tradingWindow: Trading 单遍窗口长度 T；非 Trading 为 nil。
    ///   - totalSlots: 当前时间轴总 slot；<=0 时无有效轴。
    /// - Returns: 折叠/clamp 后的位置；无有效轴或 Trading 缺源时为 `nil`。
    ///   Trading 缺源返回 `nil`（而非 0），由调用方保留最后提交位，避免轮间闪回起始位。
    static func resolve(isTrading: Bool,
                        rawNormal: Double,
                        tradingRaw: Double?,
                        tradingWindow: Double?,
                        totalSlots: Int) -> Double? {
        guard totalSlots > 0 else { return nil }

        if isTrading {
            guard let raw = tradingRaw else { return nil }
            if let window = tradingWindow, window > 0 {
                return PianoRollTradingFold.runningSlot(raw: raw, window: window)
            }
            return clamp(raw, totalSlots)
        }

        return clamp(rawNormal, totalSlots)
    }

    /// slot → 小节下标；spm 非法时归 0。
    static func bar(slot: Double, slotsPerMeasure spm: Int) -> Int {
        guard spm > 0 else { return 0 }
        return Int(slot / Double(spm))
    }

    private static func clamp(_ raw: Double, _ totalSlots: Int) -> Double {
        min(max(0, raw), Double(totalSlots))
    }
}
