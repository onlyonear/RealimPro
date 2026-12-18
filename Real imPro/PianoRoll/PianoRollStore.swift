import SwiftUI
import Combine

/// 卷帘唯一状态源（主线程）。由 PadRootView 持有；不直接调用播放器，
/// 播放头 slot 由 Panel 轮询 `JazzMidiPlayer.currentPlaybackSlot()` 后经 tick 注入。
@MainActor
final class PianoRollStore: ObservableObject {

    @Published private(set) var timeline: PianoRollTimeline?
    @Published private(set) var activeSoloID: String?
    @Published private(set) var activeBackingIDs: Set<String> = []
    // [M3-c] 默认 SOLO/PIANO/BASS 三轨全开；chip 可手动收窄，toggle 至少保留一轨。
    @Published var visibleTracks: Set<PianoRollTrack> = [.solo, .piano, .bass]
    @Published var followPlayhead: Bool = true
    @Published private(set) var playheadSlot: Double = 0
    @Published private(set) var isPlaying: Bool = false
    @Published private(set) var isPaused: Bool = false

    private var token: UUID?
    private var startIndex: Int = 0
    private var spm: Int = 480
    private var bpm: Double = 120
    private var measureCount: Int = 0
    private var totalSlots: Int = 0
    private var soloNotes: [PianoRollNote] = []
    private var backingNotes: [PianoRollNote] = []
    private var chordMarkers: [PianoRollChordMarker] = []
    /// [M3-a1] Trading 单遍镜像窗口 T（= 单遍 totalSlots）。
    /// 非 nil 表示当前为 Trading 单遍代际：伴奏/和弦只截取第一遍；普通完整多遍轴为 nil。
    private var tradingWindowSlots: Double?
    /// [M3-a2] Trading 传输是否由独立会话时钟驱动。
    /// true 期间：普通 Pad isPlaying/isPaused 裁决（resolveTransport）不得覆盖；
    /// 播放头由 `tradingSlotProvider` 经单遍折叠供给；自然结束保留末位、手动停止才归零。
    /// 普通 configureSolo / reset / 手动 stopTradingPlayback 关闭。
    private(set) var isTradingTransport = false
    /// [M3-a2] Trading 原始 slot 拉取出口（只读 Coordinator 桥，由 Pad 在每次 beginTrading 注入）。
    /// 闭包不持有本次 session/token/window，只动态读取长生命周期 Coordinator 的当前会话时钟。
    /// 返回 nil = 会话 clock 已停/拆除（结束末位由 finishTrading 显式写入，tick 不抢写 0）。
    /// [M3-a2.1] 会话级绑定：beginTrading 必填注入；configureSolo/stopTradingPlayback/reset 摘除，
    /// 下一次 beginTrading 重新注入，避免清空后缺源导致播放头钉在起始位。
    var tradingSlotProvider: (() -> Double?)?

    // MARK: 配置（三活播放入口，同一实参 + 同一 token）

    func configureSolo(
        solo: [GeneratedMeasure],
        startIndex rawStart: Int,
        bpm: Double,
        token: UUID
    ) {
        self.token = token
        self.bpm = bpm

        let firstSpm = solo.first?.slotsPerMeasure ?? 480
        let built = PianoRollMirrorBuilder.makeSolo(
            solo: solo,
            startIndex: rawStart,
            slotsPerMeasure: firstSpm
        )

        self.startIndex = built.startIndex
        self.spm = built.spm
        self.measureCount = built.measureCount
        self.totalSlots = built.totalSlots
        self.soloNotes = built.notes

        // 新播放代际：旧伴奏/和弦作废，等待同一调用栈随后到达的 backing snapshot。
        self.backingNotes = []
        self.chordMarkers = []
        // [M3-a1] 普通播放是完整（可能多遍）轴，不做 Trading 第一遍截取。
        self.tradingWindowSlots = nil
        // [M3-a2] 普通播放回到播放器 slot 与常规传输裁决；摘除当前 Trading 会话绑定（含时钟桥）。
        // [M3-a2.1] provider 清空后由下一次 beginTrading 显式重注，此处不保留上一会话桥。
        self.isTradingTransport = false
        self.tradingSlotProvider = nil

        self.playheadSlot = 0
        self.activeSoloID = nil
        self.activeBackingIDs = []
        self.isPlaying = true
        self.isPaused = false

        rebuildTimeline()

        #if DEBUG
        RollDiag.dumpSolo(solo: solo, start: built.startIndex, spm: built.spm,
                          bpm: bpm, token: token, totalSlots: built.totalSlots)
        #endif
    }

    func applyBacking(_ snapshot: PianoRollBackingSnapshot) {
        // 只接受当前播放代际；token=nil（非 Pad 调用/其他入口）不写入。
        guard let incoming = snapshot.token, incoming == token else {
            #if DEBUG
            print("[RollDiag] applyBacking REJECT snapToken=\(RollDiag.short(snapshot.token)) storeToken=\(RollDiag.short(token)) start=\(snapshot.startIndex)")
            #endif
            return
        }

        if snapshot.slotsPerMeasure > 0 { spm = snapshot.slotsPerMeasure }
        // [M3-a1] Trading 单遍代际只镜像第一遍窗口；普通轴 window=nil 全量。
        backingNotes = PianoRollMirrorBuilder.makeBacking(
            snapshot, windowSlots: tradingWindowSlots)
        chordMarkers = PianoRollMirrorBuilder.makeChords(
            snapshot.segments, windowSlots: tradingWindowSlots)
        rebuildTimeline()

        #if DEBUG
        RollDiag.dumpBacking(start: snapshot.startIndex, spm: spm,
                             piano: snapshot.piano, bass: snapshot.bass,
                             segments: snapshot.segments)
        #endif
    }

    private func rebuildTimeline() {
        timeline = PianoRollTimeline(
            totalSlots: totalSlots,
            slotsPerMeasure: spm,
            startIndex: startIndex,
            bpm: bpm,
            measureCount: measureCount,
            notes: soloNotes + backingNotes,
            chords: chordMarkers
        )
    }

    // MARK: - [M3-a1] Trading 单遍数据代际（不含时钟/传输状态，M3-a2 再接）

    /// Trading 会话启动时建立单遍轴并绑定 mirror token。
    /// - 与普通 `configureSolo` 的区别：Trading 伴奏是 N 遍复制数组，卷帘只镜像第一遍窗口，
    ///   且 SOLO 会随每轮 overlay 经 `replaceTradingSoloMeasures` 原地替换，不能反复 configure。
    /// - 本方法只建数据轴；不强制 `isPlaying=true`，播放头推进/暂停/结束语义由 M3-a2 接入。
    func beginTrading(token: UUID,
                      measures: [GeneratedMeasure],
                      bpm: Double,
                      slotProvider: @escaping () -> Double?) {
        self.token = token
        self.bpm = bpm

        let firstSpm = measures.first?.slotsPerMeasure ?? 480
        let built = PianoRollMirrorBuilder.makeSolo(
            solo: measures, startIndex: 0, slotsPerMeasure: firstSpm)

        self.startIndex = 0
        self.spm = built.spm
        self.measureCount = built.measureCount
        self.totalSlots = built.totalSlots
        self.soloNotes = built.notes

        // 伴奏/和弦等待同一 token 的 backing 快照；清空上一代残留。
        self.backingNotes = []
        self.chordMarkers = []
        self.tradingWindowSlots = Double(built.totalSlots)
        // [M3-a2.1] 会话级只读时钟桥与 token/单遍 window 同批显式绑定（调用方须在 coordinator.start 前）。
        // 必填参数保证 configureSolo/stop/reset 摘除旧桥后，每次 begin 都重新注入，杜绝缺源静默钉 0。
        self.tradingSlotProvider = slotProvider
        // [M3-a2] 进入 Trading 传输代际；运行/暂停态由 setTradingRunning/Paused 按
        // Coordinator 生命周期写入，begin 本身不臆造播放态。
        self.isTradingTransport = true

        self.playheadSlot = 0
        self.activeSoloID = nil
        self.activeBackingIDs = []

        rebuildTimeline()

        #if DEBUG
        print("[RollTrading] begin token=\(RollDiag.short(token)) bars=\(built.measureCount) spm=\(built.spm) total=\(built.totalSlots) bpm=\(bpm)")
        #endif
    }

    /// 每轮 overlay / live notation / 遍间骨架更新时，只替换 SOLO 块。
    ///
    /// 全有或全无（r2 §2.5）：小节数、每小节 slotsPerMeasure 必须与锁定单遍结构一致，
    /// 且当前处于 Trading 代际；任一不满足则整体拒绝、保留上一版完整 timeline，
    /// 不清伴奏/和弦/播放头。通过时保留 token、伴奏、和弦标记、播放头与暂停状态。
    func replaceTradingSoloMeasures(_ measures: [GeneratedMeasure]) {
        guard let window = tradingWindowSlots, window > 0 else {
            #if DEBUG
            print("[RollTrading] replace REJECT reason=notTradingGeneration count=\(measures.count)")
            #endif
            return
        }

        let newSpm = measures.first?.slotsPerMeasure ?? 0
        guard PianoRollTradingReplacementGate.allowed(
            newCount: measures.count,
            newSpm: newSpm,
            lockedCount: measureCount,
            lockedSpm: spm) else {
            #if DEBUG
            print("[RollTrading] replace REJECT reason=structureMismatch newCount=\(measures.count) lockedCount=\(measureCount) newSpm=\(newSpm) lockedSpm=\(spm)")
            #endif
            return
        }

        let built = PianoRollMirrorBuilder.makeSolo(
            solo: measures, startIndex: 0, slotsPerMeasure: spm)
        guard built.totalSlots == totalSlots else {
            #if DEBUG
            print("[RollTrading] replace REJECT reason=totalSlotsMismatch built=\(built.totalSlots) locked=\(totalSlots)")
            #endif
            return
        }

        soloNotes = built.notes
        rebuildTimeline()
    }

    // MARK: - [M3-a2] Trading 传输/高亮/结束生命周期

    /// 会话进入运行（Coordinator.isRunning true）：放行 tick 与 Panel 自动滚动门。
    func setTradingRunning() {
        guard isTradingTransport else { return }
        isPaused = false
        isPlaying = true
    }

    /// 暂停/恢复（Coordinator.isPaused 变化）：冻结播放头与活动高亮，不归零。
    func setTradingPaused(_ paused: Bool) {
        guard isTradingTransport else { return }
        if paused {
            isPaused = true
            isPlaying = false
        } else {
            isPaused = false
            isPlaying = true
        }
    }

    /// Trading 逐音高亮独立入口（镜像 TradingDisplay.highlightedNoteId）。
    /// - 空串（电脑回应段末回调 ""）只清活动 SOLO 块，**不**触发 endPlayback/resetHead；
    /// - 非 `note-` 前缀（其它内部 id）忽略；Trading 代际外不写入，避免污染普通播放。
    func setTradingHighlight(_ noteID: String) {
        guard isTradingTransport else { return }
        if noteID.isEmpty {
            activeSoloID = nil
            return
        }
        guard noteID.hasPrefix("note-") else { return }
        activeSoloID = noteID
    }

    /// 自然奏完：停推进、清活动高亮，但把播放头保留在末位（不闪回第 0 小节）。
    /// - Parameter finalRawSlot: 必须在会话 clock.stop() 前读取的原始 slot（多遍总长轴）。
    /// - 传输代际保持，以挡住结束瞬间 Pad 普通 isPlaying=false 的 resolveTransport 归零；
    ///   直到下一次 begin/configure/reset 或用户手动 stopTradingPlayback。
    func finishTrading(finalRawSlot: Double) {
        guard isTradingTransport else { return }
        isPlaying = false
        isPaused = false
        activeSoloID = nil
        activeBackingIDs = []
        if let window = tradingWindowSlots, window > 0 {
            playheadSlot = PianoRollTradingFold.finishedSlot(raw: finalRawSlot, window: window)
        }

        #if DEBUG
        print("[RollTrading] finish raw=\(String(format: "%.1f", finalRawSlot)) head=\(String(format: "%.1f", playheadSlot))")
        #endif
    }

    /// 手动停止 / 退出 Trading / 切组：按原逻辑停止跟随并把播放头归零；关闭 Trading 传输代际，
    /// 并摘除本次会话时钟桥（下一次 beginTrading 显式重注）。
    /// 静态块保留到下一次 begin/configure 或 reset。非 Trading 代际调用为 no-op（幂等）。
    func stopTradingPlayback(resetHead: Bool = true) {
        guard isTradingTransport else { return }
        isTradingTransport = false
        tradingSlotProvider = nil
        isPlaying = false
        isPaused = false
        activeSoloID = nil
        activeBackingIDs = []
        if resetHead { playheadSlot = 0 }
    }

    // MARK: 播放回调

    /// 接收 onNotePlay 的【原始 noteId】（在 Pad 任何 modulo/align 换算之前）。
    /// 空串=自然曲终；非 note- 前缀（Trading 等）容忍忽略。
    func receiveRawNoteID(_ noteID: String) {
        if noteID.isEmpty {
            endPlayback(resetHead: true)
            return
        }
        guard noteID.hasPrefix("note-") else { return }
        activeSoloID = noteID
    }

    /// Pad 传输态【合并裁决】。PadRoot 在 isPlaying/isPaused 变化后于同一
    /// MainActor runloop 末尾用最终 (playing,paused) 调用本方法。
    ///
    /// 为什么不能在单个 onChange 里即时判定：
    /// - 暂停按钮先写 isPaused=true 再写 isPlaying=false；
    /// - 恢复按钮先写 isPaused=false 再写 isPlaying=true，中间存在 (false,false)；
    /// - 暂停态按停止时 isPlaying 本就是 false，只有 isPaused 回落，isPlaying 边沿不触发。
    /// 延迟到状态提交后按最终值裁决，才能同时区分“恢复瞬态”和“暂停后停止”。
    func resolveTransport(playing: Bool, paused: Bool) {
        // [M3-a2] Trading 会话期间 Pad 自身 isPlaying/isPaused 恒为 false（独立传输），
        // 其 onChange 合并裁决不得把 Trading 播放头/高亮当普通曲终清掉。
        // Trading 的暂停/结束/停止由 setTradingPaused/finishTrading/stopTradingPlayback 显式驱动。
        guard !isTradingTransport else { return }
        if paused {
            // 暂停（Pad 通常同时把 isPlaying 置 false）：冻结播放头与活动高亮，不归零。
            isPaused = true
            isPlaying = false
        } else if playing {
            isPaused = false
            isPlaying = true
        } else {
            // 最终 false/false：停止 / 曲终状态回写 / 风格暂停分支 / 重新生成 / 切链路 / 切歌。
            // endPlayback 幂等；切歌 reset 后 timeline 为 nil，调用同样安全。
            endPlayback(resetHead: true)
        }
    }

    /// 30Hz 播放头推进。仅在播放且非暂停时由 View 调用。
    /// - Parameter currentSlot: 普通链路来自 `JazzMidiPlayer.currentPlaybackSlot()`；
    ///   Trading 传输代际忽略它，改读 `tradingSlotProvider` 的会话时钟并折叠进单遍窗口。
    func tick(currentSlot: Double) {
        guard isPlaying, !isPaused, let tl = timeline, tl.totalSlots > 0 else { return }

        let raw: Double
        if isTradingTransport {
            // clock 已停（自然结束/手动停止的拆除间隙）：不抢写 0，末位由 finish/stop 显式落定。
            guard let sessionSlot = tradingSlotProvider?() else { return }
            raw = sessionSlot
        } else {
            raw = currentSlot
        }

        let head: Double
        if isTradingTransport, let window = tradingWindowSlots, window > 0 {
            head = PianoRollTradingFold.runningSlot(raw: raw, window: window)
        } else {
            head = min(max(0, raw), Double(tl.totalSlots))
        }
        playheadSlot = head
        updateActiveBackingWindow(head: head, timeline: tl)
    }

    /// 曲终/手动停止/点谱跳转：结束跟随、清活动高亮；resetHead 时播放头归零。
    /// 静态块保留，直到下一次 configureSolo 或 reset。
    func endPlayback(resetHead: Bool) {
        isPlaying = false
        isPaused = false
        activeSoloID = nil
        activeBackingIDs = []
        if resetHead { playheadSlot = 0 }
    }

    /// 切歌/离开：清空整轴、传输代际与会话时钟桥（下一次 beginTrading 显式重注）。
    func reset() {
        token = nil
        timeline = nil
        soloNotes = []
        backingNotes = []
        chordMarkers = []
        measureCount = 0
        totalSlots = 0
        startIndex = 0
        tradingWindowSlots = nil
        isTradingTransport = false
        tradingSlotProvider = nil
        playheadSlot = 0
        activeSoloID = nil
        activeBackingIDs = []
        isPlaying = false
        isPaused = false
    }

    // MARK: UI 偏好

    func toggle(_ track: PianoRollTrack) {
        if visibleTracks.contains(track) {
            // 至少保留一轨，避免空白困惑。
            guard visibleTracks.count > 1 else { return }
            visibleTracks.remove(track)
        } else {
            visibleTracks.insert(track)
        }
        activeBackingIDs = []
    }

    func setFollow(_ on: Bool) { followPlayhead = on }

    // MARK: 伴奏时间窗高亮（近似，非音频事件）

    private func updateActiveBackingWindow(head: Double, timeline: PianoRollTimeline) {
        var ids = Set<String>()
        ids.reserveCapacity(8)
        for note in timeline.notes {
            guard note.track == .piano || note.track == .bass,
                  visibleTracks.contains(note.track) else { continue }
            if note.startSlot <= head, head < note.startSlot + note.durationSlots {
                ids.insert(note.id)
            }
        }
        activeBackingIDs = ids
    }
}

#if DEBUG
/// [M2-a] Roll “第 9 小节后空白”只读诊断。仅 DEBUG、仅播放前一次性/回调时打印，
/// 不参与调度、不改数据、不进入音频 sleep 路径。复现后回收 Xcode 控制台 `[RollDiag]`。
enum RollDiag {
    static func short(_ token: UUID?) -> String {
        token.map { String($0.uuidString.prefix(8)) } ?? "nil"
    }

    static func dumpSolo(
        solo: [GeneratedMeasure],
        start: Int,
        spm: Int,
        bpm: Double,
        token: UUID?,
        totalSlots: Int
    ) {
        let remaining = max(0, solo.count - start)
        print("[RollDiag] configure token=\(short(token)) start=\(start) soloCount=\(solo.count) remaining=\(remaining) spm=\(spm) bpm=\(bpm) totalSlots=\(totalSlots)")

        // 打印起播后前 16 小节明细（覆盖常见 8/12 小节段与“第 9 小节”边界）。
        let end = min(solo.count, start + 16)
        guard start < end else { return }

        for mIndex in start..<end {
            let m = solo[mIndex]
            var rests = 0
            var sounded = 0
            var unmapped = 0
            var beatsSum = 0.0

            for note in m.notes {
                beatsSum += RollDurationParser.beats(duration: note.duration, isTriplet: note.isTriplet)
                if note.isRest {
                    rests += 1
                } else if RollPitchMapping.midiNumber(from: note.pitch) == nil {
                    unmapped += 1
                } else {
                    sounded += 1
                }
            }

            let csFirst = m.chordSlots.first?.startSlot ?? -1
            let csLast = m.chordSlots.last?.startSlot ?? -1
            print(String(
                format: "[RollDiag]   m=%d chord='%@' spm=%d chordSlots=%d[%d..%d] notes=%d rest=%d sounded=%d unmapped=%d beats=%.2f",
                mIndex, m.chord, m.slotsPerMeasure, m.chordSlots.count, csFirst, csLast,
                m.notes.count, rests, sounded, unmapped, beatsSum
            ))
        }

        if solo.count > end {
            print("[RollDiag]   ... (\(solo.count - end) more measures omitted)")
        }
    }

    static func dumpBacking(
        start: Int,
        spm: Int,
        piano: [CompanionNote],
        bass: [CompanionNote],
        segments: [ChordSegment]
    ) {
        let segEnd = segments.map { Double($0.startSlot + $0.durationSlots) }.max() ?? 0
        let pianoEnd = piano.map { Double($0.startSlot + $0.durationSlots) }.max() ?? 0
        let bassEnd = bass.map { Double($0.startSlot + $0.durationSlots) }.max() ?? 0
        let emptyChord = segments.filter {
            $0.chord.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }.count

        let pianoChannels = piano.reduce(into: [UInt8: Int]()) { $0[$1.channel, default: 0] += 1 }
        let bassChannels = bass.reduce(into: [UInt8: Int]()) { $0[$1.channel, default: 0] += 1 }

        print("[RollDiag] applyBacking start=\(start) spm=\(spm) piano=\(piano.count)ch=\(pianoChannels) bass=\(bass.count)ch=\(bassChannels) seg=\(segments.count) emptyChord=\(emptyChord) segEnd=\(segEnd) pianoEnd=\(pianoEnd) bassEnd=\(bassEnd)")
    }
}
#endif
