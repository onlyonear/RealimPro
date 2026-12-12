import Foundation

/// 将 Lick 编辑器草稿快照转换为现有 JazzMidiPlayer 可消费的瞬态旋律小节。
///
/// 该类型不接触播放器、不持久化结果，也不复用 `GeneratedNote.id` 作为草稿身份。
/// 时间口径与 L0 一致：PPQ=120，4/4 小节为 480 slots。
enum LickPlaybackAdapter {
    struct RestToken: Equatable {
        let ticks: Int
        let duration: String
        let tuplet: String  // "none" | "t3" | "t5"
        var isTriplet: Bool { tuplet == "t3" }
    }

    /// 与 LickMusicXMLWriter / LickRhythmGuidance 支持的休止硬币集合保持一致。
    /// B2 不改冻结的 L0 Writer；后续可抽共享纯函数消除这份双写。
    static let restTokens: [RestToken] = [
        RestToken(ticks: 480, duration: "w", tuplet: "none"),
        RestToken(ticks: 360, duration: "hd", tuplet: "none"),
        RestToken(ticks: 240, duration: "h", tuplet: "none"),
        RestToken(ticks: 180, duration: "qd", tuplet: "none"),
        RestToken(ticks: 160, duration: "h_t3", tuplet: "t3"),
        RestToken(ticks: 120, duration: "q", tuplet: "none"),
        RestToken(ticks: 96, duration: "q_t5", tuplet: "t5"),
        RestToken(ticks: 90, duration: "8d", tuplet: "none"),
        RestToken(ticks: 80, duration: "q_t3", tuplet: "t3"),
        RestToken(ticks: 60, duration: "8", tuplet: "none"),
        RestToken(ticks: 48, duration: "8_t5", tuplet: "t5"),
        RestToken(ticks: 45, duration: "16d", tuplet: "none"),
        RestToken(ticks: 40, duration: "8_t3", tuplet: "t3"),
        RestToken(ticks: 30, duration: "16", tuplet: "none"),
        RestToken(ticks: 24, duration: "16_t5", tuplet: "t5"),
        RestToken(ticks: 20, duration: "16_t3", tuplet: "t3"),
        RestToken(ticks: 15, duration: "32", tuplet: "none")
    ]

    /// 播放计划：瞬态旋律小节 + 与 notes 等长同序的事件身份表。
    /// 索引对齐播放器回调 `note-<mIndex>-<vIndex>`；rest 占位枚记 nil，
    /// 发声枚记对应 `LickEvent.id`（N2：不复用 GeneratedNote 新生成的 UUID）。
    struct PlaybackPlan {
        var measures: [GeneratedMeasure]
        var eventIDByMeasure: [[UUID?]]
    }

    static func playbackPlan(for document: LickEditorDocument) throws -> PlaybackPlan {
        try document.score.validate()

        // 全曲时间序配对延音线（含相邻小节跨小节），按 eventID 对齐 GeneratedNote，
        // 不机械取每小节末/首非 rest 音（小节尾可能有占位 rest，R1）。
        let tieSets = tiePairSets(document.score)

        var measures: [GeneratedMeasure] = []
        var eventIDByMeasure: [[UUID?]] = []

        try document.score.measures.enumerated().forEach { measureIndex, measure in
            let measureStart = measureIndex * LickScore.ticksPer44Measure
            let measureEnd = measureStart + LickScore.ticksPer44Measure

            var notes: [GeneratedNote] = []
            var noteIDs: [UUID?] = []
            var noteIndexByTick: [Int: Int] = [:]
            var cursor = measureStart

            func appendRestTokens(forGapTo targetTick: Int) throws {
                let gap = targetTick - cursor
                guard gap >= 0 else {
                    throw LickContractError.overlappingEvents(
                        measure: measureIndex,
                        tick: targetTick
                    )
                }

                for token in try decomposeGap(gap, measureIndex: measureIndex) {
                    noteIndexByTick[cursor] = notes.count
                    notes.append(
                        GeneratedNote(
                            pitch: "C/4",
                            tag: .unknown,
                            isRest: true,
                            duration: token.duration,
                            isTriplet: token.isTriplet
                        )
                    )
                    noteIDs.append(nil)
                    cursor += token.ticks
                }
            }

            for event in measure.events {
                try appendRestTokens(forGapTo: event.startTick)

                noteIndexByTick[event.startTick] = notes.count
                let duration = durationToken(for: event.duration)

                switch event.kind {
                case .rest:
                    notes.append(
                        GeneratedNote(
                            pitch: "C/4",
                            tag: .unknown,
                            isRest: true,
                            duration: duration.token,
                            isTriplet: duration.isTriplet
                        )
                    )
                    noteIDs.append(nil)
                case .note:
                    guard let pitch = event.pitch else {
                        throw LickContractError.missingPitch(
                            measure: measureIndex,
                            tick: event.startTick
                        )
                    }
                    var note = GeneratedNote(
                        pitch: try playbackPitchString(pitch),
                        tag: .unknown,
                        isRest: false,
                        duration: duration.token,
                        isTriplet: duration.isTriplet
                    )
                    if tieSets.start.contains(event.id) { note.isTieStart = true }
                    if tieSets.end.contains(event.id) { note.isTieEnd = true }
                    notes.append(note)
                    noteIDs.append(event.id)
                }

                cursor = try event.endTick()
            }

            try appendRestTokens(forGapTo: measureEnd)

            let sortedChords = measure.chords.sorted { $0.startTick < $1.startTick }
            let chordSlots: [(chord: String, startSlot: Int)] = sortedChords.map { chord in
                (chord: chord.symbol, startSlot: chord.startTick - measureStart)
            }
            let chordAnnotations: [(chord: String, noteIndex: Int)] = sortedChords.map { chord in
                // 空拍和弦无同拍音符：就近归并到不晚于该 tick 的最近占位 rest/音符；无前例归 0。
                let noteIndex: Int
                if let hit = noteIndexByTick[chord.startTick] {
                    noteIndex = hit
                } else if let prior = noteIndexByTick.keys.filter({ $0 <= chord.startTick }).max(),
                          let priorIndex = noteIndexByTick[prior] {
                    noteIndex = priorIndex
                } else {
                    noteIndex = 0
                }
                return (chord: chord.symbol, noteIndex: noteIndex)
            }

            measures.append(GeneratedMeasure(
                chord: sortedChords.first?.symbol ?? "",
                notes: notes,
                chordAnnotations: chordAnnotations,
                sectionName: nil,
                slotsPerMeasure: LickScore.ticksPer44Measure,
                chordSlots: chordSlots
            ))
            eventIDByMeasure.append(noteIDs)
        }

        return PlaybackPlan(measures: measures, eventIDByMeasure: eventIDByMeasure)
    }

    /// 兼容旧调用点：仅返回瞬态旋律小节（身份表见 `playbackPlan(for:)`）。
    static func measures(for document: LickEditorDocument) throws -> [GeneratedMeasure] {
        try playbackPlan(for: document).measures
    }

    static func decomposeGap(_ gapTicks: Int, measureIndex: Int) throws -> [RestToken] {
        guard gapTicks >= 0 else {
            throw LickContractError.unsupportedGap(measure: measureIndex, ticks: gapTicks)
        }
        if gapTicks == 0 { return [] }

        // DP 记录每个 tick 最后选用的硬币；硬币按大到小排列，因此同等可行时优先长休止。
        var previousCoinTicks = [Int?](repeating: nil, count: gapTicks + 1)
        previousCoinTicks[0] = 0

        for value in 1...gapTicks {
            for token in restTokens where token.ticks <= value {
                if previousCoinTicks[value - token.ticks] != nil {
                    previousCoinTicks[value] = token.ticks
                    break
                }
            }
        }

        guard previousCoinTicks[gapTicks] != nil else {
            throw LickContractError.unsupportedGap(measure: measureIndex, ticks: gapTicks)
        }

        let tokenByTicks = Dictionary(uniqueKeysWithValues: restTokens.map { ($0.ticks, $0) })
        var result: [RestToken] = []
        var remaining = gapTicks

        while remaining > 0 {
            guard let coinTicks = previousCoinTicks[remaining],
                  let token = tokenByTicks[coinTicks] else {
                throw LickContractError.unsupportedGap(measure: measureIndex, ticks: remaining)
            }
            result.append(token)
            remaining -= coinTicks
        }

        return result
    }

    /// 全曲时间序配对延音线，返回 start/stop 两端的 eventID 集合（含相邻小节跨小节）。
    private static func tiePairSets(_ score: LickScore) -> (start: Set<UUID>, end: Set<UUID>) {
        var flat: [(event: LickEvent, endTick: Int?)] = []
        for measure in score.measures {
            for event in measure.events {
                flat.append((event, try? event.endTick()))
            }
        }
        flat.sort { $0.event.startTick < $1.event.startTick }

        var startIDs: Set<UUID> = []
        var endIDs: Set<UUID> = []
        for index in 0..<flat.count {
            guard flat[index].event.tieForward == true, index + 1 < flat.count else { continue }
            let current = flat[index].event
            let next = flat[index + 1].event
            guard current.kind == .note, let currentPitch = current.pitch,
                  next.kind == .note, let nextPitch = next.pitch,
                  nextPitch.midi == currentPitch.midi,
                  let currentEnd = flat[index].endTick,
                  currentEnd == next.startTick else { continue }
            startIDs.insert(current.id)
            endIDs.insert(next.id)
        }
        return (startIDs, endIDs)
    }

    static func durationToken(for duration: LickDuration) -> (token: String, isTriplet: Bool, tuplet: String) {
        let base: String
        switch duration.base {
        case .whole: base = "w"
        case .half: base = "h"
        case .quarter: base = "q"
        case .eighth: base = "8"
        case .sixteenth: base = "16"
        case .thirtySecond: base = "32"
        }

        var token = base
        if duration.dots == 1 {
            token.append("d")
        }
        let tuplet: String
        switch duration.tuplet {
        case .none: tuplet = "none"
        case .triplet:
            tuplet = "t3"
            token.append("_t3")
        case .quintuplet:
            tuplet = "t5"
            token.append("_t5")
        }
        return (token, duration.tuplet == .triplet, tuplet)
    }

    /// 播放器只支持 #/b 拼写；重升/重降在 convertPitchToMidi 中会回退 C，因此这里显式失败。
    static func playbackPitchString(_ pitch: LickPitch) throws -> String {
        let accidental: String
        switch pitch.alter {
        case -1:
            accidental = "b"
        case 0:
            accidental = ""
        case 1:
            accidental = "#"
        default:
            throw LickContractError.unsupportedAccidental(
                "\(pitch.step) alter=\(pitch.alter)"
            )
        }
        return "\(pitch.step)\(accidental)/\(pitch.octave)"
    }
}
