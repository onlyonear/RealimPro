import Combine
import Foundation

/// 编辑器回听对播放器的最小依赖。生产环境由 JazzMidiPlayer.shared 实现，
/// 探针可注入 mock 验证回调屏蔽与播放状态，不触发真实音频。
protocol LickPlaybackTransport: AnyObject {
    var onNotePlay: ((String) -> Void)? { get set }
    var onExternalPlaybackChange: ((Bool, Bool) -> Void)? { get set }

    func playWithAccompaniment(
        solo: [GeneratedMeasure],
        bpm: Double,
        style: String,
        startMeasure: Int,
        externalAnchorNs: UInt64?
    )
    func pause()
    func resume()
    func stop()
    func switchInstrument(_ instrument: SoloInstrument)
}

/// Lick 编辑器内的独立回听控制器。
///
/// 关键隔离规则：
/// - 编辑器打开期间临时接管单例播放器回调，不向 PadRootView 的主谱高亮/播放态闭包转发；
/// - detach 时恢复进入前保存的回调；
/// - 打开编辑器前主曲已由 PadRootView 停止，退出编辑器不自动恢复主曲；
/// - 不传 externalAnchorNs，因此不接入 Trading 时钟域。
@MainActor
final class LickPlaybackController: ObservableObject {
    @Published private(set) var isPlaying = false
    @Published private(set) var isPaused = false
    @Published var playbackErrorMessage: String?
    /// 当前发声事件身份（瞬态视图值）；nil 表示无高亮。暂停保留，停止/退出/曲末清空。
    @Published private(set) var playingEventID: UUID?

    /// 由 Workbench 注入当前草稿快照；闭包弱持有 ViewModel，避免控制器延长编辑器生命周期。
    var documentProvider: (() -> LickEditorDocument?)?

    private let transport: LickPlaybackTransport
    /// 进入编辑器前的全局乐器快照；detach 时恢复，避免污染主曲/其他 Lick。
    private let originalInstrument: SoloInstrument
    /// 本帧播放计划：小节旋律 + 与播放器回调下标对齐的事件身份表；每次 play() 用最新快照重建。
    private var playbackPlan: LickPlaybackAdapter.PlaybackPlan?
    private var savedNotePlay: ((String) -> Void)?
    private var savedExternalPlaybackChange: ((Bool, Bool) -> Void)?
    private var isInterceptingCallbacks = false
    private var sessionStarted = false

    /// 注入的伴奏风格 rawValue（`sty:xxx`）；缺省回退 swing。onChange 跟随热刷新。
    private var styleRawValue: String

    init(transport: LickPlaybackTransport,
         styleRawValue: String = "sty:swing",
         originalInstrument: SoloInstrument = .piano) {
        self.transport = transport
        self.styleRawValue = styleRawValue.isEmpty ? "sty:swing" : styleRawValue
        self.originalInstrument = originalInstrument
    }

    /// 打开编辑器期间切风格时由 Host/Workbench 透传热刷新持有值。
    func updateStyle(_ raw: String) {
        styleRawValue = raw.isEmpty ? "sty:swing" : raw
    }

    /// 编辑器内切换乐器即时转发回听；不改动 attach/detach 的进入前快照恢复。
    func switchToInstrument(_ instrument: SoloInstrument) {
        transport.switchInstrument(instrument)
    }

    /// 文档当前乐器；缺失/非法回退 Piano。
    private var documentInstrument: SoloInstrument {
        documentProvider?()?.score.resolvedInstrument ?? .piano
    }

    /// 开始屏蔽主视图回调。可在编辑器 onAppear 调用；重复调用不会重复保存。
    func attach() {
        guard !isInterceptingCallbacks else { return }
        savedNotePlay = transport.onNotePlay
        savedExternalPlaybackChange = transport.onExternalPlaybackChange

        transport.onNotePlay = { [weak self] note in
            Task { @MainActor in
                self?.handleNotePlay(note)
            }
        }
        transport.onExternalPlaybackChange = { [weak self] playing, paused in
            Task { @MainActor in
                self?.handleExternalPlaybackChange(playing: playing, paused: paused)
            }
        }

        transport.switchInstrument(documentInstrument)
        isInterceptingCallbacks = true
    }

    /// 停止编辑器回听并恢复进入前的主视图回调。
    func detach() {
        // 先恢复进入前全局音色（协议不抛，异常路径也不跳过），再停回听、恢复回调。
        transport.switchInstrument(originalInstrument)
        stop()

        guard isInterceptingCallbacks else { return }
        transport.onNotePlay = savedNotePlay
        transport.onExternalPlaybackChange = savedExternalPlaybackChange
        savedNotePlay = nil
        savedExternalPlaybackChange = nil
        isInterceptingCallbacks = false
    }

    func togglePlayPause() {
        if isPlaying {
            pause()
        } else if isPaused {
            resume()
        } else {
            play()
        }
    }

    func play() {
        attach()
        playbackErrorMessage = nil

        guard let document = documentProvider?() else {
            playbackErrorMessage = "The lick is no longer available."
            return
        }

        let plan: LickPlaybackAdapter.PlaybackPlan
        do {
            plan = try LickPlaybackAdapter.playbackPlan(for: document)
        } catch {
            playbackErrorMessage = "This lick contains an unsupported duration, pitch, or chord."
            return
        }

        guard !plan.measures.isEmpty else {
            playbackErrorMessage = "This lick has no measures to play."
            return
        }

        playbackPlan = plan
        sessionStarted = true
        isPlaying = true
        isPaused = false

        // 用注入的全局当前风格、从第 0 小节开始、不传 externalAnchorNs。
        transport.playWithAccompaniment(
            solo: plan.measures,
            bpm: Double(document.tempo),
            style: styleRawValue,
            startMeasure: 0,
            externalAnchorNs: nil
        )
    }

    func pause() {
        guard sessionStarted else { return }
        transport.pause()
        isPlaying = false
        isPaused = true
    }

    func resume() {
        guard sessionStarted else {
            play()
            return
        }
        transport.resume()
        isPlaying = true
        isPaused = false
    }

    func stop() {
        guard sessionStarted || isPlaying || isPaused else { return }
        transport.stop()
        resetTransientState()
        sessionStarted = false
    }

    /// 编辑动作发生时调用；暂停态编辑也必须停止，不能恢复到旧快照。
    func stopForEditing() {
        guard sessionStarted || isPlaying || isPaused else { return }
        stop()
    }

    private func handleNotePlay(_ note: String) {
        // 旋律轨自然结束时发送空 note id。同分支清空当前事件高亮，避免曲末残留（N3）；
        // 保留 sessionStarted，使随后的编辑仍会显式 stop 以取消残留伴奏任务。
        if note.isEmpty {
            isPlaying = false
            isPaused = false
            playingEventID = nil
            return
        }
        // P2：命中计划才写；rest 占位枚身份为 nil，越界/畸形串不更新，保留上一音高亮。
        if let eventID = Self.resolveEventID(plan: playbackPlan, noteID: note) {
            playingEventID = eventID
        }
    }

    /// 解析播放器回调 `note-<mIndex>-<vIndex>` 到本帧计划的事件身份；格式/下标越界返回 nil。
    /// 纯静态函数不触碰 actor 状态，nonisolated 便于探针同步验证串→身份映射。
    nonisolated static func resolveEventID(plan: LickPlaybackAdapter.PlaybackPlan?, noteID: String) -> UUID? {
        guard let plan = plan else { return nil }
        let parts = noteID.split(separator: "-").map(String.init)
        guard parts.count == 3, parts[0] == "note",
              let measureIndex = Int(parts[1]),
              let noteIndex = Int(parts[2]),
              measureIndex >= 0, measureIndex < plan.eventIDByMeasure.count,
              noteIndex >= 0, noteIndex < plan.eventIDByMeasure[measureIndex].count else {
            return nil
        }
        return plan.eventIDByMeasure[measureIndex][noteIndex]
    }

    private func handleExternalPlaybackChange(playing: Bool, paused: Bool) {
        isPlaying = playing
        isPaused = paused

        if playing {
            sessionStarted = true
        } else if paused {
            sessionStarted = true
        } else {
            sessionStarted = false
        }
    }

    private func resetTransientState() {
        isPlaying = false
        isPaused = false
        playingEventID = nil
        playbackPlan = nil
    }
}
