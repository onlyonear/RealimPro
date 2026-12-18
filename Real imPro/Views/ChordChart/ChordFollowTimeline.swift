//
//  ChordFollowTimeline.swift
//  RealimPro
//
//  C2a（iReal 风和弦谱播放跟随）纯 Foundation 层。
//  - 不 import SwiftUI / Combine / JazzSong，输入全部为标量，可直接与
//    ChordChartFormatter.swift 一起进 /tmp 离线 harness。
//  - 时间轴口径逐字对齐 PadRootView 播放骨架：
//      * 1 四分拍 = 120 slots；barSlots = numerator * (480 / denominator)
//      * 每个原始 token（含空串、NC）都按 duration 推进累计 onset
//      * 空串不产生可见和弦；NC 是可见和弦（复用 C1 normalizedNC）
//      * 弱起前置空小节已按整小节进入播放网格，barStart = measureID * barSlots，
//        leadingPickupCount 仅用于诊断，不参与偏移
//  - 跨小节空段时“滚动小节”和“高亮和弦所在小节”分离（C2a v1.1 P1-1）。
//

import Foundation

// MARK: - 降级原因（整曲 / 整会话级；DEBUG 仅在变化时打印一次）

enum ChordFollowReason: String, Equatable {
    case builtinLibrary
    case repeatedPlayback
    case nonZeroStartMeasure
    case mixedTimeSignature
    case variableBarSlots
    case incompleteDurations
    case durationOverflow
    case timelineMismatch
    case tradingSession
    case unsupportedSource
}

// MARK: - 播放会话 descriptor（在真实播放入口 latch，tick 不读可变 UI）

struct ChordFollowDescriptor: Equatable {
    enum Source: String, Equatable {
        case generatedEnding   // 生成/ending 拼接播放（Pad ~3920）
        case normalRepeat      // makeRepeatPlayback 主播放（Pad ~4028）
        case styleReload       // 播放中换风格热重载（Pad ~4730）
        case resume            // 恢复播放（当前 resume() 不重建会话，一般沿用旧 descriptor）
        case other
    }

    var songID: UUID
    /// playWithAccompaniment 返回后同步读取的播放时钟 sessionID。
    var sessionID: UInt64
    /// 实际传入播放器的 startMeasure（clamp 后的 rollStart）。
    var startMeasure: Int
    /// 实际送入播放器的 solo 数组小节数（多遍复制后会大于单遍 chart）。
    var playedMeasureCount: Int
    var chartMeasureCount: Int
    var repeatPasses: Int
    var isTrading: Bool
    var barSlots: Int
    var source: Source
    /// [C6b] 经 Pad 构造 + Gate 交叉校验的“整曲等长线性重复”布局；nil 时走 C2a 保守多遍门。
    var loop: ChordFollowLoop? = nil
    /// [C7-r1] 单遍非 0 起播的“相对时钟→全曲网格”平移布局；与 loop 互斥，nil 维持 C2a 行为。
    var seek: ChordSeekOffset? = nil
}

// MARK: - C6b 多遍重复周期映射（纯函数）

/// 精确整曲循环布局：播放数组为同一完整 chart 网格的 `passes` 次线性复制。
struct ChordFollowLoop: Equatable {
    let passes: Int
    let loopMeasures: Int
    /// 单遍整小节网格总 slot（== timeline.totalSlots）。
    let loopSlots: Int
    /// [C6b.2] 截断首遍起点（第一遍从该小节播到结尾）；0 即 C6b 原语义。
    var startMeasure: Int = 0
    var startSlot: Int = 0
}

/// 单调累计播放 slot 在多遍周期中的相位。
enum ChordRepeatPhase: Equatable {
    /// 仍在某一遍内：passIndex 为 0-based 遍次，localSlot 为折回单遍的 slot。
    case within(passIndex: Int, localSlot: Double)
    /// 已到/超过总周期（曲终停止回调到达前的尾部超调）：clamp 在末遍尾部，不回绕到第 0 遍。
    case finished(passIndex: Int, endSlot: Double)

    var passIndex: Int {
        switch self {
        case .within(let passIndex, _), .finished(let passIndex, _):
            return passIndex
        }
    }

    /// 传给单遍 `ChordFollowTimeline.position(forSlot:)` 的 slot。
    var timelineSlot: Double {
        switch self {
        case .within(_, let localSlot):
            return localSlot
        case .finished(_, let endSlot):
            return endSlot
        }
    }
}

enum ChordRepeatMapper {

    /// Pad 侧授权构造：只有播放数组确为同一完整 chart 线性复制 N 遍、且曲式已物化时才成立。
    /// 内部反复/导航未展开（D.S./Coda/房子）时，即使小节数恰好相等也不授权。
    static func makeLoop(
        passes: Int,
        startMeasure: Int,
        source: ChordFollowDescriptor.Source,
        playedMeasureCount: Int,
        chartMeasureCount: Int,
        barSlots: Int,
        repeatsNotExpanded: Bool,
        navigationNotExpanded: Bool,
        // [C6b.2] 仅 startMeasure > 0（截断首遍）时强制要求的真实播放证据；
        // k=0 的已验收 C6b 路径保持原授权条件，不额外收紧。
        playbackGridAligned: Bool? = nil,
        prefixStartSlot: Int? = nil,
        originalMappingLinear: Bool? = nil
    ) -> ChordFollowLoop? {
        guard source == .normalRepeat,
              passes >= 2,
              chartMeasureCount > 0,
              barSlots > 0,
              startMeasure >= 0,
              startMeasure < chartMeasureCount,
              playedMeasureCount == passes * chartMeasureCount,
              !repeatsNotExpanded,
              !navigationNotExpanded else {
            return nil
        }
        if startMeasure > 0 {
            // 非 0 起播多遍：等长播放网格 + 起点前缀累计 slots + Original 线性映射，
            // 任一缺失/不符都不授权，避免按错误偏移高亮。
            guard playbackGridAligned == true,
                  prefixStartSlot == startMeasure * barSlots,
                  originalMappingLinear == true else {
                return nil
            }
        }
        return ChordFollowLoop(
            passes: passes,
            loopMeasures: chartMeasureCount,
            loopSlots: chartMeasureCount * barSlots,
            startMeasure: startMeasure,
            startSlot: startMeasure * barSlots)
    }

    /// Gate 侧交叉校验：不信任单一来源，descriptor.loop 必须与会话入参、已构建 timeline 完全一致。
    static func isValidLoop(
        _ loop: ChordFollowLoop?,
        descriptor d: ChordFollowDescriptor,
        timeline: ChordFollowTimeline
    ) -> Bool {
        guard let loop else { return false }
        return loop.passes >= 2
            && loop.passes == d.repeatPasses
            && d.source == .normalRepeat
            && loop.startMeasure == d.startMeasure
            && loop.startMeasure >= 0
            && loop.startMeasure < loop.loopMeasures
            && loop.startSlot == d.startMeasure * d.barSlots
            && loop.startSlot == d.startMeasure * timeline.barSlots
            && loop.loopMeasures == d.chartMeasureCount
            && loop.loopMeasures == timeline.measureCount
            && loop.loopSlots == timeline.totalSlots
            && d.playedMeasureCount == loop.passes * loop.loopMeasures
            && d.barSlots == timeline.barSlots
    }

    /// 把播放器单调累计的全局 slot 折叠为多遍相位。
    /// - 精确落在遍边界 `k*loopSlots`（k<N）时返回第 k 遍 local=0；
    /// - `globalSlot >= N*loopSlots`（含 `N*loopSlots` 与 `+ε`）返回 `.finished` 末遍尾部，不回绕。
    static func phase(globalSlot rawSlot: Double,
                      loopSlots: Int,
                      passes: Int) -> ChordRepeatPhase {
        let passCount = max(1, passes)
        let period = max(1, loopSlots)
        let totalSlots = Double(passCount * period)
        let slot = max(0.0, rawSlot.isFinite ? rawSlot : 0.0)

        if slot >= totalSlots {
            return .finished(passIndex: passCount - 1, endSlot: Double(period))
        }
        let passIndex = min(passCount - 1, Int(slot / Double(period)))
        let localSlot = slot.truncatingRemainder(dividingBy: Double(period))
        return .within(passIndex: passIndex, localSlot: localSlot)
    }

    /// 遍次显式递增即“回顶”，本次滚动应禁用动画；首帧（previous=nil）由首次定位通道处理。
    static func isPassWrap(previousPass: Int?, currentPass: Int) -> Bool {
        guard let previousPass else { return false }
        return currentPass > previousPass
    }

    /// [C6b.2] 非 0 起播：把播放器相对起播点的单调 slot 平移到 N 份复制网格。
    /// 不在此按单遍 totalSlots 截断；末遍超调由 `phase` 的 `.finished` 分支 clamp 到末遍尾部。
    static func globalSlot(relativeSlot rawSlot: Double, startSlot: Int) -> Double {
        let r = max(0.0, rawSlot.isFinite ? rawSlot : 0.0)
        return Double(max(0, startSlot)) + r
    }
}

// MARK: - C7 非 0 起播 / 点谱 seek 偏移映射（纯函数）

/// 单遍线性“从 startMeasure 起播”的时钟平移布局。
/// 播放器会话 slot 从起播点相对 0 累计（buildChordSegments/旋律 Task 均以 startIndex 后 j=0 起），
/// 查询全曲 chord timeline 前需加 `startSlot = startMeasure * barSlots`。
struct ChordSeekOffset: Equatable {
    let startMeasure: Int
    let startSlot: Int
    /// 播放器本次实际剩余小节数（chartMeasureCount - startMeasure）。
    let remainingMeasures: Int
}

enum ChordSeekMapper {

    /// Pad 侧授权。网格证据（每小节等长、起点前缀 slots 和）与 Original 映射线性由调用方计算，
    /// 本层不依赖 JazzSong/GeneratedMeasure，保持纯 Foundation 可进离线 harness。
    static func makeOffset(
        startMeasure: Int,
        source: ChordFollowDescriptor.Source,
        passes: Int,
        playedMeasureCount: Int,
        chartMeasureCount: Int,
        barSlots: Int,
        playbackGridAligned: Bool,
        prefixStartSlot: Int,
        originalMappingLinear: Bool,
        repeatsNotExpanded: Bool,
        navigationNotExpanded: Bool
    ) -> ChordSeekOffset? {
        guard source == .normalRepeat,
              passes == 1,
              chartMeasureCount > 0,
              barSlots > 0,
              startMeasure > 0,
              startMeasure < chartMeasureCount,
              playedMeasureCount == chartMeasureCount,
              playbackGridAligned,
              prefixStartSlot == startMeasure * barSlots,
              originalMappingLinear,
              !repeatsNotExpanded,
              !navigationNotExpanded else {
            return nil
        }
        return ChordSeekOffset(
            startMeasure: startMeasure,
            startSlot: startMeasure * barSlots,
            remainingMeasures: chartMeasureCount - startMeasure)
    }

    /// Gate 侧交叉校验：descriptor.seek 必须与会话入参、已构建 timeline 数值一致。
    static func isValidOffset(
        _ offset: ChordSeekOffset?,
        descriptor d: ChordFollowDescriptor,
        timeline: ChordFollowTimeline
    ) -> Bool {
        guard let offset else { return false }
        return d.source == .normalRepeat
            && d.repeatPasses == 1
            && d.startMeasure > 0
            && offset.startMeasure == d.startMeasure
            && offset.startSlot == d.startMeasure * d.barSlots
            && offset.startSlot == d.startMeasure * timeline.barSlots
            && offset.remainingMeasures == d.chartMeasureCount - d.startMeasure
            && d.playedMeasureCount == d.chartMeasureCount
            && d.chartMeasureCount == timeline.measureCount
            && d.barSlots == timeline.barSlots
            && offset.startSlot >= 0
            && offset.startSlot < timeline.totalSlots
    }

    /// 播放器相对 slot → 全曲网格 slot；尾部超调 clamp 到 totalSlots，不回绕到曲首。
    static func absoluteSlot(relativeSlot rawSlot: Double,
                             startSlot: Int,
                             totalSlots: Int) -> Double {
        let r = max(0.0, rawSlot.isFinite ? rawSlot : 0.0)
        let base = Double(max(0, startSlot))
        let total = Double(max(0, totalSlots))
        guard total > 0 else { return base + r }
        return min(total, base + r)
    }
}

// MARK: - 相位（仅诊断 / harness；不直接驱动高亮 UI）

enum ChordFollowPhase: String, Equatable {
    case beforeFirstChord
    case chordSustain
    case explicitEmptyGap
    case trailingPadding
}

// MARK: - 定位结果（滚动身份与高亮身份分离）

struct ChordFollowPosition: Equatable {
    /// 当前播放 slot 所在小节，只用于自动滚动。
    var scrollMeasureID: Int
    /// 最后一个可见和弦 onset 所在小节；全曲开头尚无和弦时为 nil。
    var highlightMeasureID: Int?
    /// 该和弦在 highlightMeasureID 对应 chart 小节 chords 内的下标。
    var highlightVisibleChordIndex: Int?
    var phase: ChordFollowPhase
}

// MARK: - 时间轴

struct ChordFollowTimeline: Equatable {

    struct Onset: Equatable {
        let measureID: Int
        let visibleIndex: Int
        let rawIndex: Int
        let startSlot: Int
        let isNC: Bool
    }

    /// 单个原始 token（含空串）的连续区间，用于判定空串相位。
    struct TokenSpan: Equatable {
        let measureID: Int
        let rawIndex: Int
        let startSlot: Int   // 全局
        let endSlot: Int     // 全局
        let isEmpty: Bool
        let isNC: Bool
        let visibleIndex: Int?
    }

    let barSlots: Int
    let totalSlots: Int
    let measureCount: Int
    let pickupCount: Int
    let onsets: [Onset]
    let spans: [TokenSpan]
    /// 每小节按显式 duration 累计出的 slots（可能小于 barSlots，尾部补休止）。
    let durationSums: [Int]

    /// 由拍号字符串计算每小节 slots；分母必须整除 480，否则 nil。
    static func slotsPerMeasure(timeSignature: String) -> Int? {
        let parts = timeSignature.split(separator: "/")
        guard parts.count == 2,
              let n = Int(parts[0]), let d = Int(parts[1]),
              n > 0, d > 0, 480 % d == 0 else { return nil }
        return n * (480 / d)
    }

    /// slot -> 谱面位置。slot 越界时安全 clamp，不返回数组外下标。
    func position(forSlot rawSlot: Double) -> ChordFollowPosition? {
        guard measureCount > 0, barSlots > 0 else { return nil }
        let slot = max(0.0, rawSlot.isFinite ? rawSlot : 0.0)

        let m = min(Int(slot / Double(barSlots)), measureCount - 1)
        let measureStart = m * barSlots
        let local = slot - Double(measureStart)

        // 最后一个 startSlot <= slot 的可见 onset（二分）。
        var highlight: Onset?
        var lo = 0, hi = onsets.count - 1
        while lo <= hi {
            let mid = (lo + hi) / 2
            if Double(onsets[mid].startSlot) <= slot {
                highlight = onsets[mid]
                lo = mid + 1
            } else {
                hi = mid - 1
            }
        }

        let phase: ChordFollowPhase
        if highlight == nil {
            phase = .beforeFirstChord
        } else if let span = spans(inMeasure: m, localSlot: local) {
            if span.isEmpty {
                phase = .explicitEmptyGap
            } else {
                phase = .chordSustain
            }
        } else {
            // 未命中任何 token 区间：落在小节 duration 不足后由播放器补休止的尾部。
            let sum = m < durationSums.count ? durationSums[m] : barSlots
            phase = local >= Double(sum) ? .trailingPadding : .chordSustain
        }

        return ChordFollowPosition(
            scrollMeasureID: m,
            highlightMeasureID: highlight?.measureID,
            highlightVisibleChordIndex: highlight?.visibleIndex,
            phase: phase
        )
    }

    private func spans(inMeasure measureID: Int, localSlot: Double) -> TokenSpan? {
        // spans 按小节/原始顺序连续；用局部起点比较。每小节 token 数很少，线性即可。
        for span in spans where span.measureID == measureID {
            let localStart = span.startSlot - measureID * barSlots
            let localEnd = span.endSlot - measureID * barSlots
            if localSlot >= Double(localStart) && localSlot < Double(localEnd) {
                return span
            }
        }
        return nil
    }
}

// MARK: - 构建结果

enum ChordFollowBuildResult: Equatable {
    case success(ChordFollowTimeline)
    case unavailable(ChordFollowReason, String?)

    var timeline: ChordFollowTimeline? {
        if case .success(let t) = self { return t }
        return nil
    }
    var reason: ChordFollowReason? {
        if case .unavailable(let r, _) = self { return r }
        return nil
    }
}

enum ChordFollowTimelineBuilder {

    /// - Parameters:
    ///   - measures: 原始 token（含空串/NC），与 selectedSong.measures 相同。
    ///   - durations: 与 measures 逐小节、逐 token 对应的四分拍值。
    ///   - timeSignature: 如 "4/4"、"6/8"。
    ///   - pickupCount: leadingPickupCount，仅诊断记录，不参与偏移。
    ///   - chartVisibleCounts: C1 展示模型每小节可见和弦数（过滤空串、保留 NC）。
    ///   - chartNCSequences: C1 展示模型每小节可见项的 NC 标志序列。
    static func build(
        measures: [[String]],
        durations: [[Double]],
        timeSignature: String,
        pickupCount: Int,
        chartVisibleCounts: [Int]?,
        chartNCSequences: [[Bool]]?,
        // [C6a-r1] 仅 Classic 播放对齐开启：允许与后一个和弦同起点的 0 时长段。
        // 默认 false 保持 C2a 严格契约（导入曲/Jazz/Trading 行为不变）。
        allowsZeroDurationSegments: Bool = false
    ) -> ChordFollowBuildResult {

        guard let barSlots = ChordFollowTimeline.slotsPerMeasure(timeSignature: timeSignature) else {
            return .unavailable(.mixedTimeSignature, "bad timeSignature=\(timeSignature)")
        }

        let measureCount = measures.count
        guard measureCount > 0 else {
            return .unavailable(.incompleteDurations, "empty measures")
        }
        guard durations.count == measureCount else {
            return .unavailable(.incompleteDurations,
                                "duration measure count \(durations.count) != \(measureCount)")
        }

        var onsets: [ChordFollowTimeline.Onset] = []
        var spans: [ChordFollowTimeline.TokenSpan] = []
        var durationSums: [Int] = []

        for m in 0..<measureCount {
            let row = measures[m]
            let ds = durations[m]
            guard ds.count == row.count else {
                return .unavailable(.incompleteDurations,
                                    "measure \(m): duration count \(ds.count) != token count \(row.count)")
            }

            var acc = 0
            var visibleIndex = 0
            var ncSequence: [Bool] = []

            for (ci, token) in row.enumerated() {
                let startLocal = acc
                let d = ds[ci]
                // 负数/非有限值在任何模式下都拒绝：负数意味着 startSlot 倒退，
                // 会破坏 onset 单调与“最后一个 <= slot”二分前提（Classic 实测无此数据）。
                guard d.isFinite, d >= 0 else {
                    return .unavailable(.incompleteDurations,
                                        "measure \(m) token \(ci): bad duration \(d)")
                }
                // [C6a-r1] 严格模式要求 >0；Classic 对齐模式允许同起点产生的 0 时长段，
                // 其 tokenSlots=0、acc 不推进，onset/span 仍保留以维持 count/NC 身份。
                if d == 0 && !allowsZeroDurationSegments {
                    return .unavailable(.incompleteDurations,
                                        "measure \(m) token \(ci): zero duration \(d)")
                }
                let tokenSlots = Int(d * 120.0)   // 截断，与播放器一致
                acc += tokenSlots

                let trimmed = token.trimmingCharacters(in: .whitespacesAndNewlines)
                let isEmpty = trimmed.isEmpty
                let isNC = ChordChartFormatter.isNoChord(token)
                let globalStart = m * barSlots + startLocal
                let globalEnd = m * barSlots + acc

                var visibleIdx: Int?
                if !isEmpty {
                    visibleIdx = visibleIndex
                    onsets.append(.init(measureID: m,
                                        visibleIndex: visibleIndex,
                                        rawIndex: ci,
                                        startSlot: globalStart,
                                        isNC: isNC))
                    ncSequence.append(isNC)
                    visibleIndex += 1
                }
                spans.append(.init(measureID: m,
                                   rawIndex: ci,
                                   startSlot: globalStart,
                                   endSlot: globalEnd,
                                   isEmpty: isEmpty,
                                   isNC: isNC,
                                   visibleIndex: visibleIdx))
            }

            // 累计明显超出小节网格：播放器 min(...) 截断会使后续 onset 越界，不猜。
            let roundingTolerance = max(8, row.count)
            if acc > barSlots + roundingTolerance {
                return .unavailable(.durationOverflow,
                                    "measure \(m): accumulated \(acc) > bar \(barSlots) + \(roundingTolerance)")
            }
            durationSums.append(acc)

            if let counts = chartVisibleCounts, m < counts.count, counts[m] != visibleIndex {
                return .unavailable(.timelineMismatch,
                                    "measure \(m): visible count timeline=\(visibleIndex) chart=\(counts[m])")
            }
            if let ncSeqs = chartNCSequences, m < ncSeqs.count, ncSeqs[m] != ncSequence {
                return .unavailable(.timelineMismatch,
                                    "measure \(m): NC sequence mismatch timeline=\(ncSequence) chart=\(ncSeqs[m])")
            }
        }

        let timeline = ChordFollowTimeline(
            barSlots: barSlots,
            totalSlots: measureCount * barSlots,
            measureCount: measureCount,
            pickupCount: pickupCount,
            onsets: onsets,
            spans: spans,
            durationSums: durationSums
        )
        return .success(timeline)
    }
}

// MARK: - 会话门（纯函数；descriptor latch 后不再受 UI 状态变化影响）

enum ChordFollowGate {

    static func blockReason(
        isBuiltin: Bool,
        hasMixedTimeSignature: Bool,
        build: ChordFollowBuildResult,
        descriptor: ChordFollowDescriptor?,
        // [C6a-r1] 默认 false：未显式完成时间轴对齐授权的内置曲维持 C2a 降级。
        allowBuiltinLibraryFollow: Bool = false
    ) -> ChordFollowReason? {

        if isBuiltin && !allowBuiltinLibraryFollow { return .builtinLibrary }
        if hasMixedTimeSignature { return .mixedTimeSignature }
        if let reason = build.reason { return reason }

        guard let timeline = build.timeline else { return .timelineMismatch }
        guard let d = descriptor else { return nil }   // 尚无播放会话：静默不跟随

        if d.isTrading { return .tradingSession }

        // [C6b] 仅当 loop 与会话/timeline 精确一致时，才把“物理复制多遍 + 播放数大于谱面”
        // 视为可周期折叠；无效/不支持的多遍布局继续走下面的 C2a 保守门。
        let loopValid = ChordRepeatMapper.isValidLoop(d.loop, descriptor: d, timeline: timeline)
        // [C7-r1] 单遍非 0 起播：仅当偏移布局通过交叉校验时放行，否则维持 C2a 保守门。
        let seekValid = ChordSeekMapper.isValidOffset(d.seek, descriptor: d, timeline: timeline)

        // [C6b.2] 多遍非 0 起播由“带起始相位的有效 loop”承载，loopValid 时不再按 nonZero 拦截。
        if d.startMeasure != 0 && !seekValid && !loopValid { return .nonZeroStartMeasure }

        if d.repeatPasses > 1 && !loopValid { return .repeatedPlayback }
        if d.playedMeasureCount != d.chartMeasureCount && !loopValid {
            return d.playedMeasureCount > d.chartMeasureCount
                ? .repeatedPlayback
                : .timelineMismatch
        }
        if d.barSlots != timeline.barSlots { return .variableBarSlots }
        return nil
    }
}

// MARK: - 时钟 tick 决策（纯函数，便于 harness 覆盖暂停/停止/旧会话）

enum ChordFollowTickDecision: Equatable {
    case discardStaleSession
    case paused
    case inactive
    case stopped
    case follow(ChordFollowPosition)
}

enum ChordFollowClock {

    /// - Parameters:
    ///   - boundSessionID: descriptor 绑定的播放会话。
    ///   - currentSessionID: 时钟快照当前会话。
    ///   - isPlaying / isPaused: Pad 传输态（最终 false/false = 停止或曲终）。
    static func decide(
        slot: Double,
        hasAnchor: Bool,
        clockPaused: Bool,
        boundSessionID: UInt64,
        currentSessionID: UInt64,
        isPlaying: Bool,
        isPaused: Bool,
        timeline: ChordFollowTimeline
    ) -> ChordFollowTickDecision {

        if currentSessionID != boundSessionID { return .discardStaleSession }
        if isPaused || clockPaused { return .paused }
        if !isPlaying && !isPaused { return .stopped }
        guard hasAnchor else { return .inactive }
        guard let position = timeline.position(forSlot: slot) else { return .inactive }
        return .follow(position)
    }
}
