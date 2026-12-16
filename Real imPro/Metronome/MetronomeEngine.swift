import Foundation
import Combine

// MARK: - 节拍器引擎
//
// MET-1a：传输空闲时的独立 free 打拍（低力度、自有 GCD timer）。
// MET-1b-b1：新增 synced 模式，相位来自 JazzMidiPlayer 播放 slot（1 拍=120 slots），
// 支持暂停冻结/恢复保相位、曲终/停止关灯、会话切换重置；纯推进逻辑见 MetronomeSyncClock。
//
// 线程模型（b1 外审执行注意）：
// - UI 态 isOn/mode 由 @MainActor 同步翻转，保证两个 deferred 传输回调重复进入时幂等。
// - free timer 与 sync pump 的拍相位状态各自封闭在专用串行队列；MainActor 不跨队列读写
//   targetSlot/拍序号。发声走 JazzMidiPlayer.metronomeTick（与 Trading click 一样可后台调用）。

enum MetronomeMode: Equatable {
    case off
    case free
    case synced
}

@MainActor
final class MetronomeEngine: ObservableObject {
    static let shared = MetronomeEngine()

    @Published private(set) var isOn = false
    @Published private(set) var mode: MetronomeMode = .off
    private(set) var bpm: Int = 120
    private(set) var meter: MetronomeMeter = .fourFour

    // MARK: free 定时器（MET-1a）
    private let timerQueue = DispatchQueue(
        label: "com.realimpro.metronome.timer",
        qos: .userInteractive
    )
    private var timer: DispatchSourceTimer?

    // MARK: synced 轮询泵（MET-1b-b1）
    private let syncPump = MetronomeSyncPump()

    private init() {}

    // MARK: - 开关动作

    /// MET-1a 兼容入口。b1 不改 LickEditorWorkbench（它仍调用 `start(...)`），
    /// 因此保留方法签名并转发到 free 实现；b2 接 Lick 时再统一命名。
    func start(bpm: Int, meter: MetronomeMeter) {
        startFree(bpm: bpm, meter: meter)
    }

    /// 空闲 free 打拍。调用方必须先确认传输处于停止态（未播放且未暂停）。
    func startFree(bpm: Int, meter: MetronomeMeter) {
        let clamped = Self.clampBPM(bpm)
        self.bpm = clamped
        self.meter = meter
        cancelFreeTimer()
        syncPump.stop()
        setMode(.free)

        // 采样器懒加载内部有主线程同步保护，先在 MainActor 完成，
        // 避免 timer 队列首次触发时执行 DispatchQueue.main.sync。
        JazzMidiPlayer.shared.enableClick()

        let interval = meter.beatIntervalSeconds(bpm: clamped)
        let beatsPerBar = meter.beatsPerBar

        // 立即一声强拍；timer 首次 deadline 为完整间隔，避免双强拍。
        JazzMidiPlayer.shared.metronomeTick(accent: true)
        let t = makeFreeTimer(interval: interval, beatsPerBar: beatsPerBar, startBeat: 1)
        timer = t
        t.resume()
    }

    /// 停止一切节拍器（free + synced）。幂等；不依赖 JazzMidiPlayer.stop()（它不清 clickSampler）。
    func stop() {
        setMode(.off)
        cancelFreeTimer()
        syncPump.stop()
    }

    /// 变速/换拍号。free 运行中重建 timer（MET-1a 接受轻微间隔重置）；
    /// synced 的相位由 slot 网格决定、与 BPM 无关，b1 不支持播放中变拍号，故 synced 下 no-op。
    func update(bpm: Int? = nil, meter: MetronomeMeter? = nil) {
        if let bpm { self.bpm = Self.clampBPM(bpm) }
        if let meter { self.meter = meter }

        guard mode == .free else { return }

        let interval = self.meter.beatIntervalSeconds(bpm: self.bpm)
        let beatsPerBar = self.meter.beatsPerBar
        cancelFreeTimer()
        let t = makeFreeTimer(interval: interval, beatsPerBar: beatsPerBar, startBeat: 0)
        timer = t
        t.resume()
    }

    /// 播放/暂停中手动点亮：进入 synced。phase 必须由调用方按 paused 优先计算。
    /// - `.playing`：建立会话相位并启动 5ms 轮询（不回溯补历史拍）。
    /// - `.paused`：只在 pump 队列建立冻结位置的未来拍边界并保持 freeze，不发声、不空转 timer。
    func requestSynced(meter: MetronomeMeter, phase: MetronomeTransportPhase) {
        self.meter = meter
        cancelFreeTimer()
        // MainActor 同步翻转，使紧接着的重复传输回调看到最终 .synced 并幂等返回。
        setMode(.synced)

        switch phase {
        case .paused:
            syncPump.primePaused(meter: meter)
        case .playing, .stopped:
            // stopped 正常不会由点亮进入（空闲走 free）；按运行态启动，pump 内以快照自保。
            syncPump.start(meter: meter)
        }
    }

    /// Pad 传输态合并裁决入口。必须在 deferred MainActor Task 读到本轮最终
    /// isPlaying/isPaused 后调用；两个 onChange 重复调用必须幂等（b1 外审 P1-1）。
    func applyTransport(isPlaying: Bool, isPaused: Bool) {
        applyTransport(phase: MetronomeSyncClock.phase(isPlaying: isPlaying, isPaused: isPaused))
    }

    func applyTransport(phase: MetronomeTransportPhase) {
        switch phase {
        case .playing:
            switch mode {
            case .free:
                // free 开启后进入播放：同开关切入 synced（替换 MET-1a 的“播放即 OFF”过渡门）。
                cancelFreeTimer()
                setMode(.synced)
                syncPump.start(meter: meter)
            case .synced:
                // 暂停恢复或重复 onChange：队列内幂等 resume，保留拍相位。
                syncPump.resume()
            case .off:
                // D4：停止/曲终后不跨会话自动记忆开关；off 时不自行启动。
                syncPump.stop()
            }
        case .paused:
            // paused 优先（含异常 (true,true)）：synced 冻结并保留 target/拍序号。
            if mode == .synced {
                syncPump.freeze()
            }
        case .stopped:
            // 曲终自然结束（空 noteId 后双 false）/手动停止/切歌/中断结束：立即关灯停轮询，
            // 不把曲终后仍增长的 slot 当有效位置。仅在非 off 时执行，保证重复回调幂等。
            if mode != .off {
                stop()
            }
        }
    }

    // MARK: - Private

    private func setMode(_ newMode: MetronomeMode) {
        mode = newMode
        isOn = (newMode != .off)
    }

    private static func clampBPM(_ value: Int) -> Int {
        min(240, max(40, value))
    }

    /// 构造 free 循环 timer。拍计数为闭包局部状态，不跨 MainActor/队列共享。
    private func makeFreeTimer(interval: TimeInterval,
                               beatsPerBar: Int,
                               startBeat: Int) -> DispatchSourceTimer {
        let t = DispatchSource.makeTimerSource(queue: timerQueue)
        var beat = startBeat
        t.schedule(
            deadline: .now() + interval,
            repeating: interval,
            leeway: .milliseconds(1)
        )
        t.setEventHandler {
            JazzMidiPlayer.shared.metronomeTick(accent: beat % beatsPerBar == 0)
            beat += 1
        }
        return t
    }

    private func cancelFreeTimer() {
        timer?.setEventHandler {}
        timer?.cancel()
        timer = nil
    }
}

// MARK: - Synced 轮询泵（队列封闭）
//
// 所有相位状态（state/meter/timer）只在 `queue` 内读写；对外方法仅向该队列异步派发。
// freeze 取消 timer 但保留 MetronomeBeatState；stop 才清空相位。
private final class MetronomeSyncPump {
    private let queue = DispatchQueue(
        label: "com.realimpro.metronome.sync",
        qos: .userInteractive
    )
    private var timer: DispatchSourceTimer?
    private var state: MetronomeBeatState?
    private var meter: MetronomeMeter = .fourFour

    // MARK: 对外（均为队列异步，MainActor 调用前已同步翻好 mode）

    func start(meter: MetronomeMeter) {
        queue.async { self.lockedStart(meter: meter) }
    }

    func resume() {
        queue.async { self.lockedResume() }
    }

    /// 暂停：取消 5ms 轮询，但保留 state（sessionID/targetSlot/拍序号/step）。
    func freeze() {
        queue.async { self.cancelTimer() }
    }

    /// 停止并清空相位（曲终/手动停止/离开页面）。
    func stop() {
        queue.async {
            self.cancelTimer()
            self.state = nil
        }
    }

    /// 暂停中点亮：基于冻结 slot 算好未来 target，但不启动 timer、不发声。
    func primePaused(meter: MetronomeMeter) {
        queue.async {
            self.meter = meter
            self.cancelTimer()
            let snap = JazzMidiPlayer.shared.playbackClockSnapshot()
            var st = self.state ?? MetronomeBeatState(
                sessionID: snap.sessionID,
                step: meter.slotsPerClick,
                beatsPerBar: meter.beatsPerBar
            )
            st.sessionID = snap.sessionID
            st.step = meter.slotsPerClick
            st.beatsPerBar = meter.beatsPerBar
            // 以非暂停推进一次仅用于对齐冻结位置的 target；忽略返回的 accent（暂停不发声）。
            let aligned = MetronomeSyncClock.advance(
                state: st, slot: snap.slot, sessionID: snap.sessionID, paused: false
            )
            self.state = aligned.state
        }
    }

    // MARK: 队列内实现

    private func lockedStart(meter: MetronomeMeter) {
        self.meter = meter
        let snap = JazzMidiPlayer.shared.playbackClockSnapshot()

        if var existing = state, existing.sessionID == snap.sessionID {
            existing.step = meter.slotsPerClick
            existing.beatsPerBar = meter.beatsPerBar
            state = existing
        } else {
            // 新会话或首次：不沿用旧 target。
            state = MetronomeBeatState(
                sessionID: snap.sessionID,
                step: meter.slotsPerClick,
                beatsPerBar: meter.beatsPerBar
            )
        }

        cancelTimer()
        advance(with: snap)   // 立即对齐一次（是否发声由容差与相位决定）
        scheduleTimer()
    }

    private func lockedResume() {
        // 幂等：timer 仍在跑则不重建，避免重复 5ms 源。
        guard timer == nil else { return }

        if state == nil {
            let snap = JazzMidiPlayer.shared.playbackClockSnapshot()
            state = MetronomeBeatState(
                sessionID: snap.sessionID,
                step: meter.slotsPerClick,
                beatsPerBar: meter.beatsPerBar
            )
        }
        scheduleTimer()
    }

    private func scheduleTimer() {
        let t = DispatchSource.makeTimerSource(queue: queue)
        t.schedule(
            deadline: .now() + 0.005,
            repeating: 0.005,
            leeway: .milliseconds(1)
        )
        t.setEventHandler { [weak self] in
            self?.tick()
        }
        timer = t
        t.resume()
    }

    private func tick() {
        advance(with: JazzMidiPlayer.shared.playbackClockSnapshot())
    }

    private func advance(with snap: JazzMidiPlayer.PlaybackClockSnapshot) {
        guard var st = state else { return }
        let result = MetronomeSyncClock.advance(
            state: st,
            slot: snap.slot,
            sessionID: snap.sessionID,
            paused: snap.paused
        )
        st = result.state
        state = st
        if let accent = result.accent {
            JazzMidiPlayer.shared.metronomeTick(accent: accent)
        }
    }

    private func cancelTimer() {
        timer?.setEventHandler {}
        timer?.cancel()
        timer = nil
    }
}
