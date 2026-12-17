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
        counters = ChordTradingFrameCounters()
        lastFlushMs = t
    }
    #endif

    /// TimelineView 每帧（含几何缺失帧）调用。
    static func frame(globalBar: Int?,
                      chartBar: Int?,
                      row: Int?,
                      barFraction: Double,
                      isCountIn: Bool,
                      hasTargetRect: Bool) {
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

    /// scrollToBar 去重/提交/越界结果。
    static func scroll(bar: Int, row: Int, outcome: String, source: String) {
        #if DEBUG
        lock.lock(); defer { lock.unlock() }
        let mapped: ChordTradingFrameCounters.ScrollOutcome
        switch outcome {
        case "commit": mapped = .commit
        case "rejected": mapped = .rejected
        default: mapped = .dedup
        }
        counters.addScroll(mapped)
        log(String(format: "t=%.0f SCROLL %@ bar=%d row=%d src=%@",
                  nowMs(), outcome.uppercased(), bar, row, source))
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

    /// 会话/切歌复位聚合与时序（不强制 flush，避免停止后噪声）。
    static func reset() {
        #if DEBUG
        lock.lock(); defer { lock.unlock() }
        timing.reset()
        counters = ChordTradingFrameCounters()
        lastFrameTimeMs = nil
        lastFlushMs = nil
        #endif
    }
}
