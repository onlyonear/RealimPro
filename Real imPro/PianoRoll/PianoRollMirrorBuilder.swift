import Foundation

// [M3-a1] 第一遍窗口截取/clamp 的无依赖纯数学（harness 直接提取本区段编译）。
// 只作用于卷帘镜像模型：不修改 CompanionNote / ChordSegment 与真实音频时长。
enum PianoRollWindowClip {
    /// 把 [start, start+duration) 截到窗口 [0, window)。
    /// - start >= window 或非正时长：nil（窗口外，丢弃）；
    /// - 跨右界长音：duration 缩短到 window-start（clamp 镜像块，不改音频）。
    static func clipped(start rawStart: Double,
                        duration rawDuration: Double,
                        window: Double) -> (start: Double, duration: Double)? {
        guard window > 0, rawStart < window, rawDuration > 0 else { return nil }
        let end = min(rawStart + rawDuration, window)
        let duration = end - rawStart
        guard duration > 0 else { return nil }
        return (rawStart, duration)
    }
}

// [M3-a1] Trading 累积谱 SOLO 替换的全有或全无结构门（等长常拍号、0 起播、单遍）。
enum PianoRollTradingReplacementGate {
    static func allowed(newCount: Int, newSpm: Int,
                        lockedCount: Int, lockedSpm: Int) -> Bool {
        lockedCount > 0 && lockedSpm > 0
            && newCount == lockedCount
            && newSpm == lockedSpm
    }
}

// [M3-a2] Trading 会话时钟（可能含 count-in 负 slot 与 N 遍总长轴）→ 卷帘单遍窗口播放头。
// 仅服务卷帘，不迁移/影响 chord mapper（C6b/C7/C6b.2 已验收逻辑不动）。
enum PianoRollTradingFold {
    /// 运行中：count-in 负 slot 钳到 0；正式段按单遍窗口 T 取模，遍边界自然回到下一遍起点 0。
    static func runningSlot(raw: Double, window T: Double) -> Double {
        guard T > 0 else { return max(0, raw) }
        if raw <= 0 { return 0 }
        let m = raw.truncatingRemainder(dividingBy: T)
        return min(max(m, 0), T)
    }

    /// 自然结束：在 clock.stop() 前取到的末 slot。
    /// - 走完至少一整遍（raw >= T，含多遍末点）：保留窗口末位 T，避免整遍边界取模成 0 闪回第一小节；
    /// - 单遍内提前结束（0 < raw < T）：保留真实末位置；
    /// - count-in/异常非正：0。
    static func finishedSlot(raw: Double, window T: Double) -> Double {
        guard T > 0 else { return max(0, raw) }
        if raw <= 0 { return 0 }
        if raw >= T { return T }
        return raw
    }
}

/// 纯函数镜像构建：solo 切片 / backing / chord segments → 卷帘模型。
/// 不持有状态、不调用播放器、不二次生成伴奏。
enum PianoRollMirrorBuilder {

    static func clampStart(_ start: Int, count: Int) -> Int {
        guard count > 0 else { return 0 }
        return max(0, min(start, count - 1))
    }

    /// Solo 块。
    /// - 小节起点使用 `relBar * spm` 固定网格（与 buildChordSegments 的 j*globalSpm 同源），
    ///   小节内按 math 时值累加；每小节重置位置，避免解析误差跨小节累积。
    /// - 休止符也参与节拍累加（播放器在休止分支同样 `currentBeatPosition += mathDuration`），
    ///   但不生成可见块。
    /// - id 与播放器一致：`note-<全局mIndex>-<完整枚举vIndex>`。
    static func makeSolo(
        solo: [GeneratedMeasure],
        startIndex rawStart: Int,
        slotsPerMeasure rawSpm: Int
    ) -> (notes: [PianoRollNote], measureCount: Int, totalSlots: Int, startIndex: Int, spm: Int) {

        let spm = rawSpm > 0 ? rawSpm : 480
        let start = clampStart(rawStart, count: solo.count)
        let remaining = max(0, solo.count - start)
        var notes: [PianoRollNote] = []
        notes.reserveCapacity(remaining * 12)

        for relBar in 0..<remaining {
            let mIndex = start + relBar
            let measure = solo[mIndex]
            let barStartSlot = relBar * spm
            var positionBeats = 0.0

            for (vIndex, note) in measure.notes.enumerated() {
                let beats = RollDurationParser.beats(
                    duration: note.duration,
                    isTriplet: note.isTriplet
                )
                let startSlot = Double(barStartSlot) + positionBeats * 120.0

                if !note.isRest,
                   let midi = RollPitchMapping.midiNumber(from: note.pitch),
                   beats > 0 {
                    notes.append(
                        PianoRollNote(
                            id: "note-\(mIndex)-\(vIndex)",
                            track: .solo,
                            startSlot: startSlot,
                            durationSlots: max(1.0, beats * 120.0),
                            midi: midi,
                            velocity: 80,
                            sourceMeasure: mIndex
                        )
                    )
                }
                positionBeats += beats
            }
        }

        return (notes, remaining, remaining * spm, start, spm)
    }

    /// 伴奏块：PIANO=通道1，BASS=通道2（防御过滤）。
    /// - Parameter windowSlots: [M3-a1] Trading 单遍窗口 T；非 nil 时只镜像 `startSlot < T`
    ///   的第一遍内容，跨右界长音在卷帘模型内 clamp；id 保留原始数组索引，不重新编号。
    ///   普通多遍完整轴传 nil，行为与历史一致。
    static func makeBacking(_ snapshot: PianoRollBackingSnapshot,
                            windowSlots: Double? = nil) -> [PianoRollNote] {
        let spm = snapshot.slotsPerMeasure > 0 ? snapshot.slotsPerMeasure : 480
        var out: [PianoRollNote] = []
        out.reserveCapacity(snapshot.piano.count + snapshot.bass.count)

        for (i, n) in snapshot.piano.enumerated() where n.channel == 1 {
            let rawStart = Double(n.startSlot)
            let rawDuration = Double(max(1, n.durationSlots))
            let start: Double
            let duration: Double
            if let windowSlots {
                guard let c = PianoRollWindowClip.clipped(
                    start: rawStart, duration: rawDuration, window: windowSlots) else { continue }
                start = c.start; duration = c.duration
            } else {
                start = rawStart; duration = rawDuration
            }
            out.append(
                PianoRollNote(
                    id: "roll-piano-\(i)",
                    track: .piano,
                    startSlot: start,
                    durationSlots: duration,
                    midi: Int(n.midiPitch),
                    velocity: Int(n.volume),
                    sourceMeasure: snapshot.startIndex + Int(start / Double(spm))
                )
            )
        }

        for (i, n) in snapshot.bass.enumerated() where n.channel == 2 {
            let rawStart = Double(n.startSlot)
            let rawDuration = Double(max(1, n.durationSlots))
            let start: Double
            let duration: Double
            if let windowSlots {
                guard let c = PianoRollWindowClip.clipped(
                    start: rawStart, duration: rawDuration, window: windowSlots) else { continue }
                start = c.start; duration = c.duration
            } else {
                start = rawStart; duration = rawDuration
            }
            out.append(
                PianoRollNote(
                    id: "roll-bass-\(i)",
                    track: .bass,
                    startSlot: start,
                    durationSlots: duration,
                    midi: Int(n.midiPitch),
                    velocity: Int(n.volume),
                    sourceMeasure: snapshot.startIndex + Int(start / Double(spm))
                )
            )
        }

        return out
    }

    /// 和弦条直接镜像播放器 ChordSegment，不重新解析 chordSlots。
    /// - Parameter windowSlots: [M3-a1] Trading 单遍窗口；非 nil 时截取第一遍并 clamp 末段，
    ///   id 保留原始 segment 索引。普通轴传 nil。
    static func makeChords(_ segments: [ChordSegment],
                           windowSlots: Double? = nil) -> [PianoRollChordMarker] {
        segments.enumerated().compactMap { idx, seg in
            let rawStart = Double(seg.startSlot)
            let rawDuration = Double(max(1, seg.durationSlots))
            let start: Double
            let duration: Double
            if let windowSlots {
                guard let c = PianoRollWindowClip.clipped(
                    start: rawStart, duration: rawDuration, window: windowSlots) else { return nil }
                start = c.start; duration = c.duration
            } else {
                start = rawStart; duration = rawDuration
            }
            return PianoRollChordMarker(
                id: "chord-\(idx)",
                label: seg.chord,
                startSlot: start,
                durationSlots: duration
            )
        }
    }
}
