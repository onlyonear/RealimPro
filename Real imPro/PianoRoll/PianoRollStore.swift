import SwiftUI
import Combine

/// 卷帘唯一状态源（主线程）。由 PadRootView 持有；不直接调用播放器，
/// 播放头 slot 由 Panel 轮询 `JazzMidiPlayer.currentPlaybackSlot()` 后经 tick 注入。
@MainActor
final class PianoRollStore: ObservableObject {

    @Published private(set) var timeline: PianoRollTimeline?
    @Published private(set) var activeSoloID: String?
    @Published private(set) var activeBackingIDs: Set<String> = []
    @Published var visibleTracks: Set<PianoRollTrack> = [.piano, .bass]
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
        backingNotes = PianoRollMirrorBuilder.makeBacking(snapshot)
        chordMarkers = PianoRollMirrorBuilder.makeChords(snapshot.segments)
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
    func tick(currentSlot: Double) {
        guard isPlaying, !isPaused, let tl = timeline, tl.totalSlots > 0 else { return }
        playheadSlot = min(max(0, currentSlot), Double(tl.totalSlots))
        updateActiveBackingWindow(head: playheadSlot, timeline: tl)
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

    /// 切歌/离开：清空整轴与代际。
    func reset() {
        token = nil
        timeline = nil
        soloNotes = []
        backingNotes = []
        chordMarkers = []
        measureCount = 0
        totalSlots = 0
        startIndex = 0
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
