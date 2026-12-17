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
    private var mixedTimeSignature = false
    private var build: ChordFollowBuildResult = .unavailable(.incompleteDurations, "not configured")

    private var descriptor: ChordFollowDescriptor?
    private var transportPlaying = false
    private var transportPaused = false

    /// 用户真实拖拽后挂起自动滚动；高亮/计算继续。新播放会话或切歌清除。
    private var userScrollSuspended = false
    /// 本次会话是否已完成首次定位（首次无动画）。
    private var didInitialScroll = false

    private var timer: Timer?
    private var lastLoggedReason: ChordFollowReason?
    private var lastLoggedSession: UInt64?
    private var didLogMissingDescriptor = false

    deinit {
        timer?.invalidate()
    }

    // MARK: - 静态时间轴配置（切歌 / task(id:)；转调不改变输入，幂等）

    func configure(songID: UUID,
                   isBuiltin: Bool,
                   hasMixedTimeSignature: Bool,
                   build: ChordFollowBuildResult) {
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
        self.mixedTimeSignature = hasMixedTimeSignature
        self.build = build
        evaluateStaticReasonLog()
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
        self.didLogMissingDescriptor = false
        self.lastLoggedSession = descriptor.sessionID
        log("latch source=\(descriptor.source.rawValue) session=\(descriptor.sessionID) " +
            "start=\(descriptor.startMeasure) played=\(descriptor.playedMeasureCount) " +
            "chart=\(descriptor.chartMeasureCount) passes=\(descriptor.repeatPasses) " +
            "trading=\(descriptor.isTrading) bar=\(descriptor.barSlots)")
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

    /// Trading 会话走独立时间轴（count-in/turn/分段播放），C2a 整曲 descriptor 不适用：
    /// 停掉常规轮询并清残留高亮；结束后按 chord 当前可见性恢复。
    func setTradingActive(_ active: Bool) {
        tradingActive = active
        if active { clearHighlight() }
        reevaluatePolling()
    }

    private func reevaluatePolling() {
        if chartVisible && !tradingActive {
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
        transportPlaying = false
        transportPaused = false
        // [C2b-r1] 切歌复位 Trading 门控，避免 Coordinator 回调时序导致残留；
        // chartVisible 仍由 chord onDisappear 权威更新，此处不主动 stopPolling（保留 C2a-r1 时序修复）。
        tradingActive = false
        userScrollSuspended = false
        didInitialScroll = false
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
        }
    }

    // MARK: - 30Hz tick

    private func tick() {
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
            descriptor: d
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
        let decision = ChordFollowClock.decide(
            slot: snap.slot,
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
            apply(p)
        }
    }

    private func apply(_ p: ChordFollowPosition) {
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
                scrollAnimated = !first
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
            descriptor: descriptor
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
