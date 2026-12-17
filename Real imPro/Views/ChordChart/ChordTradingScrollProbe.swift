//
//  ChordTradingScrollProbe.swift
//  RealimPro
//
//  C2c-3b-S1.0 临时只读取证探针（DEBUG）。
//
//  目的：在不改变任何走带/滚动/高亮行为的前提下，量化换行窗口的触发时序：
//  bar/row 翻转、目标小节几何是否缺失及等待、avatar onAppear/onChange 来源、
//  scrollTo 去重/提交、TimelineView 帧间隔、preference 回调、Trading 高亮写入。
//
//  设计：
//  - ChordTradingTriggerTiming / ChordTradingFrameCounters 为纯 Foundation 逻辑，
//    可在 /tmp 用 swiftc 直接离线测试，不依赖 SwiftUI/UIKit。
//  - ChordTradingProbe 门面仅 DEBUG 输出；Release 下所有方法为空（参数不产生开销），
//    定稿后整文件与调用点一并移除（见 C2c-3b 方案 §8）。
//  - 只输出小节/行/槽位数字与计数，不打印和弦名。
//

import Foundation

// MARK: - 触发时序纯状态机

enum ChordTradingTriggerEvent: Equatable {
    /// 全局单调 bar（含多遍 repeat）推进；physicalBar 为取模后的谱面小节。
    case barChanged(globalBar: Int, physicalBar: Int, row: Int, barFraction: Double)
    /// 视觉行变化（含多遍折回时末行 -> 第 0 行）。
    case rowAdvanced(row: Int, physicalBar: Int)
    /// 目标小节几何尚未由 Preference 回传（LazyVGrid 可能未实例化/未布局）。
    case targetMissing(physicalBar: Int)
    /// 目标几何在 missingWaitMs 后到达。
    case targetResolved(physicalBar: Int, waitMs: Double)
    /// 会话首次得到可定位小节（count-in 也允许首次定位第 0 小节）。
    case initialPosition(physicalBar: Int, isCountIn: Bool)
}

/// 输入每帧走带观测，输出状态跨越事件；不读取墙钟以外的任何播放状态，时间由调用方注入。
struct ChordTradingTriggerTiming: Equatable {
    private(set) var lastGlobalBar: Int?
    private(set) var lastRow: Int?
    private(set) var didInitialPosition = false
    private(set) var pendingMissingBar: Int?
    private(set) var missingSinceMs: Double?

    init() {}

    /// - Parameters:
    ///   - timeMs: 单调时间（毫秒），由调用方用同一时钟注入。
    ///   - globalBar: `ChordTradingFrame.globalBar`（多遍单调）；nil=停止/终态/不可定位。
    ///   - physicalBar: 取模后的谱面小节 `chartBar`。
    ///   - row: 视觉行（physicalBar / columns）。
    ///   - barFraction: 小节内进度 [0,1]。
    ///   - isCountIn: 是否 count-in 负 slot 阶段。
    ///   - hasTargetRect: 该 physicalBar 的几何当前是否已在 frames 字典中。
    mutating func ingest(timeMs: Double,
                         globalBar: Int?,
                         physicalBar: Int?,
                         row: Int?,
                         barFraction: Double,
                         isCountIn: Bool,
                         hasTargetRect: Bool) -> [ChordTradingTriggerEvent] {
        var events: [ChordTradingTriggerEvent] = []

        guard let bar = physicalBar, let row = row else {
            // 停止/终态/形状降级：不产生定位或 missing 事件；丢弃未决 missing 计时。
            pendingMissingBar = nil
            missingSinceMs = nil
            return events
        }

        if !didInitialPosition {
            didInitialPosition = true
            events.append(.initialPosition(physicalBar: bar, isCountIn: isCountIn))
        }

        if let g = globalBar, g != lastGlobalBar {
            events.append(.barChanged(globalBar: g,
                                      physicalBar: bar,
                                      row: row,
                                      barFraction: barFraction))
            if let prevRow = lastRow, prevRow != row {
                events.append(.rowAdvanced(row: row, physicalBar: bar))
            }
        }
        lastGlobalBar = globalBar
        lastRow = row

        // 几何缺失/到达计时（同一 bar 内 false->true 才计等待）。
        if hasTargetRect {
            if let missingBar = pendingMissingBar, missingBar == bar, let since = missingSinceMs {
                events.append(.targetResolved(physicalBar: bar, waitMs: max(0, timeMs - since)))
            }
            pendingMissingBar = nil
            missingSinceMs = nil
        } else {
            if pendingMissingBar != bar {
                // 新进入缺失（换 bar 或首次）。
                if pendingMissingBar != nil {
                    // 上一个 bar 始终未等到几何：丢弃旧计时，不伪造 resolved。
                }
                pendingMissingBar = bar
                missingSinceMs = timeMs
                events.append(.targetMissing(physicalBar: bar))
            }
        }

        return events
    }

    /// 切歌/会话清理时复位（不产生事件）。
    mutating func reset() {
        self = ChordTradingTriggerTiming()
    }
}

// MARK: - 每秒聚合计数

struct ChordTradingFrameCounters: Equatable {
    var frames = 0
    var maxFrameDtMs = 0.0
    /// 帧间隔 > 20ms（约低于 60fps 预算的明显抖动）。
    var slowFrames20Ms = 0
    /// 帧间隔 > 33ms（约 ≤30fps 的可见卡顿）。
    var slowFrames33Ms = 0

    var preferenceCallbacks = 0
    var preferenceMeasureTotal = 0
    var preferenceMeasureMax = 0

    var highlightWrites = 0
    var highlightMeasureChanges = 0
    var highlightChordChanges = 0
    var highlightClears = 0

    var scrollCommits = 0
    var scrollDedups = 0
    var scrollRejected = 0

    var missingCount = 0
    var resolvedCount = 0
    var missingWaitTotalMs = 0.0
    var missingWaitMaxMs = 0.0

    init() {}

    mutating func addFrame(dtMs: Double) {
        frames += 1
        guard dtMs.isFinite, dtMs >= 0 else { return }
        // 首帧/后台恢复可能出现巨大间隔，计入 max 但不代表走带卡顿；仍如实记录。
        if dtMs > maxFrameDtMs { maxFrameDtMs = dtMs }
        if dtMs > 20 { slowFrames20Ms += 1 }
        if dtMs > 33 { slowFrames33Ms += 1 }
    }

    mutating func addPreference(measureCount: Int) {
        preferenceCallbacks += 1
        preferenceMeasureTotal += measureCount
        if measureCount > preferenceMeasureMax { preferenceMeasureMax = measureCount }
    }

    mutating func addHighlightWrite(measureChanged: Bool, chordChanged: Bool) {
        if measureChanged { highlightMeasureChanges += 1 }
        if chordChanged { highlightChordChanges += 1 }
        if measureChanged || chordChanged { highlightWrites += 1 }
    }

    mutating func addHighlightClear() { highlightClears += 1 }

    enum ScrollOutcome: String {
        case commit, dedup, rejected
    }

    mutating func addScroll(_ outcome: ScrollOutcome) {
        switch outcome {
        case .commit: scrollCommits += 1
        case .dedup: scrollDedups += 1
        case .rejected: scrollRejected += 1
        }
    }

    mutating func addMissing() { missingCount += 1 }

    mutating func addResolved(waitMs: Double) {
        resolvedCount += 1
        missingWaitTotalMs += waitMs
        if waitMs > missingWaitMaxMs { missingWaitMaxMs = waitMs }
    }

    /// 一行式聚合摘要（不含和弦名）。
    func summaryLine(windowMs: Double) -> String {
        let avgWait = resolvedCount > 0 ? missingWaitTotalMs / Double(resolvedCount) : 0
        return String(
            format: "window=%.0fms frames=%d maxDt=%.1f >20ms=%d >33ms=%d | pref=%d avgMeasures=%.1f max=%d | hlWrite=%d(m=%d,c=%d) hlClear=%d | scroll commit=%d dedup=%d reject=%d | missing=%d resolved=%d waitAvg=%.1f max=%.1f",
            windowMs,
            frames, maxFrameDtMs, slowFrames20Ms, slowFrames33Ms,
            preferenceCallbacks,
            preferenceCallbacks > 0 ? Double(preferenceMeasureTotal) / Double(preferenceCallbacks) : 0,
            preferenceMeasureMax,
            highlightWrites, highlightMeasureChanges, highlightChordChanges, highlightClears,
            scrollCommits, scrollDedups, scrollRejected,
            missingCount, resolvedCount, avgWait, missingWaitMaxMs
        )
    }
}

// MARK: - C2c-3b-S1.3 拍点对齐帧诊断（纯 Foundation）

/// 一帧相对拍点的异常分类。仅 DEBUG 观测用，不参与任何定位/动画决策。
enum ChordTradingBeatEvent: Equatable {
    /// 本帧跨过整数拍（slot 单位 120/拍）。dtMs/slotDelta 为跨拍帧的步长。
    case beatCross(beatIndex: Int, dtMs: Double, slotDelta: Double, highlightAgeMs: Double?)
    /// 异常步进：hitch=帧间隔过长（掉帧后位置一次追上）；rate=帧速率相对自适应基线突跳（时钟/调度异常）。
    case jump(kind: String,
              dtMs: Double,
              slotDelta: Double,
              rate: Double,
              expectedRate: Double,
              phaseToBeatMs: Double?,
              nearBeat: Bool,
              highlightAgeMs: Double?)
}

/// 拍点帧分类器：自适应 slot/ms 速率与拍长，统计异常帧是否集中在拍点/高亮写入附近。
/// 时间与 slot 均由调用方注入；暂停（slot 不增）与 count-in（负 slot）不判异常。
struct ChordTradingBeatFrameTracker: Equatable {
    /// >20ms 视为掉帧（与 S1.0 FrameCounters 同阈值）。
    static let hitchDtMs: Double = 20
    /// 速率相对 EMA 偏离超过 ±35% 且帧间隔本身正常时，判为 slot 速率异常。
    static let rateDeviation: Double = 0.35
    /// 距最近拍边界 ≤120ms 记为“拍点附近”。
    static let nearBeatMs: Double = 120
    /// 高亮写入后 ≤100ms 内的异常帧记为“紧邻高亮”。
    static let highlightWindowMs: Double = 100
    /// 小于该 slot 增量视为暂停/静止，不做速率异常判定。
    static let movingSlotEpsilon: Double = 0.5

    private(set) var lastTimeMs: Double?
    private(set) var lastSlot: Double?
    private(set) var lastBeatIndex: Int?
    private(set) var emaRate: Double?
    private(set) var beatMsEma: Double?
    private(set) var lastBeatCrossMs: Double?

    // 1s 窗口计数（flushWindow 读取后清零）。
    private(set) var beats = 0
    private(set) var beatMaxDtMs = 0.0
    private(set) var jumps = 0
    private(set) var hitchJumps = 0
    private(set) var rateJumps = 0
    private(set) var jumpsNearBeat = 0
    private(set) var jumpsAfterHighlight = 0

    init() {}

    /// - Parameters:
    ///   - slot: 原始连续 transport slot（调用方同一时钟；可为负=count-in）。
    ///   - highlightAgeMs: 距最近一次实际高亮写入的毫秒数；nil=本会话尚无写入。
    mutating func ingest(timeMs: Double,
                         slot: Double?,
                         slotsPerBeat: Int,
                         highlightAgeMs: Double?) -> [ChordTradingBeatEvent] {
        var events: [ChordTradingBeatEvent] = []
        defer {
            lastTimeMs = timeMs
            if let slot { lastSlot = slot }
        }

        guard let slot, slot >= 0, slotsPerBeat > 0 else {
            // count-in/停止：不与上一正 slot 比较，避免恢复时伪造跨拍/跳变。
            lastSlot = nil
            lastBeatIndex = nil
            return events
        }

        let spb = Double(slotsPerBeat)
        let beatIndex = Int(floor(slot / spb))
        var dt: Double = 0
        var delta: Double = 0
        if let lt = lastTimeMs, let ls = lastSlot {
            dt = max(0, timeMs - lt)
            delta = slot - ls
        }

        // 速率 EMA：只在正常帧间隔且确实前进时学习，避免暂停/首帧污染基线。
        let moving = delta > Self.movingSlotEpsilon && dt > 0.5 && dt <= 50
        let rate = moving ? delta / dt : nil
        if let r = rate {
            emaRate = emaRate == nil ? r : (emaRate! * 0.9 + r * 0.1)
        }

        // 跨拍事件（含一次跨多拍；固定 bpm 下通常只跨 1）。
        var crossed = false
        if let lastBeat = lastBeatIndex, beatIndex > lastBeat {
            crossed = true
            beats += 1
            if dt > beatMaxDtMs { beatMaxDtMs = dt }
            if let prevCross = lastBeatCrossMs {
                let beatGap = timeMs - prevCross
                if beatGap >= 100, beatGap <= 2000 {
                    beatMsEma = beatMsEma == nil ? beatGap : (beatMsEma! * 0.8 + beatGap * 0.2)
                }
            }
            lastBeatCrossMs = timeMs
            events.append(.beatCross(beatIndex: beatIndex,
                                     dtMs: dt,
                                     slotDelta: delta,
                                     highlightAgeMs: highlightAgeMs))
        }
        if lastBeatIndex == nil || beatIndex < (lastBeatIndex ?? beatIndex) {
            // 首次或折回/seek 导致 beat 回退：只重建基线，不发跨拍。
            lastBeatCrossMs = timeMs
        }
        lastBeatIndex = beatIndex

        // 异常步进：必须在“播放前进”状态，排除暂停 delta≈0 与首帧。
        if delta > Self.movingSlotEpsilon, dt > 0.5 {
            let hitch = dt > Self.hitchDtMs
            var rateAnomaly = false
            if !hitch, dt <= Self.hitchDtMs, let ema = emaRate, ema > 0.001, let r = rate {
                let dev = abs(r - ema) / ema
                rateAnomaly = dev > Self.rateDeviation
            }

            if hitch || rateAnomaly {
                jumps += 1
                if hitch { hitchJumps += 1 }
                if rateAnomaly { rateJumps += 1 }

                let phaseMs = distanceToBeatMs(slot: slot, slotsPerBeat: spb)
                let near = phaseMs.map { $0 <= Self.nearBeatMs } ?? false
                if near { jumpsNearBeat += 1 }
                if let age = highlightAgeMs, age >= 0, age <= Self.highlightWindowMs {
                    jumpsAfterHighlight += 1
                }

                let kind: String
                if hitch && rateAnomaly { kind = "hitch+rate" }
                else if hitch { kind = "hitch" }
                else { kind = "rate" }

                events.append(.jump(kind: kind,
                                    dtMs: dt,
                                    slotDelta: delta,
                                    rate: rate ?? (dt > 0 ? delta / dt : 0),
                                    expectedRate: emaRate ?? 0,
                                    phaseToBeatMs: phaseMs,
                                    nearBeat: near,
                                    highlightAgeMs: highlightAgeMs))
            }
        }

        // crossed 仅用于未来扩展；当前跨拍帧的 hitch 也会被上面独立捕获。
        _ = crossed
        return events
    }

    /// 当前 slot 到最近整数拍边界的时间距离（ms）；速率基线未知时返回 nil。
    func distanceToBeatMs(slot: Double, slotsPerBeat spb: Double) -> Double? {
        guard let rate = emaRate, rate > 0.0001 else { return nil }
        let phase = slot.truncatingRemainder(dividingBy: spb)
        let distSlots = min(phase, spb - phase)
        return distSlots / rate
    }

    /// 取出并清空当前 1s 窗口计数（保留速率/拍长 EMA 与上一帧基线）。
    mutating func flushWindow() -> String {
        let line = String(
            format: "BEATSUM beats=%d beatMaxDt=%.1f | jump=%d(hitch=%d rate=%d) nearBeat=%d afterHL%dms=%d | rate=%.4f slot/ms beatMs=%.0f",
            beats, beatMaxDtMs,
            jumps, hitchJumps, rateJumps, jumpsNearBeat,
            Int(Self.highlightWindowMs), jumpsAfterHighlight,
            emaRate ?? 0, beatMsEma ?? 0)
        beats = 0
        beatMaxDtMs = 0
        jumps = 0
        hitchJumps = 0
        rateJumps = 0
        jumpsNearBeat = 0
        jumpsAfterHighlight = 0
        return line
    }

    mutating func reset() {
        self = ChordTradingBeatFrameTracker()
    }
}

// MARK: - DEBUG 门面（Release 为空实现）

@MainActor
enum ChordTradingProbe {
    #if DEBUG
    private static let lock = NSLock() // 仅主线程使用；保留锁以隔绝非主线程误调。
    private static var startTimeMs: Double?
    private static var lastFrameTimeMs: Double?
    private static var lastFlushMs: Double?
    private static var timing = ChordTradingTriggerTiming()
    private static var counters = ChordTradingFrameCounters()
    // [C2c-3b-S1.3] 拍点对齐帧诊断；与 S1.0 计数器独立，避免改动其 SUMMARY 口径。
    private static var beatTracker = ChordTradingBeatFrameTracker()
    private static var lastHighlightMs: Double?
    // [C2c-3b-S1.4] 键灯降载聚合：只计数不逐事件 print，避免探针自身放大主线程负载。
    private static var keyEventsWindow = 0
    private static var keySkippedWindow = 0
    private static var keySkippedTotal = 0
    private static var keyLastActive = false
    private static var keyLastGate = true
    // [C2c-3b-S1.5a] PadRootView body 求值计数（窗口），用于判断键灯是否仍唤醒 Pad 主体。
    private static var padBodyWindow = 0
    private static let flushIntervalMs: Double = 1000

    private static func nowMs() -> Double {
        let t = CFAbsoluteTimeGetCurrent() * 1000
        if startTimeMs == nil { startTimeMs = t }
        return t - (startTimeMs ?? t)
    }

    private static func log(_ msg: String) {
        print("[C2c-3b-probe] \(msg)")
    }

    private static func flushIfNeeded(_ t: Double, force: Bool = false) {
        if lastFlushMs == nil { lastFlushMs = t }
        guard force || t - (lastFlushMs ?? t) >= flushIntervalMs else { return }
        let window = t - (lastFlushMs ?? t)
        log("SUMMARY \(counters.summaryLine(windowMs: max(1, window)))")
        log(beatTracker.flushWindow())
        log(String(format: "KEYGATE eventsWindow=%d skippedWindow=%d skippedTotal=%d active=%d gate=%d padBody=%d",
                   keyEventsWindow, keySkippedWindow, keySkippedTotal,
                   keyLastActive ? 1 : 0, keyLastGate ? 1 : 0, padBodyWindow))
        counters = ChordTradingFrameCounters()
        keyEventsWindow = 0
        keySkippedWindow = 0
        padBodyWindow = 0
        lastFlushMs = t
    }
    #endif

    /// TimelineView 每帧（含几何缺失帧）调用。
    /// - Parameters:
    ///   - rawSlot: [S1.3] 未经小节取模的连续 transport slot，用于拍点/异常步进诊断；nil=停止。
    ///   - slotsPerBeat: [S1.3] 每拍 slot（当前 4/4 为 120）。
    static func frame(globalBar: Int?,
                      chartBar: Int?,
                      row: Int?,
                      barFraction: Double,
                      isCountIn: Bool,
                      hasTargetRect: Bool,
                      rawSlot: Double? = nil,
                      slotsPerBeat: Int = 120) {
        #if DEBUG
        lock.lock(); defer { lock.unlock() }
        let t = nowMs()

        var dt: Double = 0
        if let last = lastFrameTimeMs { dt = t - last }
        lastFrameTimeMs = t
        counters.addFrame(dtMs: dt)

        let events = timing.ingest(
            timeMs: t,
            globalBar: globalBar,
            physicalBar: chartBar,
            row: row,
            barFraction: barFraction,
            isCountIn: isCountIn,
            hasTargetRect: hasTargetRect)

        for e in events {
            switch e {
            case .initialPosition(let bar, let countIn):
                log(String(format: "t=%.0f EVENT initial bar=%d countIn=%d", t, bar, countIn ? 1 : 0))
            case .barChanged(let g, let bar, let row, let f):
                log(String(format: "t=%.0f EVENT bar g=%d physical=%d row=%d f=%.2f rect=%d",
                          t, g, bar, row, f, hasTargetRect ? 1 : 0))
            case .rowAdvanced(let row, let bar):
                log(String(format: "t=%.0f EVENT rowAdvance row=%d bar=%d", t, row, bar))
            case .targetMissing(let bar):
                counters.addMissing()
                log(String(format: "t=%.0f EVENT targetMissing bar=%d (等待几何/懒加载)", t, bar))
            case .targetResolved(let bar, let wait):
                counters.addResolved(waitMs: wait)
                log(String(format: "t=%.0f EVENT targetResolved bar=%d wait=%.1fms", t, bar, wait))
            }
        }

        // [C2c-3b-S1.3] 拍点对齐帧诊断：仅输出跨拍与异常步进，正常帧不打印。
        let hlAge = lastHighlightMs.map { t - $0 }
        let beatEvents = beatTracker.ingest(timeMs: t,
                                            slot: rawSlot,
                                            slotsPerBeat: slotsPerBeat,
                                            highlightAgeMs: hlAge)
        for be in beatEvents {
            switch be {
            case .beatCross(let beat, let dt, let dSlot, let age):
                log(String(format: "t=%.0f BEAT #%d dt=%.1f dSlot=%.2f hlAge=%@",
                           t, beat, dt, dSlot, age.map { String(format: "%.0fms", $0) } ?? "-"))
            case .jump(let kind, let dt, let dSlot, let rate, let expected, let phaseMs, let near, let age):
                log(String(format: "t=%.0f JUMP %@ dt=%.1f dSlot=%.2f rate=%.4f exp=%.4f phase=%@ nearBeat=%d hlAge=%@",
                           t, kind, dt, dSlot, rate, expected,
                           phaseMs.map { String(format: "%.0fms", $0) } ?? "-",
                           near ? 1 : 0,
                           age.map { String(format: "%.0fms", $0) } ?? "-"))
            }
        }

        flushIfNeeded(t)
        #endif
    }

    /// avatar onAppear / onChange(of: bar) 来源。
    static func triggerSource(_ source: String, bar: Int) {
        #if DEBUG
        lock.lock(); defer { lock.unlock() }
        log(String(format: "t=%.0f TRIGGER %@ bar=%d", nowMs(), source, bar))
        #endif
    }

    /// scrollToBar 去重/提交/越界结果。detail 携带 S1.1 意图/变体/锚点/时长等离散信息。
    static func scroll(bar: Int, row: Int, outcome: String, source: String, detail: String = "") {
        #if DEBUG
        lock.lock(); defer { lock.unlock() }
        let mapped: ChordTradingFrameCounters.ScrollOutcome
        switch outcome {
        case "commit": mapped = .commit
        case "rejected": mapped = .rejected
        default: mapped = .dedup
        }
        counters.addScroll(mapped)
        if detail.isEmpty {
            log(String(format: "t=%.0f SCROLL %@ bar=%d row=%d src=%@",
                      nowMs(), outcome.uppercased(), bar, row, source))
        } else {
            log(String(format: "t=%.0f SCROLL %@ bar=%d row=%d src=%@ %@",
                      nowMs(), outcome.uppercased(), bar, row, source, detail))
        }
        #endif
    }

    /// ChordMeasureFrameKey preference 回调（仅在值变化时由 SwiftUI 调用）。
    static func preference(measureCount: Int) {
        #if DEBUG
        lock.lock(); defer { lock.unlock() }
        counters.addPreference(measureCount: measureCount)
        #endif
    }

    /// Trading 高亮实际写入（measure/chord 至少一个变化）。
    static func highlightWrite(measureChanged: Bool, chordChanged: Bool) {
        #if DEBUG
        lock.lock(); defer { lock.unlock() }
        lastHighlightMs = nowMs()
        counters.addHighlightWrite(measureChanged: measureChanged, chordChanged: chordChanged)
        #endif
    }

    /// Trading 清空高亮；trading 表示发生时 Model 仍处于 Trading 分流（区分 C2a 生命周期清空）。
    static func highlightClear(trading: Bool) {
        #if DEBUG
        lock.lock(); defer { lock.unlock() }
        if trading { counters.addHighlightClear() }
        log(String(format: "t=%.0f HIGHLIGHT clear trading=%d", nowMs(), trading ? 1 : 0))
        #endif
    }

    /// [C2c-3b-S1.4] 每个伴奏键灯事件经门控判定后调用（仅计数，不打印）。
    /// - Parameters:
    ///   - skipped: 本次是否因面板不可见且降载开启而被丢弃。
    ///   - active: 判定时键盘面板是否可见。
    ///   - gate: DEBUG 降载开关是否开启。
    static func keyVisualEvaluate(skipped: Bool, active: Bool, gate: Bool) {
        #if DEBUG
        lock.lock(); defer { lock.unlock() }
        keyEventsWindow += 1
        if skipped {
            keySkippedWindow += 1
            keySkippedTotal += 1
        }
        keyLastActive = active
        keyLastGate = gate
        #endif
    }

    /// [C2c-3b-S1.5a] PadRootView body 每求值一次调用；仅聚合计数，不打印。
    static func padBodyEvaluate() {
        #if DEBUG
        lock.lock(); defer { lock.unlock() }
        padBodyWindow += 1
        #endif
    }

    /// 会话/切歌复位聚合与时序（不强制 flush，避免停止后噪声）。
    static func reset() {
        #if DEBUG
        lock.lock(); defer { lock.unlock() }
        timing.reset()
        counters = ChordTradingFrameCounters()
        beatTracker.reset()
        lastHighlightMs = nil
        lastFrameTimeMs = nil
        lastFlushMs = nil
        keyEventsWindow = 0
        keySkippedWindow = 0
        keySkippedTotal = 0
        keyLastActive = false
        keyLastGate = true
        padBodyWindow = 0
        #endif
    }
}
