import Foundation
import SwiftUI
import Combine

// MARK: - Trading / Coordinator（M2-10 UI 接入）
//
// 界面与 TradingSession 之间的协调层（ObservableObject）：
//   · 组装并持有 session / MIDI 输入 / 实时回听；
//   · 把会话状态桥接成 SwiftUI 可观察的 @Published 状态；
//   · 暴露设置面板需要的参数绑定；
//   · 传输控制（start/pause/resume/stop）由工具栏调用。
//
// 线程：所有 @Published 仅在主线程更新（session 的 onStateChange / onFinished 已保证主线程）。
// 所有回调闭包统一 [weak self]，避免 coordinator 与 session 之间的循环引用。
@MainActor
final class TradingCoordinator: ObservableObject {

    // MARK: 会话状态（只读，驱动工具栏三键与面板置灰）

    @Published private(set) var isRunning = false
    @Published private(set) var isPaused = false
    @Published private(set) var phase: TradingSession.State = .idle
    @Published private(set) var turnIndex = -1
    /// [C2c-1] 本次会话启动时锁定的传输/形状参数；teardown 后为 nil。
    /// 走带渲染只读这份不可变快照，不读运行中可能变化的 repeatCount/roadmap。
    @Published private(set) var transportConfig: TradingTransportConfiguration?

    /// [C2c-2] 启动 skeleton 的发声 onset 指纹（与 transportConfig 同生命周期）；teardown 置 nil。
    private(set) var chordFingerprint: TradingRoadmapFingerprint?
    /// [C2c-2] 会话单调 token：仅在 start 通过 guard 后内部递增，teardown 不重置。
    /// FollowModel 用它丢弃旧会话的延迟 tick；Pad 只读、不可指定。
    @Published private(set) var tradingSessionToken: UInt64 = 0

    // MARK: 面板参数（运行中置灰）

    @Published var userStarts = true
    @Published var countIn = true
    @Published var responseMode: TradingResponseMode = .modifyAndRectify
    @Published var grammarFile = "chord"
    @Published var transformMusician: String? = nil
    @Published var barsPerTurn = 4
    @Published var uiMode: TradingUIMode = .active
    /// Live Notation：用户弹奏时逐小节实时上屏（默认 false = 段末一次性，对齐 Java）
    @Published var liveNotation = false
    /// Passive 引擎选择（dl / grammar / grammarAndTransform）
    @Published var passiveEngine: TradingPassiveSession.PassiveEngine = .grammar
    /// Passive DL 模型选择（combination / GreatMoments）
    @Published var passiveLSTMModel: String = "combination"

    /// [Repeat] 重复遍数（1–5，默认 1）；由 ContentView 在会话启动前同步
    @Published var repeatCount: Int = 1

    // MARK: - [M3-a2] 卷帘传输生命周期桥（Pad 装配）

    /// 自然奏完：带出 clock 停止前的末 slot，卷帘保留末位（不闪回 0）。
    var onTradingNaturalFinish: ((Double) -> Void)?
    /// 运行中手动 stop()（停止按钮/切组/切歌）：卷帘按手动停止归零。
    /// 自然结束后的停止按钮因 isRunning 已 false 不经过 stop()，由 Pad 显式调卷帘停止。
    var onTradingManualStop: (() -> Void)?

    /// MIDI 输入设备连接状态（UI 显示用）
    @Published private(set) var midiDeviceSummary: String = "No MIDI device"

    /// Active / Passive 会话模式（Passive 第一档仅 Use Grammar 真响）。
    enum TradingUIMode { case active, passive }

    // MARK: 内部持有

    private var session: (any TradingSessionProtocol)?
    private var input: TradingMIDIInput?
    private var monitor: TradingMonitor?

    // MARK: 生命周期

    /// 启动一次 Trading 会话。
    /// - Parameters:
    ///   - roadmap: 伴奏和弦谱（当前 generatedSolo）
    ///   - bpm: 工具栏全局速度（启动时锁定）
    ///   - slotsPerBar: 每小节 slot（4/4=480，3/4=360）
    func start(roadmap: [GeneratedMeasure], bpm: Int, slotsPerBar: Int, style: String,
               chordFingerprint: TradingRoadmapFingerprint? = nil,
               mirrorToken: UUID? = nil) {
        guard !isRunning, !roadmap.isEmpty else { return }   // [fix157] 空 roadmap 不启动，杜绝空白卡死

        // [C2c-2] guard 通过后、创建 session 前递增会话 token；失败启动不消耗 token。
        tradingSessionToken &+= 1

        let input = TradingMIDIInput()
        input.start()
        input.onDevicesChanged = { [weak self] devices in
            let connected = devices.filter { !$0.isOffline }
            if connected.isEmpty {
                self?.midiDeviceSummary = "No MIDI device"
            } else {
                self?.midiDeviceSummary = connected.map(\.name).joined(separator: ", ")
            }
        }
        // 初始化：start() 时设备已在线，不会触发 setup-changed 通知，手动刷一次 UI
        input.onDevicesChanged?(input.availableDevices())
        let monitor = TradingMonitor(program: 66)

        let baseTurns = max(1, roadmap.count / barsPerTurn)   // 单遍轮数：36 小节 / 4 = 9 轮
        let maxTurns = baseTurns * repeatCount               // [Repeat] 放大到 N 遍

        // [C2c-1] 启动瞬间 latch 不可变传输配置（roadmapCount=实际 skeleton 单遍小节数，
        // 不用 selectedSong.measures 替代）；引擎类别供头像裁决，避免把残留 grammarFile
        // 当作默认 Modify/Repeat/DL 的发声来源。
        let lockedEngine = Self.avatarEngine(
            uiMode: uiMode,
            responseMode: responseMode,
            passiveEngine: passiveEngine)
        transportConfig = TradingTransportConfiguration(
            roadmapCount: roadmap.count,
            slotsPerBar: slotsPerBar,
            barsPerTurn: max(1, barsPerTurn),
            repeatCount: max(1, repeatCount),
            baseTurns: baseTurns,
            countInBars: countIn ? 1 : 0,
            userStarts: userStarts,
            engine: lockedEngine)
        self.chordFingerprint = chordFingerprint

        let session: any TradingSessionProtocol
        switch uiMode {
        case .active:
            let config = TradingSession.Config(
                bpm: Double(bpm),
                barsPerTurn: barsPerTurn,
                countInBars: countIn ? 1 : 0,
                maxTurns: maxTurns,
                baseMaxTurns: baseTurns,
                repeatCount: repeatCount,
                slotsPerBar: slotsPerBar,
                userStarts: userStarts,
                clickEnabled: countIn,
                style: style,
                responseMode: responseMode,
                grammarFile: grammarFile,
                transformMusician: transformMusician,
                liveNotation: liveNotation,
                mirrorToken: mirrorToken)
            session = TradingSession(config: config)
        case .passive:
            let cfg = TradingPassiveSession.Config(
                bpm: Double(bpm),
                barsPerTurn: max(1, barsPerTurn),
                countInBars: countIn ? 1 : 0,
                maxTurns: maxTurns,
                baseMaxTurns: baseTurns,
                repeatCount: repeatCount,
                slotsPerBar: slotsPerBar,
                userStarts: userStarts,
                clickEnabled: countIn,
                style: style,
                grammarFile: grammarFile,
                transformMusician: transformMusician,
                passiveEngine: passiveEngine,
                lstmModelName: passiveLSTMModel,
                liveNotation: liveNotation,
                mirrorToken: mirrorToken)
            session = TradingPassiveSession(config: cfg)
        }

        session.onStateChange = { [weak self] newPhase, idx, _ in
            self?.phase = newPhase
            self?.turnIndex = idx
        }
        session.onFinished = { [weak self] finalSlot in
            self?.handleFinished(finalSlot: finalSlot)
        }
        session.start(roadmap: roadmap, input: input, monitor: monitor)

        self.session = session
        self.input = input
        self.monitor = monitor
        self.isRunning = true
        self.isPaused = false
    }

    /// 暂停：时钟、伴奏、电脑回应、回听一起冻结。
    func pause() {
        guard isRunning, !isPaused else { return }
        session?.pause()
        isPaused = true
    }

    /// 恢复：从暂停位置精确接着走。
    func resume() {
        guard isRunning, isPaused else { return }
        session?.resume()
        isPaused = false
    }

    /// 手动停止：终止会话并清回原谱。
    func stop() {
        guard isRunning else { return }
        session?.stop()
        teardownLocal()
        // [M3-a2] 通知卷帘这是手动停止：归零播放头（区别于自然结束保留末位）。
        onTradingManualStop?()
        TradingDisplay.shared.clearHighlight()
    }

    /// [C2c-1] 走带高频拉取出口（由叶子 TimelineView 每帧调用，不走 @Published）。
    /// - 未运行 / 已拆除：nil，UI 整体移除 marker；
    /// - 自然结束到主线程 teardown 之间 clock 已停：session 返回 nil，UI 保留末位或隐藏，
    ///   绝不把停止态当作 slot 0 闪回首小节；
    /// - 暂停：isRunning 仍为 true，返回冻结 slot，HUD 另显 Paused。
    func tradingTransportSlot() -> Double? {
        guard isRunning else { return nil }
        return session?.currentTransportSlot()
    }

    // MARK: 私有

    /// 自然结束：先把末 slot 交给卷帘保留末位，再复位 Coordinator 运行状态与累积谱。
    private func handleFinished(finalSlot: Double) {
        onTradingNaturalFinish?(finalSlot)
        teardownLocal()
    }

    private func teardownLocal() {
        monitor?.stop()
        input?.stop()
        session = nil
        input = nil
        monitor = nil
        isRunning = false
        isPaused = false
        phase = .idle
        turnIndex = -1
        transportConfig = nil
        // [C2c-2] 清指纹但保留单调递增的 tradingSessionToken，避免新旧会话 token 碰撞。
        chordFingerprint = nil
    }

    /// [C2c-1] 按 Active/Passive 实际发声引擎裁决头像类别。
    /// 默认 Modify/Rectify、Repeat、DL 等模式不得读取残留 grammarFile 显示大师。
    private static func avatarEngine(
        uiMode: TradingUIMode,
        responseMode: TradingResponseMode,
        passiveEngine: TradingPassiveSession.PassiveEngine
    ) -> TradingAvatarEngine {
        switch uiMode {
        case .active:
            switch responseMode {
            case .repeatMode:         return .activeRepeat
            case .repeatAndRectify:   return .activeRepeatAndRectify
            case .modifyAndRectify:   return .activeModifyAndRectify
            case .useGrammar:         return .activeGrammar
            case .useTransform:       return .activeTransform
            }
        case .passive:
            switch passiveEngine {
            case .dl:                  return .passiveDL
            case .grammar:             return .passiveGrammar
            case .grammarAndTransform: return .passiveGrammarAndTransform
            }
        }
    }
}
