import Foundation
import Combine

// MARK: - MET-1a 节拍器调度引擎（free 模式）
//
// 范围：未播放时的独立循环打拍 + 低力度发声。播放同步（对齐 currentPlaybackSlot、
// 暂停保相位、曲终/重播状态机）属于 MET-1b，本类不读播放时钟、不持有播放 Task。
//
// 调度写法与 TradingSession.scheduleClicks 一致：专用串行队列上的 DispatchSourceTimer，
// 拍计数为 timer 事件闭包内的局部变量；UI 态（isOn/bpm/meter）由 MainActor 持有。
// 发声走 JazzMidiPlayer.metronomeTick，与既有 Trading 后台 click 一样可从 timer 队列调用。

@MainActor
final class MetronomeEngine: ObservableObject {
    static let shared = MetronomeEngine()

    @Published private(set) var isOn = false
    private(set) var bpm: Int = 120
    private(set) var meter: MetronomeMeter = .fourFour

    private let timerQueue = DispatchQueue(
        label: "com.realimpro.metronome.timer",
        qos: .userInteractive
    )
    private var timer: DispatchSourceTimer?

    private init() {}

    /// 开启 free 打拍。调用方必须先确认传输处于空闲（未播放且未暂停）。
    func start(bpm: Int, meter: MetronomeMeter) {
        let clamped = Self.clampBPM(bpm)
        self.bpm = clamped
        self.meter = meter
        isOn = true

        // 采样器懒加载内部有主线程同步保护，先在 MainActor 完成，
        // 避免 timer 队列首次触发时执行 DispatchQueue.main.sync（一轮 P2-5）。
        JazzMidiPlayer.shared.enableClick()

        cancelTimer()
        let interval = meter.beatIntervalSeconds(bpm: clamped)
        let beatsPerBar = meter.beatsPerBar

        // 立即一声强拍；timer 首次 deadline 为完整间隔，避免双强拍（二轮 P2-2）。
        JazzMidiPlayer.shared.metronomeTick(accent: true)
        let t = makeTimer(interval: interval, beatsPerBar: beatsPerBar, startBeat: 1)
        timer = t
        t.resume()
    }

    /// 停止。幂等；不依赖 JazzMidiPlayer.stop()（它不清 clickSampler）。
    func stop() {
        isOn = false
        cancelTimer()
    }

    /// 运行中变速/换拍号；未运行时仅更新待生效配置。
    /// MET-1a 重建 timer 时轻微相位/间隔重置可接受，精确相位预调度留给 MET-1b/MET-2。
    func update(bpm: Int? = nil, meter: MetronomeMeter? = nil) {
        if let bpm { self.bpm = Self.clampBPM(bpm) }
        if let meter { self.meter = meter }
        guard isOn else { return }

        let interval = self.meter.beatIntervalSeconds(bpm: self.bpm)
        let beatsPerBar = self.meter.beatsPerBar
        cancelTimer()
        let t = makeTimer(interval: interval, beatsPerBar: beatsPerBar, startBeat: 0)
        timer = t
        t.resume()
    }

    // MARK: - Private

    private static func clampBPM(_ value: Int) -> Int {
        min(240, max(40, value))
    }

    /// 构造循环 timer。拍计数为闭包局部状态，不跨 MainActor/队列共享（二轮 P1-3）。
    private func makeTimer(interval: TimeInterval,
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

    private func cancelTimer() {
        timer?.setEventHandler {}
        timer?.cancel()
        timer = nil
    }
}
