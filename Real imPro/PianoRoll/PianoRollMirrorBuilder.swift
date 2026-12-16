import Foundation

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
    static func makeBacking(_ snapshot: PianoRollBackingSnapshot) -> [PianoRollNote] {
        let spm = snapshot.slotsPerMeasure > 0 ? snapshot.slotsPerMeasure : 480
        var out: [PianoRollNote] = []
        out.reserveCapacity(snapshot.piano.count + snapshot.bass.count)

        for (i, n) in snapshot.piano.enumerated() where n.channel == 1 {
            out.append(
                PianoRollNote(
                    id: "roll-piano-\(i)",
                    track: .piano,
                    startSlot: Double(n.startSlot),
                    durationSlots: Double(max(1, n.durationSlots)),
                    midi: Int(n.midiPitch),
                    velocity: Int(n.volume),
                    sourceMeasure: snapshot.startIndex + n.startSlot / spm
                )
            )
        }

        for (i, n) in snapshot.bass.enumerated() where n.channel == 2 {
            out.append(
                PianoRollNote(
                    id: "roll-bass-\(i)",
                    track: .bass,
                    startSlot: Double(n.startSlot),
                    durationSlots: Double(max(1, n.durationSlots)),
                    midi: Int(n.midiPitch),
                    velocity: Int(n.volume),
                    sourceMeasure: snapshot.startIndex + n.startSlot / spm
                )
            )
        }

        return out
    }

    /// 和弦条直接镜像播放器 ChordSegment，不重新解析 chordSlots。
    static func makeChords(_ segments: [ChordSegment]) -> [PianoRollChordMarker] {
        segments.enumerated().map { idx, seg in
            PianoRollChordMarker(
                id: "chord-\(idx)",
                label: seg.chord,
                startSlot: Double(seg.startSlot),
                durationSlots: Double(max(1, seg.durationSlots))
            )
        }
    }
}
