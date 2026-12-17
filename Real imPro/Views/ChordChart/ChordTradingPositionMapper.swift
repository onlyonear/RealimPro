//
//  ChordTradingPositionMapper.swift
//  RealimPro
//
//  C2c-2：Trading 中 chord 谱逐和弦高亮的纯映射 / 门控层。
//
//  职责（不含 Timer / SwiftUI / 播放器）：
//  1. 形状门：复用 C2c-1 已验收的 ChordTradingBarMapper.shapeGate 同一判定顺序，
//     不复制第二份拍号 / 导航 / 整除算术（C2c-1 视图文件保持零改动）。
//  2. 指纹门：启动 skeleton 的发声 onset 与 C2a ChordFollowTimeline 逐小节精确比对，
//     不做容差 / 最近邻吸附；不一致即保守降级为 C2c-1 小节走带 / HUD。
//  3. 坐标折算：count-in（负 slot）、多遍 repeat 折回、总长度 / 越界终态返回清空，
//     绝不依赖 ChordFollowTimeline.position 的末小节 clamp 制造“闪回第 0 小节”。
//  4. 最终和弦定位复用 ChordFollowTimeline.position(forSlot:)，不重写 token / duration 解析。
//
//  本文件可与 ChordFollowTimeline.swift、ChordChartFormatter.swift、C2C1-PURE 区一起
//  抽取到 /tmp 用 swiftc 直接编译离线 harness。
//

import Foundation

// MARK: - 门控结果

enum ChordTradingHighlightGate: Equatable {
    case ok
    /// C2a 时间轴不可用（durations 缺失 / 解析失败 / 弱起校验失败等）。
    case timelineUnavailable
    /// 内置曲首版保守关闭逐和弦高亮（TD-45-2 精确 durations / 指纹对拍完成前）。
    case builtinConservative
    case mixedMeter
    /// 谱面内部反复 / D.S. / Coda 等导航未线性物化。
    case internalNavigation
    case invalidGrid
    case countMismatch
    case slotsMismatch
    /// roadmapCount 不能被 barsPerTurn 整除（Trading 轮次时钟算术债，本批只门控）。
    case turnGridMismatch
    /// skeleton 与 timeline 某小节发声 onset 数量 / 位置不一致（精确，无容差）。
    case fingerprintMismatch(bar: Int, trading: [Int], timeline: [Int])

    var isOK: Bool {
        if case .ok = self { return true }
        return false
    }

    /// DEBUG 日志短名（关联值只在 mismatch 时由调用方附加数组，避免高频打印和弦名）。
    var logName: String {
        switch self {
        case .ok: return "ok"
        case .timelineUnavailable: return "timelineUnavailable"
        case .builtinConservative: return "builtinConservative"
        case .mixedMeter: return "mixedMeter"
        case .internalNavigation: return "internalNavigation"
        case .invalidGrid: return "invalidGrid"
        case .countMismatch: return "countMismatch"
        case .slotsMismatch: return "slotsMismatch"
        case .turnGridMismatch: return "turnGridMismatch"
        case .fingerprintMismatch: return "fingerprintMismatch"
        }
    }
}

// MARK: - 单帧决策

enum ChordTradingHighlightDecision: Equatable {
    /// 无 provider / 非 Trading 驱动：Model 不做动作（交回 C2a 分支或空转）。
    case inactive
    /// count-in（负 slot）：不高亮、不抢滚动。
    case countIn
    /// 停止 / 终态 / 越界 / 门失败 / 曲首尚无和弦：清空当前高亮。
    case clear
    /// 旧会话 token：丢弃，不写任何 UI（不清空新会话状态）。
    case discardStaleSession
    /// 命中某小节的可见和弦下标（NC 也是可见格）。
    case follow(measureID: Int, visibleChordIndex: Int?)
}

// MARK: - 会话 token 纯守卫

/// Coordinator 内部单调递增 token 与 FollowModel 当前绑定 token 的一致性判定。
/// 抽成纯函数便于离线 harness 覆盖“旧会话延迟 tick 不写新 UI”。
enum ChordTradingSessionGuard {
    static func accepts(boundToken: UInt64?, incomingToken: UInt64) -> Bool {
        boundToken == incomingToken
    }
}

/// 30Hz 轮询生死裁决（C2c-2）：
/// - chord 不可见：一律停（Trading 音频不依赖该 timer）；
/// - 非 Trading：chord 可见即运行（等价 C2b-r1 `chartVisible && !tradingActive`）；
/// - Trading 中：必须已注入 highlight provider 才运行；config/fingerprint 晚就绪时
///   先停，Pad 注入后由 setTradingHighlight 再裁决启动（终审约束 2）。
enum ChordTradingPollingPolicy {
    static func shouldRun(chartVisible: Bool,
                          tradingActive: Bool,
                          hasHighlightInput: Bool) -> Bool {
        chartVisible && (!tradingActive || hasHighlightInput)
    }
}

// MARK: - Mapper

enum ChordTradingPositionMapper {

    /// C2c-1 形状门字符串原因 -> C2c-2 强类型门（复用同一实现，避免算术漂移）。
    static func shapeGate(config: TradingTransportConfiguration,
                          shape: ChordTradingShapeInput) -> ChordTradingHighlightGate? {
        guard let reason = ChordTradingBarMapper.shapeGate(config: config, shape: shape) else {
            return nil
        }
        switch reason {
        case "internalNavigation": return .internalNavigation
        case "mixedMeter": return .mixedMeter
        case "invalidGrid": return .invalidGrid
        case "slotsMismatch": return .slotsMismatch
        case "countMismatch": return .countMismatch
        case "turnGridMismatch": return .turnGridMismatch
        default: return .invalidGrid
        }
    }

    /// 发声 onset 指纹门：timeline 侧排除 NC（NC 不参与音频发声指纹，但仍是可见高亮格），
    /// 空串本就不产生 onset；逐小节比较“小节内 slot”数组，数量与逐值精确相等。
    static func fingerprintGate(config: TradingTransportConfiguration,
                                fingerprint: TradingRoadmapFingerprint,
                                timeline: ChordFollowTimeline) -> ChordTradingHighlightGate? {
        guard fingerprint.roadmapCount == timeline.measureCount else { return .countMismatch }
        guard fingerprint.slotsPerBar == timeline.barSlots,
              config.slotsPerBar == timeline.barSlots else { return .slotsMismatch }

        var timelineByBar: [[Int]] = Array(repeating: [], count: timeline.measureCount)
        for onset in timeline.onsets where !onset.isNC {
            guard onset.measureID >= 0, onset.measureID < timeline.measureCount else { continue }
            let localSlot = onset.startSlot - onset.measureID * timeline.barSlots
            timelineByBar[onset.measureID].append(localSlot)
        }

        for bar in 0..<timeline.measureCount {
            if bar < fingerprint.bars.count,
               fingerprint.bars[bar].slotsPerBar != timeline.barSlots {
                return .slotsMismatch
            }
            let tradingSlots = bar < fingerprint.bars.count ? fingerprint.bars[bar].onsetSlots : []
            let timelineSlots = timelineByBar[bar]
            if tradingSlots != timelineSlots {
                return .fingerprintMismatch(bar: bar,
                                            trading: tradingSlots,
                                            timeline: timelineSlots)
            }
        }
        return nil
    }

    /// 总门：形状 -> 内置保守 -> timeline 可用 -> 指纹。任一不过即降级。
    static func gate(config: TradingTransportConfiguration,
                     shape: ChordTradingShapeInput,
                     fingerprint: TradingRoadmapFingerprint,
                     timeline: ChordFollowTimeline?,
                     isBuiltin: Bool) -> ChordTradingHighlightGate {
        if let shapeBlock = shapeGate(config: config, shape: shape) {
            return shapeBlock
        }
        // 内置曲即使 durations 恰好完整，也在 TD-45-2 指纹对拍通过前显式保守关闭。
        if isBuiltin { return .builtinConservative }
        guard let timeline else { return .timelineUnavailable }
        if let mismatch = fingerprintGate(config: config, fingerprint: fingerprint, timeline: timeline) {
            return mismatch
        }
        return .ok
    }

    /// 正文 slot -> 折回单遍后的 chart 全局 slot。
    /// - 负 slot（count-in）/ 非有限值：nil（调用方区分 countIn）；
    /// - globalBar 到达 `roadmapCount * repeatCount` 总长度或越界：nil（终态清空，不 clamp）；
    /// - 多遍内部：对单遍总 slot 取模折回。
    ///
    /// 与 C2c-1 `ChordTradingBarMapper.frame` 的 globalBar / totalBars / 取模算术同源；
    /// harness 有一致性对拍（C2c-2 用例 17）。
    static func foldedChartSlot(slot raw: Double,
                                config: TradingTransportConfiguration) -> Double? {
        guard raw.isFinite, raw >= 0,
              config.roadmapCount > 0, config.slotsPerBar > 0 else { return nil }

        let spb = Double(config.slotsPerBar)
        let globalBar = Int(floor(raw / spb))
        let totalBars = config.roadmapCount * max(1, config.repeatCount)
        guard globalBar < totalBars else { return nil }

        let singleLoopSlots = Double(config.roadmapCount) * spb
        return raw.truncatingRemainder(dividingBy: singleLoopSlots)
    }

    /// 由高频 transport slot 计算最终高亮决策。
    /// - Parameters:
    ///   - slot: Coordinator/session 出口；nil = 停止 / 自然结束 / teardown（不是合法 slot 0）。
    ///   - gate: 已计算的总门；非 ok 一律 `.clear`（门原因由 Model 节流日志）。
    static func decide(slot raw: Double?,
                       gate: ChordTradingHighlightGate,
                       config: TradingTransportConfiguration,
                       timeline: ChordFollowTimeline) -> ChordTradingHighlightDecision {
        guard gate.isOK else { return .clear }
        guard let raw else { return .clear }
        if raw < 0 { return .countIn }
        guard let chartSlot = foldedChartSlot(slot: raw, config: config) else { return .clear }

        guard let position = timeline.position(forSlot: chartSlot) else { return .clear }
        // 全曲开头尚无发声和弦（highlightMeasureID=nil）时不高亮；跨空段保持前一和弦
        // 由 timeline 返回的非 nil highlightMeasureID 表达，不在此另造空段规则。
        guard let measureID = position.highlightMeasureID else { return .clear }
        return .follow(measureID: measureID,
                       visibleChordIndex: position.highlightVisibleChordIndex)
    }
}

// MARK: - C2c-3a gate 日志去重策略（纯函数，可离线 harness）

/// 一次 gate 状态跨越应输出的日志事件。
enum ChordTradingGateLogEvent: Equatable {
    /// 进入一个与上次已记录不同的非 ok 门（含 mismatch 关联数组变化）。
    case blocked(ChordTradingHighlightGate)
    /// 从非 ok 门恢复到 `.ok`。
    case recovered
}

/// 事件驱动预算下的日志去重：30Hz tick 只读缓存、不重复打印；
/// 仅在 setTradingHighlight/configure 重算 gate 后由本策略判定是否落日志。
enum ChordTradingGateLogPolicy {
    /// - Parameters:
    ///   - loggedGate: 上一次已记录的“非 ok 门”；nil 表示当前没有未恢复的阻塞日志。
    ///   - current: 本次事件点重算得到的完整 gate。
    /// - Returns: 应输出的事件；nil 表示仍处于同一阻塞门或首次即为 ok，不打印。
    static func transition(loggedGate: ChordTradingHighlightGate?,
                           current: ChordTradingHighlightGate) -> ChordTradingGateLogEvent? {
        if current.isOK {
            return loggedGate != nil ? .recovered : nil
        }
        // Gate 已合成 Equatable：fingerprintMismatch 的 bar/两侧数组变化也会判定为不同，
        // 从而在首个分歧小节变化时允许再打一次；相同门不重复刷。
        guard loggedGate != current else { return nil }
        return .blocked(current)
    }
}
