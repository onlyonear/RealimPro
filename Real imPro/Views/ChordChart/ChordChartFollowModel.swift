//
//  ChordChartFollowModel.swift
//  RealimPro
//
//  C2a（iReal 风和弦谱播放跟随）UI 协调层（@MainActor）。
//  - 时间轴 / 会话门 / 时钟决策均为纯函数（ChordFollowTimeline.swift），本类只负责：
//      30Hz 轮询、descriptor 持有、暂停/停止/切歌状态机、向 SwiftUI 低频发布。
//  - 不修改播放器、不发起播放、不持有 chord 视图几何。
//  - descriptor 只在真实播放入口 latch；tick 不读 startMeasureIndex/repeatCount 等可变 UI。
//

import Foundation
import Combine

// MARK: - C2c-2 Trading 逐和弦高亮输入

/// Pad 在 Trading 生命周期点注入的高亮依赖。
/// 含 `slotProvider` 闭包，故不遵循 Equatable（C2c-1 同款约束）；不做逐帧比较。
struct TradingHighlightInput {
    let config: TradingTransportConfiguration
    /// chord 侧形状/导航门输入，由 Pad 用与 C2c-1 走带同一方法组装。
    let shape: ChordTradingShapeInput
    /// 启动 skeleton 的发声 onset 指纹。
    let fingerprint: TradingRoadmapFingerprint
    let isBuiltin: Bool
    /// Coordinator 内部递增的会话 token；Pad 只读传入，不能自行指定。
    let sessionToken: UInt64
    /// 高频拉取当前 transport slot；nil = 停止/终态（不是合法 slot 0）。
    let slotProvider: () -> Double?
}

@MainActor
final class ChordChartFollowModel: ObservableObject {

    // MARK: 发布给 ChordChartView 的状态（仅变化时写入，避免 30Hz 刷新）

    /// 当前应高亮和弦所在小节 / 该小节 chart chords 下标（跨小节空段时可能不等于滚动小节）。
    @Published private(set) var highlightMeasureID: Int?
    @Published private(set) var highlightChordIndex: Int?

    /// 自动滚动目标小节与单调 token；View onChange(scrollToken) 时 scrollTo。
    @Published private(set) var scrollTargetMeasureID: Int?
    @Published private(set) var scrollToken: Int = 0
    @Published private(set) var scrollAnimated: Bool = true

    /// 当前整会话降级原因（仅 DEBUG 取证；UI 不强制展示）。
    @Published private(set) var unavailableReason: ChordFollowReason?

    // MARK: 私有状态

    private var songID: UUID?
    private var isBuiltin = false
    /// [C6a-r1] 仅当 Pad 确认该内置分组已做零长度时间轴对齐时显式授权跟随；默认 false。
    private var allowsLibraryFollow = false
    private var mixedTimeSignature = false
    private var build: ChordFollowBuildResult = .unavailable(.incompleteDurations, "not configured")

    private var descriptor: ChordFollowDescriptor?
    private var transportPlaying = false
    private var transportPaused = false

    /// 用户真实拖拽后挂起自动滚动；高亮/计算继续。新播放会话或切歌清除。
    private var userScrollSuspended = false
    /// 本次会话是否已完成首次定位（首次无动画）。
    private var didInitialScroll = false
    /// [C6b] 最近一次 follow tick 所在遍次（0-based）；遍次递增触发无动画回顶。新 latch/切歌复位。
    private var lastLoopPassIndex: Int?

    private var timer: Timer?
    private var lastLoggedReason: ChordFollowReason?
    private var lastLoggedSession: UInt64?
    private var didLogMissingDescriptor = false

    // [C2c-2] Trading 逐和弦高亮 provider；nil = 当前无 Trading 高亮会话。
    private var tradingInput: TradingHighlightInput?
    private var tradingToken: UInt64?
    private var tradingGateLogged: ChordTradingHighlightGate?
    /// [C2c-3a] 事件驱动预算的总门缓存；仅在注入/configure 时重算，30Hz tick 只读。
    private var tradingGate: ChordTradingHighlightGate?

    deinit {
        timer?.invalidate()
    }

    // MARK: - 静态时间轴配置（切歌 / task(id:)；转调不改变输入，幂等）

    func configure(songID: UUID,
                   isBuiltin: Bool,
                   hasMixedTimeSignature: Bool,
                   build: ChordFollowBuildResult,
                   allowsLibraryFollow: Bool = false) {
        // [C2a-r1] 仅在“已绑定过一首非空歌曲、且歌曲确实变化”时按切歌清空播放会话。
        // old == nil 是首次绑定（视图首次出现，或 Pad 切歌 onChange 已显式 reset 过）：
        // 此时不能再 reset，否则会：① stopPolling 与 onAppear(startPolling) 竞争把轮询停掉；
        // ② 清掉“用户先在五线谱点播放、再首次切进 chord”时已 latch 的同歌 descriptor。
        if let old = self.songID, old != songID {
            resetForSongChange(newSongID: songID)
        } else {
            self.songID = songID
        }
        self.isBuiltin = isBuiltin
        self.allowsLibraryFollow = allowsLibraryFollow
        self.mixedTimeSignature = hasMixedTimeSignature
        self.build = build
        evaluateStaticReasonLog()
        // [C2c-3a] chord `.task` 晚配置 / build 由 unavailable 变 success 时，
        // 若 Trading provider 已在，按新 timeline 事件驱动重算一次门（tick 不自行全量计算）。
        if tradingInput != nil {
            recomputeTradingGate()
        }
    }

    // MARK: - 播放会话 latch（三个 live 播放入口，playWithAccompaniment 返回后）

    func latch(_ descriptor: ChordFollowDescriptor) {
        if let configured = songID, configured != descriptor.songID {
            // 仅在已绑定到另一首歌时提示；songID == nil（先 latch、视图后 configure）属正常时序。
            log("latch song mismatch descriptor=\(descriptor.songID) configured=\(configured)")
        }
        self.descriptor = descriptor
        self.userScrollSuspended = false
        self.didInitialScroll = false
        self.lastLoopPassIndex = nil
        self.didLogMissingDescriptor = false
        self.lastLoggedSession = descriptor.sessionID
        log("latch source=\(descriptor.source.rawValue) session=\(descriptor.sessionID) " +
            "start=\(descriptor.startMeasure) played=\(descriptor.playedMeasureCount) " +
            "chart=\(descriptor.chartMeasureCount) passes=\(descriptor.repeatPasses) " +
            "trading=\(descriptor.isTrading) bar=\(descriptor.barSlots) " +
            "loop=\(descriptor.loop.map { "\($0.passes)x\($0.loopMeasures)m/\($0.loopSlots)s@\($0.startMeasure)m+\($0.startSlot)s" } ?? "-") " +
            "seek=\(descriptor.seek.map { "\($0.startMeasure)m+\($0.startSlot)s/rem\($0.remainingMeasures)" } ?? "-")")
        evaluateStaticReasonLog()
    }

    /// Pad isPlaying/isPaused 变化时同步；最终 false/false 视为停止/曲终，清高亮但保留滚动位置。
    func setTransport(playing isPlaying: Bool, paused isPaused: Bool) {
        let wasStopped = !transportPlaying && !transportPaused
        transportPlaying = isPlaying
        transportPaused = isPaused
        let isStopped = !isPlaying && !isPaused
        if isStopped && !wasStopped {
            clearHighlight()
        }
    }

    // MARK: - 轮询生命周期（chord 视图 onAppear/onDisappear）

    func startPolling() {
        guard timer == nil else { return }
        let t = Timer.scheduledTimer(withTimeInterval: 1.0 / 30.0, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.tick()
            }
        }
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    func stopPolling() {
        timer?.invalidate()
        timer = nil
    }

    // [C2b-r1] 轮询统一裁决：chord 层可见 且 非 Trading 会话才运行。
    // r1 不做视图保活，chartVisible 只由 chord onAppear/onDisappear 维护；
    // Trading 中允许切到 chord，onAppear 不得在 tradingActive 时启动 30Hz 轮询。
    private var chartVisible = false
    private var tradingActive = false

    func setChartVisible(_ visible: Bool) {
        chartVisible = visible
        reevaluatePolling()
    }

    /// Trading 会话走独立时间轴（count-in/turn/分段播放）。
    /// [C2c-2] 是否运行 30Hz 由“是否已注入 Trading highlight provider”共同决定：
    /// Trading 中 chord 可见且 provider 就绪时也要轮询逐和弦高亮；provider 晚注入时
    /// 由 setTradingHighlight -> reevaluate 启动。进出 Trading 都清高亮发布值，
    /// 但不清 C2a descriptor（旧会话由 ChordFollowClock session 门丢弃）。
    func setTradingActive(_ active: Bool) {
        tradingActive = active
        clearHighlight()
        reevaluatePolling()
    }

    /// [C2c-2] 注入或清除 Trading 高亮 provider。
    /// 仅由 Pad 生命周期事件调用（isRunning 变化、chord `.task` 配置完成、切歌清理），
    /// 不得放进随 SwiftUI body 重算的路径，避免反复清空高亮 / 重置门日志。
    func setTradingHighlight(_ input: TradingHighlightInput?) {
        tradingInput = input
        tradingToken = input?.sessionToken
        tradingGateLogged = nil
        if input != nil {
            // 进入 Trading 先清 C2a 残留；首个有效 Trading 位置再写高亮。
            clearHighlight()
        }
        reevaluatePolling()
        // [C2c-3a] 注入/清除是 gate 的权威重算事件；nil 时清空缓存且不产生 recovered 日志。
        recomputeTradingGate()
    }

    private func reevaluatePolling() {
        let shouldRun = ChordTradingPollingPolicy.shouldRun(
            chartVisible: chartVisible,
            tradingActive: tradingActive,
            hasHighlightInput: tradingInput != nil)
        if shouldRun {
            startPolling()
        } else {
            stopPolling()
        }
    }

    /// 用户真实拖拽（View simultaneous DragGesture 达到阈值）时调用。
    func suspendUserScroll() {
        guard !userScrollSuspended else { return }
        userScrollSuspended = true
        log("auto-scroll suspended by user drag (highlight continues)")
    }

    // MARK: - 切歌 / 停止清理

    func resetForSongChange() {
        resetForSongChange(newSongID: nil)
    }

    private func resetForSongChange(newSongID: UUID?) {
        // [C2a-r1] 不在此 stopPolling：轮询生死只由 chord 视图 onAppear/onDisappear 管理。
        // 否则切歌/首次 configure 与 onAppear 的执行顺序会把刚启动的 30Hz 定时器停掉，
        // 表现为“在 chord 页直接点播放无高亮，切走再切回才恢复”。
        songID = newSongID
        descriptor = nil
        // [C6a-r1] 授权随切歌复位，必须由新歌曲的 configure 重新显式授予。
        allowsLibraryFollow = false
        transportPlaying = false
        transportPaused = false
        // [C2b-r1] 切歌复位 Trading 门控，避免 Coordinator 回调时序导致残留；
        // chartVisible 仍由 chord onDisappear 权威更新，此处不主动 stopPolling（保留 C2a-r1 时序修复）。
        tradingActive = false
        // [C2c-2] 清 Trading provider/token/门日志；迟到的 setTradingHighlight(nil) 幂等。
        tradingInput = nil
        tradingToken = nil
        tradingGateLogged = nil
        // [C2c-3a] 同步清事件预算缓存。
        tradingGate = nil
        // [C2c-3b-S1.0] 探针时序/聚合计数随切歌复位（DEBUG 门面，Release 为空）。
        ChordTradingProbe.reset()
        userScrollSuspended = false
        didInitialScroll = false
        // [C6b] 多遍遍次/回顶状态随切歌复位，避免下一首歌首遍被误判为 wrap。
        lastLoopPassIndex = nil
        highlightMeasureID = nil
        highlightChordIndex = nil
        scrollTargetMeasureID = nil
        scrollToken = 0
        scrollAnimated = true
        unavailableReason = nil
        lastLoggedReason = nil
        lastLoggedSession = nil
        didLogMissingDescriptor = false
        build = .unavailable(.incompleteDurations, "not configured")
    }

    private func clearHighlight() {
        if highlightMeasureID != nil || highlightChordIndex != nil {
            highlightMeasureID = nil
            highlightChordIndex = nil
            // C2c-3b-S1.0：仅在确实清空时计数；tradingActive 区分 C2a 生命周期清空。
            ChordTradingProbe.highlightClear(trading: tradingActive)
        }
    }

    // MARK: - 30Hz tick

    private func tick() {
        // [C2c-2] Trading 与 C2a 普通播放互斥分流；Trading 分支不读 JazzMidiPlayer 快照、
        // 不校验 C2a sessionID、不递增 scrollToken（滚动唯一归 C2c-1 MarkerLayer）。
        if tradingActive {
            tickTrading()
            return
        }
        tickStandard()
    }

    private func tickStandard() {
        // 播放中但没有 latch 到 descriptor：仅记录一次（死入口/未覆盖入口），不高亮。
        guard let d = descriptor else {
            if transportPlaying, !didLogMissingDescriptor {
                didLogMissingDescriptor = true
                log("unavailable=\(ChordFollowReason.unsupportedSource.rawValue) (no latched descriptor)")
            }
            return
        }

        let blocked = ChordFollowGate.blockReason(
            isBuiltin: isBuiltin,
            hasMixedTimeSignature: mixedTimeSignature,
            build: build,
            descriptor: d,
            allowBuiltinLibraryFollow: allowsLibraryFollow
        )
        if let blocked {
            if unavailableReason != blocked {
                unavailableReason = blocked
                log("unavailable=\(blocked.rawValue)")
            }
            clearHighlight()
            return
        } else if unavailableReason != nil {
            unavailableReason = nil
            log("gate recovered")
        }

        guard let timeline = build.timeline else { return }

        let snap = JazzMidiPlayer.shared.playbackClockSnapshot()

        // [C6b] 精确整曲多遍：把单调累计的全局 slot 折叠回单遍相位；末遍超调由 mapper
        // clamp 在末遍尾部，不提前回绕/发 stopped（停止仍由传输态与结束回调权威处理）。
        var clockSlot = snap.slot
        var loopPhase: ChordRepeatPhase?
        if let loop = d.loop,
           ChordRepeatMapper.isValidLoop(loop, descriptor: d, timeline: timeline) {
            // [C6b.2] 非 0 起播多遍：时钟相对起播点，先平移 startSlot 到 N 份复制网格，
            // 再复用 C6b 取模/末遍 clamp；startSlot=0（C6b）时与原路径逐位等价。
            let global = ChordRepeatMapper.globalSlot(
                relativeSlot: snap.slot,
                startSlot: loop.startSlot)
            let phase = ChordRepeatMapper.phase(
                globalSlot: global,
                loopSlots: loop.loopSlots,
                passes: loop.passes)
            loopPhase = phase
            clockSlot = phase.timelineSlot
        } else if let seek = d.seek,
                  ChordSeekMapper.isValidOffset(seek, descriptor: d, timeline: timeline) {
            // [C7-r1] 单遍非 0 起播：把相对起播点的时钟平移到全曲网格；
            // 与 loop 互斥，且不触碰 C6b 的 lastLoopPassIndex/wrap 滚动状态。
            clockSlot = ChordSeekMapper.absoluteSlot(
                relativeSlot: snap.slot,
                startSlot: seek.startSlot,
                totalSlots: timeline.totalSlots)
        }

        let decision = ChordFollowClock.decide(
            slot: clockSlot,
            hasAnchor: snap.hasAnchor,
            clockPaused: snap.paused,
            boundSessionID: d.sessionID,
            currentSessionID: snap.sessionID,
            isPlaying: transportPlaying,
            isPaused: transportPaused,
            timeline: timeline
        )

        switch decision {
        case .discardStaleSession:
            return
        case .paused, .inactive:
            // 暂停冻结当前高亮与滚动；无锚点（启动间隙）不推进。
            return
        case .stopped:
            clearHighlight()
        case .follow(let p):
            var wrap = false
            if let phase = loopPhase {
                wrap = ChordRepeatMapper.isPassWrap(
                    previousPass: lastLoopPassIndex,
                    currentPass: phase.passIndex)
                // 仅在真正发布 follow 位置时推进遍次，暂停/停止帧不制造跨遍回顶。
                lastLoopPassIndex = phase.passIndex
            }
            apply(p, immediateScroll: wrap)
        }
    }

    // MARK: - C2c-2 Trading tick

    private func tickTrading() {
        guard let input = tradingInput else { return }

        // 旧会话延迟 tick / 切歌 reset 后 token 已失效：不写任何高亮，也不清新会话状态。
        guard ChordTradingSessionGuard.accepts(boundToken: tradingToken,
                                               incomingToken: input.sessionToken) else {
            return
        }

        // [C2c-3a] gate 由 setTradingHighlight/configure 事件预算并缓存；
        // 30Hz tick 不再每帧重建 timelineByBar / 全量比对，也不重复打日志。
        guard let gate = tradingGate else {
            // 事件预算尚未发生（理论上注入时即算）：保守清空，不自行全量计算。
            clearHighlight()
            return
        }

        guard gate.isOK, let timeline = build.timeline else {
            // 非 ok 门 / timeline 缺失：清空当前高亮；门原因日志已在预算事件点输出并去重。
            clearHighlight()
            return
        }

        // slot=nil（停止/自然结束/teardown）、负（count-in）、越界均由决策归一为 clear/countIn。
        let decision = ChordTradingPositionMapper.decide(
            slot: input.slotProvider(),
            gate: gate,
            config: input.config,
            timeline: timeline)

        switch decision {
        case .follow(let measureID, let chordIndex):
            // 只写高亮；刻意不触碰 scrollTargetMeasureID/scrollToken（避免与 C2c-1 双滚动源）。
            var measureChanged = false
            var chordChanged = false
            if highlightMeasureID != measureID {
                highlightMeasureID = measureID
                measureChanged = true
            }
            if highlightChordIndex != chordIndex {
                highlightChordIndex = chordIndex
                chordChanged = true
            }
            // C2c-3b-S1.0：仅在高亮值实际变化时计数，用于关联行内小节起点刷新。
            if measureChanged || chordChanged {
                ChordTradingProbe.highlightWrite(measureChanged: measureChanged,
                                                 chordChanged: chordChanged)
            }
        case .countIn, .clear:
            clearHighlight()
        case .discardStaleSession, .inactive:
            break
        }
    }

    /// [C2c-3a] 仅在注入 Trading provider / chord configure 完成等事件点重算总门，
    /// 并按日志策略输出一次状态转换；30Hz `tickTrading()` 只读 `tradingGate` 缓存。
    private func recomputeTradingGate() {
        guard let input = tradingInput else {
            // 清除/切歌：不产生 recovered 日志，直接丢弃缓存与去重状态。
            tradingGate = nil
            tradingGateLogged = nil
            return
        }

        let gate = ChordTradingPositionMapper.gate(
            config: input.config,
            shape: input.shape,
            fingerprint: input.fingerprint,
            timeline: build.timeline,
            isBuiltin: input.isBuiltin)
        tradingGate = gate

        switch ChordTradingGateLogPolicy.transition(loggedGate: tradingGateLogged, current: gate) {
        case .none:
            break
        case .blocked(let blocked):
            tradingGateLogged = blocked
            log("trading gate=\(blocked.logName)")
            // 仅 DEBUG 输出 slot 形状数组，不高频打印和弦名（C2c-2 终审约束 5）。
            if case .fingerprintMismatch(let bar, let trading, let timelineSlots) = blocked {
                log("trading fingerprint mismatch bar=\(bar) " +
                    "trading=\(trading) timeline=\(timelineSlots)")
            }
        case .recovered:
            tradingGateLogged = nil
            log("trading gate recovered")
        }
    }

    private func apply(_ p: ChordFollowPosition, immediateScroll: Bool = false) {
        if highlightMeasureID != p.highlightMeasureID {
            highlightMeasureID = p.highlightMeasureID
        }
        if highlightChordIndex != p.highlightVisibleChordIndex {
            highlightChordIndex = p.highlightVisibleChordIndex
        }

        // 滚动只由 scrollMeasureID（时间所在小节）变化驱动；同小节换和弦不滚。
        let measureChanged = scrollTargetMeasureID != p.scrollMeasureID
        if measureChanged {
            scrollTargetMeasureID = p.scrollMeasureID
            let first = !didInitialScroll
            didInitialScroll = true
            if !userScrollSuspended {
                // [C6b] 遍间回顶（immediateScroll）与首次定位一样禁用动画，避免末行→首行长反向滚动。
                scrollAnimated = !first && !immediateScroll
                scrollToken &+= 1
            }
        }
    }

    private func evaluateStaticReasonLog() {
        // 静态门在 latch 前也记录一次，便于真机统计降级比例。
        let reason = ChordFollowGate.blockReason(
            isBuiltin: isBuiltin,
            hasMixedTimeSignature: mixedTimeSignature,
            build: build,
            descriptor: descriptor,
            allowBuiltinLibraryFollow: allowsLibraryFollow
        )
        if reason != lastLoggedReason {
            lastLoggedReason = reason
            if let reason {
                log("static gate=\(reason.rawValue)")
            } else {
                log("static gate=eligible")
            }
        }
    }

    private func log(_ msg: String) {
        #if DEBUG
        print("[C2Follow] \(msg)")
        #endif
    }
}
