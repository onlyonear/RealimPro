import Foundation

/// Lick 录入器的可持久化草稿/乐谱模型。
///
/// 所有时间均为从乐曲起点计算的全局 tick（PPQ=120，4/4 小节 = 480）。
/// 这是编辑器自己的稳定模型；不要复用每次启动都会变化的 GeneratedNote.id。
struct LickScore: Codable, Equatable {
    static let ticksPerQuarter = 120
    static let ticksPer44Measure = 480
    static let supportedTimeSignature = "4/4"
    /// 12 等音调（黑键降号归一）：12 大调 + 12 关系小调。
    /// 小调 fifths 与其关系大调一致；调号 alter 表由 JS 渲染层按关系大调查表。
    static let supportedKeyFifths: [String: Int] = [
        // 大调：升号圈
        "C": 0, "G": 1, "D": 2, "A": 3, "E": 4, "B": 5,
        // 大调：降号圈
        "F": -1, "Bb": -2, "Eb": -3, "Ab": -4, "Db": -5, "Gb": -6,
        // 小调：关系大调同号数
        "Am": 0, "Em": 1, "Bm": 2, "F#m": 3, "C#m": 4, "G#m": 5,
        "Dm": -1, "Gm": -2, "Cm": -3, "Fm": -4, "Bbm": -5, "Ebm": -6
    ]

    var formatVersion: Int = 1
    var title: String
    var composer: String
    var keyName: String
    var timeSignature: String = LickScore.supportedTimeSignature
    var tempo: Int
    var measures: [LickMeasure]
    /// 独奏乐器 rawValue（`SoloInstrument.rawValue`），默认 Piano；旧档缺键解码兜底 "piano"。
    var instrument: String = "piano"

    init(formatVersion: Int = 1,
         title: String = "Untitled Lick",
         composer: String = "User Lick",
         keyName: String = "C",
         timeSignature: String = LickScore.supportedTimeSignature,
         tempo: Int = 120,
         measures: [LickMeasure],
         instrument: String = "piano") {
        self.formatVersion = formatVersion
        self.title = title
        self.composer = composer
        self.keyName = keyName
        self.timeSignature = timeSignature
        self.tempo = tempo
        self.measures = measures
        self.instrument = instrument
    }

    /// 解析到现有乐器枚举；非法/缺失存档值回退 Piano，不崩。
    var resolvedInstrument: SoloInstrument {
        SoloInstrument(rawValue: instrument) ?? .piano
    }

    // MARK: - Codable（手写：既有 7 键全保留，instrument 缺键兜底 piano）

    enum CodingKeys: String, CodingKey {
        case formatVersion, title, composer, keyName, timeSignature, tempo, measures, instrument
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        formatVersion = try c.decodeIfPresent(Int.self, forKey: .formatVersion) ?? 1
        title = try c.decode(String.self, forKey: .title)
        composer = try c.decode(String.self, forKey: .composer)
        keyName = try c.decode(String.self, forKey: .keyName)
        timeSignature = try c.decodeIfPresent(String.self, forKey: .timeSignature) ?? LickScore.supportedTimeSignature
        tempo = try c.decode(Int.self, forKey: .tempo)
        measures = try c.decode([LickMeasure].self, forKey: .measures)
        instrument = try c.decodeIfPresent(String.self, forKey: .instrument) ?? "piano"
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(formatVersion, forKey: .formatVersion)
        try c.encode(title, forKey: .title)
        try c.encode(composer, forKey: .composer)
        try c.encode(keyName, forKey: .keyName)
        try c.encode(timeSignature, forKey: .timeSignature)
        try c.encode(tempo, forKey: .tempo)
        try c.encode(measures, forKey: .measures)
        try c.encode(instrument, forKey: .instrument)
    }

    func keyFifths() throws -> Int {
        guard timeSignature == LickScore.supportedTimeSignature else {
            throw LickContractError.unsupportedTimeSignature(timeSignature)
        }
        guard let fifths = LickScore.supportedKeyFifths[keyName] else {
            throw LickContractError.unsupportedKey(keyName)
        }
        return fifths
    }

    /// 结构与时间线校验。允许事件之间存在空隙，Writer 会用休止符补齐；禁止重叠和越界。
    func validate() throws {
        guard !measures.isEmpty else {
            throw LickContractError.emptyScore
        }
        guard (40...240).contains(tempo) else {
            throw LickContractError.invalidTempo(tempo)
        }
        _ = try keyFifths()

        for (index, measure) in measures.enumerated() {
            let measureStart = index * LickScore.ticksPer44Measure
            let measureEnd = measureStart + LickScore.ticksPer44Measure

            guard measure.startTick == measureStart else {
                throw LickContractError.invalidMeasureStart(
                    index: index,
                    expected: measureStart,
                    actual: measure.startTick
                )
            }

            let sortedEvents = measure.events.sorted { $0.startTick < $1.startTick }
            if sortedEvents.map(\.startTick) != measure.events.map(\.startTick) {
                throw LickContractError.eventsNotSorted(measure: index)
            }

            var lastEnd = measureStart

            for event in measure.events {
                let durationTicks = try event.duration.ticks()
                let endTick = event.startTick + durationTicks

                guard event.startTick >= measureStart, endTick <= measureEnd else {
                    throw LickContractError.eventOutsideMeasure(
                        measure: index,
                        startTick: event.startTick,
                        endTick: endTick,
                        measureStart: measureStart,
                        measureEnd: measureEnd
                    )
                }
                guard event.startTick >= lastEnd else {
                    throw LickContractError.overlappingEvents(
                        measure: index,
                        tick: event.startTick
                    )
                }

                if event.kind == .note {
                    guard event.pitch != nil else {
                        throw LickContractError.missingPitch(measure: index, tick: event.startTick)
                    }
                    try event.pitch?.validate()
                } else if event.pitch != nil {
                    throw LickContractError.restHasPitch(measure: index, tick: event.startTick)
                }

                lastEnd = endTick
            }

            var chordTicks = Set<Int>()
            for chord in measure.chords {
                guard chord.startTick >= measureStart, chord.startTick < measureEnd else {
                    throw LickContractError.chordOutsideMeasure(
                        measure: index,
                        tick: chord.startTick
                    )
                }
                if !chordTicks.insert(chord.startTick).inserted {
                    throw LickContractError.duplicateChordPosition(
                        measure: index,
                        tick: chord.startTick
                    )
                }
                // 重新解析，防止 Codable 绕过成员构造器产生不一致字段。
                let reparsed = try LickChord(startTick: chord.startTick, symbol: chord.symbol)
                guard reparsed.rootStep == chord.rootStep,
                      reparsed.rootAlter == chord.rootAlter,
                      reparsed.musicXMLKind == chord.musicXMLKind,
                      reparsed.bassStep == chord.bassStep,
                      reparsed.bassAlter == chord.bassAlter else {
                    throw LickContractError.inconsistentChordModel(chord.symbol)
                }
                // S2.5 解耦：和弦可独立挂在空拍，不要求同拍存在事件或处于小节起点。
            }
        }

        // Tie 配对是跨小节的全局关系，不搭逐小节循环（lastEnd 每小节重置）。
        try LickScore.validateTieForwardAcrossMeasures(self)
    }

    /// 全曲时间序配对校验 `tieForward`：同音高、首尾相接、有后继；rest 不得带标志，
    /// 末音不得带 forward。跨小节相接要求前音 endTick == 小节末、后音 startTick == 下一小节首。
    static func validateTieForwardAcrossMeasures(_ score: LickScore) throws {
        // 全曲事件按绝对 startTick 扁平排序（小节顺序 + 小节内升序）。
        var flat: [(measureIndex: Int, event: LickEvent)] = []
        for (mi, measure) in score.measures.enumerated() {
            for event in measure.events {
                flat.append((mi, event))
            }
        }
        flat.sort { $0.event.startTick < $1.event.startTick }

        for (index, entry) in flat.enumerated() {
            let event = entry.event
            guard event.tieForward == true else { continue }

            // 首音必须是 note。
            guard event.kind == .note, let pitch = event.pitch else {
                throw LickContractError.invalidTie(
                    measure: entry.measureIndex, tick: event.startTick,
                    reason: "tie start must be a note with pitch"
                )
            }

            guard index + 1 < flat.count else {
                throw LickContractError.invalidTie(
                    measure: entry.measureIndex, tick: event.startTick,
                    reason: "tie start has no following note"
                )
            }
            let next = flat[index + 1].event

            guard next.kind == .note, let nextPitch = next.pitch else {
                throw LickContractError.invalidTie(
                    measure: entry.measureIndex, tick: event.startTick,
                    reason: "tie target must be a note"
                )
            }
            guard nextPitch.midi == pitch.midi else {
                throw LickContractError.invalidTie(
                    measure: entry.measureIndex, tick: event.startTick,
                    reason: "tie target pitch differs"
                )
            }

            let eventEnd = try event.endTick()
            guard eventEnd == next.startTick else {
                throw LickContractError.invalidTie(
                    measure: entry.measureIndex, tick: event.startTick,
                    reason: "tie notes are not adjacent (gap or overlap)"
                )
            }

            // 跨小节相接的网格边界校验：前音结束于小节末，后音始于下一小节首。
            let measureEnd = (entry.measureIndex + 1) * LickScore.ticksPer44Measure
            if eventEnd == measureEnd {
                let nextMeasureStart = (entry.measureIndex + 1) * LickScore.ticksPer44Measure
                guard next.startTick == nextMeasureStart else {
                    throw LickContractError.invalidTie(
                        measure: entry.measureIndex, tick: event.startTick,
                        reason: "cross-measure tie does not align to barline"
                    )
                }
            }
        }
    }
}

struct LickMeasure: Codable, Equatable, Identifiable {
    /// 段落双竖线标记值：小节末画 light-light 细双竖线；nil = 默认细线。可选字段，旧档缺键解码 nil。
    static let barTypeDouble = "double"

    var id: UUID
    var startTick: Int
    var chords: [LickChord]
    var events: [LickEvent]
    /// 小节末尾小节线类型：`barTypeDouble` = light-light 双竖线；nil = 默认细线。纯谱面装饰，不进守恒校验。
    var endBarType: String?

    init(id: UUID = UUID(),
         startTick: Int,
         chords: [LickChord] = [],
         events: [LickEvent] = [],
         endBarType: String? = nil) {
        self.id = id
        self.startTick = startTick
        self.chords = chords
        self.events = events
        self.endBarType = endBarType
    }
}

struct LickEvent: Codable, Equatable, Identifiable {
    enum Kind: String, Codable {
        case note
        case rest
    }

    var id: UUID
    var kind: Kind
    var startTick: Int
    var duration: LickDuration
    var pitch: LickPitch?
    /// 单向延音线标志：true 表示本音与时间序下一相邻同音高、首尾相接的 note 相连；
    /// 终点不在后继音上重复存标志。可选类型，旧档缺键解码为 nil。
    var tieForward: Bool?

    init(id: UUID = UUID(),
         kind: Kind,
         startTick: Int,
         duration: LickDuration,
         pitch: LickPitch? = nil,
         tieForward: Bool? = nil) {
        self.id = id
        self.kind = kind
        self.startTick = startTick
        self.duration = duration
        self.pitch = pitch
        self.tieForward = tieForward
    }

    static func note(startTick: Int,
                     duration: LickDuration,
                     pitch: LickPitch,
                     id: UUID = UUID()) -> LickEvent {
        LickEvent(id: id, kind: .note, startTick: startTick, duration: duration, pitch: pitch)
    }

    static func rest(startTick: Int,
                     duration: LickDuration,
                     id: UUID = UUID()) -> LickEvent {
        LickEvent(id: id, kind: .rest, startTick: startTick, duration: duration, pitch: nil)
    }

    func endTick() throws -> Int {
        let durationTicks = try duration.ticks()
        return startTick + durationTicks
    }
}

/// P1 常用爵士和弦标记。复杂扩展音/alter 留到后续；输入层应先用
/// `MusicXMLChordMapper.resolvable(_:)` 做即时校验。
struct LickChord: Codable, Equatable, Identifiable {
    var id: UUID
    var startTick: Int
    var symbol: String
    var rootStep: String
    var rootAlter: Int
    var musicXMLKind: String
    var bassStep: String?
    var bassAlter: Int?

    init(id: UUID = UUID(), startTick: Int, symbol: String) throws {
        self.id = id
        self.startTick = startTick
        self.symbol = symbol.trimmingCharacters(in: .whitespacesAndNewlines)

        let parts = self.symbol.split(separator: "/", maxSplits: 1).map(String.init)
        guard let body = parts.first, !body.isEmpty else {
            throw LickContractError.invalidChordSymbol(symbol)
        }

        let parsedRoot = try LickChord.parseRoot(body)
        guard let resolved = ChordSymbolMapper.resolve(body) else {
            throw LickContractError.unsupportedChordSuffix(symbol)
        }

        self.rootStep = parsedRoot.step
        self.rootAlter = parsedRoot.alter
        self.musicXMLKind = LickChord.kindForCanonical(resolved.canonical)

        if parts.count == 2 {
            let bass = try LickChord.parseRoot(parts[1])
            self.bassStep = bass.step
            self.bassAlter = bass.alter
        } else {
            self.bassStep = nil
            self.bassAlter = nil
        }
    }

    private struct ParsedRoot {
        let step: String
        let alter: Int
        let consumedLength: Int
    }

    private static func parseRoot(_ text: String) throws -> ParsedRoot {
        let chars = Array(text)
        guard let first = chars.first,
              ["C", "D", "E", "F", "G", "A", "B"].contains(String(first).uppercased()) else {
            throw LickContractError.invalidChordSymbol(text)
        }

        var alter = 0
        var length = 1
        if chars.count > 1 {
            if chars[1] == "#" {
                alter = 1
                length = 2
            } else if chars[1] == "b" {
                alter = -1
                length = 2
            }
        }
        return ParsedRoot(step: String(first).uppercased(), alter: alter, consumedLength: length)
    }

    /// 宽表 canonical → MusicXML `<kind>` 归并。
    ///
    /// 宽表含基础三/七/九/六/sus 族，以及 quartal/power/bass/blues/10/11 等
    /// 特殊族；这些无对应基础 kind，按保守原则归入最近三/七和弦族。`<degree>`
    /// 扩展/变音序列本轮不建模（留二期）；归并结果确定性、非空、合法。
    private static let legalMusicXMLKinds: Set<String> = [
        "major", "minor", "augmented", "diminished", "diminished-seventh",
        "half-diminished", "dominant", "dominant-ninth", "dominant-11th",
        "dominant-13th", "major-seventh", "major-ninth", "major-11th",
        "major-13th", "minor-seventh", "minor-ninth", "minor-11th",
        "minor-13th", "minor-major-seventh", "minor-sixth", "major-sixth",
        "suspended-fourth", "suspended-second", "augmented-seventh", "power"
    ]

    /// [M-E1b] 由 MusicXML lead sheet 导出模块（LeadSheetChordSymbol）复用，
    /// 与 Lick 录入/校验保持同一套 canonical→MusicXML kind 归并，避免复制映射表。
    static func kindForCanonical(_ canonical: String) -> String {
        // 减七 / 减三
        if canonical == "Co7" || canonical == "Co7M7" || canonical == "CoM7" { return "diminished-seventh" }
        if canonical == "Co" { return "diminished" }
        // 半减
        if canonical == "Cm7b5" || canonical == "Cm9b5" || canonical == "Cm11b5" { return "half-diminished" }
        // sus2 / sus4
        if canonical == "CMsus2" { return "suspended-second" }
        if canonical.contains("sus") { return "suspended-fourth" }
        // 五和弦
        if canonical == "C5" { return "power" }

        // minor 族（Cm 前缀；CmM* 为 minor-major）
        if canonical.hasPrefix("CmM") { return "minor-major-seventh" }
        if canonical.hasPrefix("Cm") {
            if canonical == "Cm6" || canonical == "Cm69" { return "minor-sixth" }
            if canonical == "Cm9" || canonical == "Cm9#5" { return "minor-ninth" }
            if canonical == "Cm11" || canonical == "Cm11#5" { return "minor-11th" }
            if canonical == "Cm13" { return "minor-13th" }
            if canonical.contains("7") { return "minor-seventh" }
            return "minor"
        }

        // major 族（CM 前缀）
        if canonical.hasPrefix("CM") {
            if canonical == "CM#5" || canonical == "CM#5add9" { return "augmented" }
            if canonical.hasPrefix("CM7") { return "major-seventh" }
            if canonical.hasPrefix("CM9") { return "major-ninth" }
            if canonical.hasPrefix("CM13") { return "major-13th" }
            if canonical.hasPrefix("CM6") { return "major-sixth" }
            return "major"
        }

        // dominant 族（C7/C9/C11/C13 及变体）
        if canonical.hasPrefix("C9") { return "dominant-ninth" }
        if canonical.hasPrefix("C11") { return "dominant-11th" }
        if canonical.hasPrefix("C13") { return "dominant-13th" }
        if canonical.hasPrefix("C7") { return "dominant" }

        // 特殊兜底（C4/CBass/CNote/CBlues/C10/Caddb9/Csus24/C69#11 等）→ major 保守
        return "major"
    }
}

enum LickContractError: Error, Equatable, CustomStringConvertible {
    case unsupportedTimeSignature(String)
    case unsupportedKey(String)
    case invalidTempo(Int)
    case emptyScore
    case invalidMeasureStart(index: Int, expected: Int, actual: Int)
    case eventsNotSorted(measure: Int)
    case eventOutsideMeasure(measure: Int, startTick: Int, endTick: Int, measureStart: Int, measureEnd: Int)
    case overlappingEvents(measure: Int, tick: Int)
    case missingPitch(measure: Int, tick: Int)
    case restHasPitch(measure: Int, tick: Int)
    case chordOutsideMeasure(measure: Int, tick: Int)
    case duplicateChordPosition(measure: Int, tick: Int)
    case chordWithoutNotePosition(measure: Int, tick: Int)
    case inconsistentChordModel(String)
    case invalidDuration(String)
    case unsupportedDuration(String)
    case fractionalDuration(base: String, dots: Int, tuplet: String, numerator: Int, denominator: Int)
    case invalidPitchSpell(step: String, alter: Int, octave: Int)
    case pitchOutOfRange(Int)
    case pitchOutsideP1Range(Int)
    case pitchMidiMismatch(midi: Int, recomputed: Int)
    case invalidNaturalPitch(Int)
    case unsupportedAccidental(String)
    case invalidChordSymbol(String)
    case unsupportedChordSuffix(String)
    case unsupportedGap(measure: Int, ticks: Int)
    case invalidTie(measure: Int, tick: Int, reason: String)

    var description: String {
        switch self {
        case .unsupportedTimeSignature(let value):
            return "P1 仅支持 4/4，收到 \(value)"
        case .unsupportedKey(let value):
            return "不支持的调号 \(value)；仅支持 12 等音调大调/小调"
        case .invalidTempo(let value):
            return "速度超出 40...240：\(value)"
        case .emptyScore:
            return "乐谱没有小节"
        case .invalidMeasureStart(let index, let expected, let actual):
            return "第 \(index + 1) 小节 startTick 应为 \(expected)，实际 \(actual)"
        case .eventsNotSorted(let measure):
            return "第 \(measure + 1) 小节事件未按 startTick 排序"
        case .eventOutsideMeasure(let measure, let start, let end, let mStart, let mEnd):
            return "第 \(measure + 1) 小节事件越界：\(start)-\(end)，小节范围 \(mStart)-\(mEnd)"
        case .overlappingEvents(let measure, let tick):
            return "第 \(measure + 1) 小节在 \(tick) 处存在重叠事件"
        case .missingPitch(let measure, let tick):
            return "第 \(measure + 1) 小节 \(tick) 处音符缺少音高"
        case .restHasPitch(let measure, let tick):
            return "第 \(measure + 1) 小节 \(tick) 处休止符不应带音高"
        case .chordOutsideMeasure(let measure, let tick):
            return "第 \(measure + 1) 小节和弦位置越界：\(tick)"
        case .duplicateChordPosition(let measure, let tick):
            return "第 \(measure + 1) 小节 \(tick) 处有重复和弦"
        case .chordWithoutNotePosition(let measure, let tick):
            return "第 \(measure + 1) 小节和弦位置 \(tick) 没有对应音符/小节起点"
        case .inconsistentChordModel(let symbol):
            return "和弦 Codable 字段与 symbol 不一致：\(symbol)"
        case .invalidDuration(let value):
            return "非法时值：\(value)"
        case .unsupportedDuration(let value):
            return "当前导入链不支持该时值：\(value)"
        case .fractionalDuration(let base, let dots, let tuplet, let numerator, let denominator):
            return "时值产生分数 tick：\(base), dots=\(dots), tuplet=\(tuplet), \(numerator)/\(denominator)"
        case .invalidPitchSpell(let step, let alter, let octave):
            return "非法音高拼写：\(step) alter=\(alter) octave=\(octave)"
        case .pitchOutOfRange(let midi):
            return "MIDI 超出 0...127：\(midi)"
        case .pitchOutsideP1Range(let midi):
            return "音高超出录入范围 A2-G6：MIDI \(midi)"
        case .pitchMidiMismatch(let midi, let recomputed):
            return "MIDI \(midi) 与拼写计算值 \(recomputed) 不一致"
        case .invalidNaturalPitch(let midi):
            return "黑键音高不能使用还原号：MIDI \(midi)"
        case .unsupportedAccidental(let value):
            return "P1 不支持重升/重降输入：\(value)"
        case .invalidChordSymbol(let value):
            return "无法解析和弦标记：\(value)"
        case .unsupportedChordSuffix(let value):
            return "P1 暂不支持该和弦后缀：\(value)"
        case .unsupportedGap(let measure, let ticks):
            return "第 \(measure + 1) 小节有无法用标准休止组合补齐的空隙：\(ticks) ticks"
        case .invalidTie(let measure, let tick, let reason):
            return "第 \(measure + 1) 小节 \(tick) 处延音线非法：\(reason)"
        }
    }
}
