import Foundation

/// [M-E1b] 把 `GeneratedMeasure` 切片为可直接写 MusicXML 的单声部原子序列。
///
/// 关键口径（见 `M-E1b_v3落码裁定` 与两轮外审）：
/// - 逐**原始音符/休止**切片，绝不把两个和弦点之间的所有音符合并成总时长，
///   以免丢失音高、grace、tie 与连音信息；
/// - 新和弦挂在边界后的第一个原子；
/// - 常规附点硬币与 `_t3/_t5` 连音路径分流，避免把三连音八分 40 slots 错拆成 30+10；
/// - 切片原子线性连 tie；grace 只挂来源音首原子；休止不写 tie；
/// - slot<0 直接失败；slot==spm 归下一小节（仅警告）；slot>spm 跳过并报告；
/// - 明显时长溢出（超容差）失败，不生成看似成功但错拍的文件。
enum LeadSheetSlicer {
    /// 累加/取整归一容差（slots；divisions=120 时 12 slots = 0.1 个四分拍）。
    static let durationToleranceSlots = 12

    static func slice(_ measures: [GeneratedMeasure]) throws
        -> (models: [LeadSheetMeasureModel], report: LeadSheetExportReport) {
        guard !measures.isEmpty else { throw LeadSheetExportError.emptyMeasures }

        var report = LeadSheetExportReport()
        var models: [LeadSheetMeasureModel] = []
        models.reserveCapacity(measures.count)

        for (index, measure) in measures.enumerated() {
            models.append(try sliceMeasure(measure, index: index, report: &report))
        }

        report.measureCount = models.count
        report.atomCount = models.reduce(0) { $0 + $1.atoms.count }
        report.harmonyCount = models.reduce(0) { acc, m in
            acc + m.atoms.reduce(0) { $0 + ($1.harmony == nil ? 0 : 1) }
        }
        report.tieCount = models.reduce(0) { acc, m in
            acc + m.atoms.reduce(0) { $0 + ($1.tieOut ? 1 : 0) }
        }
        report.graceCount = models.reduce(0) { acc, m in
            acc + m.atoms.reduce(0) { $0 + $1.grace.count }
        }
        return (models, report)
    }

    // MARK: - 单小节

    private struct Span {
        var start: Int
        var dur: Int
        var note: GeneratedNote? // nil = 小节末补尾休止
    }

    private static func sliceMeasure(_ measure: GeneratedMeasure,
                                     index: Int,
                                     report: inout LeadSheetExportReport) throws
        -> LeadSheetMeasureModel {
        let spm = measure.slotsPerMeasure > 0 ? measure.slotsPerMeasure : 480

        // 1) 和弦锚点。chordSlots 在生成时已过滤空/NC；这里对残余值防御性计数。
        var anchors: [Int: LeadSheetChordSymbol.Model] = [:]
        let rawSlots: [(String, Int)]
        if measure.chordSlots.isEmpty {
            rawSlots = measure.chord.isEmpty ? [] : [(measure.chord, 0)]
        } else {
            rawSlots = measure.chordSlots.map { ($0.chord, $0.startSlot) }
        }

        for (symbol, slot) in rawSlots {
            let trimmed = symbol.trimmingCharacters(in: .whitespacesAndNewlines)
            let ncNormalized = trimmed.uppercased().replacingOccurrences(of: ".", with: "")
            if trimmed.isEmpty || ncNormalized == "NC" || ncNormalized == "N C" {
                // 一期不导出 NC（数据源通常本就没有）；不回填 chordSlots。
                report.droppedSilentMarkers += 1
                continue
            }

            if slot < 0 {
                throw LeadSheetExportError.negativeChordSlot(measure: index + 1, slot: slot)
            }
            if slot == spm {
                // 语义属于下一小节；不 clamp 到本小节尾。下一小节 slot 0 会承载。
                report.warnings.append(
                    "m\(index + 1): chord \"\(trimmed)\" at slot==\(spm) (bar end) deferred to next measure.")
                continue
            }
            if slot > spm {
                report.skippedOutOfBoundsChords += 1
                report.warnings.append(
                    "m\(index + 1): chord \"\(trimmed)\" at out-of-bounds slot \(slot) (spm=\(spm)); skipped.")
                continue
            }

            guard let chord = LeadSheetChordSymbol.parse(trimmed) else {
                report.unparsedChords += 1
                report.warnings.append("m\(index + 1): unparsed chord root \"\(trimmed)\"; skipped.")
                continue
            }

            if anchors[slot] != nil {
                report.duplicateSlots += 1
                report.warnings.append(
                    "m\(index + 1): duplicate chord slot \(slot); later symbol wins.")
            }
            anchors[slot] = chord
        }

        // 2) 顺序铺音符/休止 span（与 PianoRollMirrorBuilder 同一累加口径）。
        var spans: [Span] = []
        spans.reserveCapacity(measure.notes.count + 1)
        var cursor = 0
        for note in measure.notes {
            let beats = RollDurationParser.beats(duration: note.duration, isTriplet: note.isTriplet)
            let dur = max(1, Int((beats * Double(LeadSheetSupport.divisions)).rounded()))
            spans.append(Span(start: cursor, dur: dur, note: note))
            cursor += dur
        }

        let total = cursor
        if total > spm + LeadSheetSlicer.durationToleranceSlots {
            throw LeadSheetExportError.durationOverflow(
                measure: index + 1, expected: spm, actual: total)
        }
        if total > spm {
            // 容差内的正向取整误差：只从最后一个 span 回收，避免移动其它起点。
            let excess = total - spm
            guard let lastDur = spans.last?.dur, lastDur - 1 >= excess else {
                throw LeadSheetExportError.durationOverflow(
                    measure: index + 1, expected: spm, actual: total)
            }
            let lastIndex = spans.count - 1
            spans[lastIndex].dur -= excess
            report.warnings.append(
                "m\(index + 1): rounded \(excess) excess slot(s) at bar end.")
        } else if total < spm {
            // 乐句提前结束：补尾休止承载末尾和弦。
            spans.append(Span(start: total, dur: spm - total, note: nil))
        }

        // 3) 逐原始 span 按内部和弦点切片并分解。
        var atoms: [LeadSheetAtom] = []
        atoms.reserveCapacity(spans.count * 2)

        for span in spans {
            let start = span.start
            let end = start + span.dur

            let cuts = anchors.keys
                .filter { $0 > start && $0 < end }
                .sorted()
            let bounds = [start] + cuts + [end]

            var spanAtomIndices: [Int] = []

            for segmentIndex in 0..<(bounds.count - 1) {
                let segStart = bounds[segmentIndex]
                let segEnd = bounds[segmentIndex + 1]
                let length = segEnd - segStart

                // 未被和弦切开的真实音符：保留原始时值/附点/连音语义（最可靠）。
                // 其余（切点段、补尾休止）按长度分解。
                let pieces: [Piece]
                if cuts.isEmpty, let sourceNote = span.note {
                    let spec = DurationSpec.parse(sourceNote.duration,
                                                  isTriplet: sourceNote.isTriplet)
                    pieces = [Piece(slots: length,
                                    musicType: spec.musicType,
                                    dots: spec.dots,
                                    actualNotes: spec.tupletActual,
                                    normalNotes: spec.tupletNormal,
                                    durationOnlyFallback: false)]
                } else {
                    let tupletN = span.note.flatMap {
                        DurationSpec.parse($0.duration, isTriplet: $0.isTriplet).tupletN
                    }
                    pieces = decomposeLength(length, tupletN: tupletN, report: &report,
                                             measure: index + 1)
                }

                for (pieceIndex, piece) in pieces.enumerated() {
                    let isFirstOfSegment = pieceIndex == 0
                    let isFirstOfSpan = segmentIndex == 0 && pieceIndex == 0

                    let kind: LeadSheetNoteKind
                    if let sourceNote = span.note,
                       !sourceNote.isRest,
                       let pitch = LeadSheetSupport.parsePitch(sourceNote.pitch) {
                        kind = .pitched(pitch)
                    } else {
                        kind = .rest
                    }

                    let grace: [LeadSheetGrace]
                    if isFirstOfSpan, let sourceNote = span.note {
                        grace = sourceNote.graceNotes.compactMap { g in
                            guard !g.isRest,
                                  let pitch = LeadSheetSupport.parsePitch(g.pitch) else {
                                return nil
                            }
                            return LeadSheetGrace(
                                pitch: pitch,
                                musicType: DurationSpec.parse(g.duration, isTriplet: false).musicType)
                        }
                    } else {
                        grace = []
                    }

                    let atom = LeadSheetAtom(
                        kind: kind,
                        slots: piece.slots,
                        musicType: piece.musicType,
                        dots: piece.dots,
                        actualNotes: piece.actualNotes,
                        normalNotes: piece.normalNotes,
                        tieIn: false,
                        tieOut: false,
                        grace: grace,
                        // 和弦挂在其 slot 对应区间分解出的第一个原子前。
                        harmony: isFirstOfSegment ? anchors[segStart] : nil
                    )
                    spanAtomIndices.append(atoms.count)
                    atoms.append(atom)
                }
            }

            applyTie(to: &atoms, atomIndices: spanAtomIndices, source: span.note,
                     measure: index + 1, report: &report)
        }

        return LeadSheetMeasureModel(index: index,
                                     number: index + 1,
                                     spm: spm,
                                     sectionName: measure.sectionName,
                                     atoms: atoms)
    }

    // MARK: - Tie 继承

    private static func applyTie(to atoms: inout [LeadSheetAtom],
                                 atomIndices: [Int],
                                 source: GeneratedNote?,
                                 measure: Int,
                                 report: inout LeadSheetExportReport) {
        guard let note = source else { return }

        let isPitched = !note.isRest && LeadSheetSupport.parsePitch(note.pitch) != nil
        guard isPitched else {
            if note.isTieStart || note.isTieEnd {
                report.warnings.append(
                    "m\(measure): tie flag on rest ignored.")
            }
            return
        }

        let count = atomIndices.count
        for (k, atomIndex) in atomIndices.enumerated() {
            // 切片/分解产生的内部同音原子线性相连；原始 tie 端点叠加到首/末原子。
            atoms[atomIndex].tieIn = (k > 0) || (k == 0 && note.isTieEnd)
            atoms[atomIndex].tieOut = (k < count - 1) || (k == count - 1 && note.isTieStart)
        }
    }

    // MARK: - 时值分解

    private struct Piece {
        var slots: Int
        var musicType: String?
        var dots: Int
        var actualNotes: Int?
        var normalNotes: Int?
        var durationOnlyFallback: Bool
    }

    /// 常规附点硬币（divisions=120），与外审/spike 实测一致：
    /// 300→240+60，420→360+60，180/360/90/45 为单附点。
    private static let regularCoins: [(slots: Int, type: String, dots: Int)] = [
        (480, "whole", 0),
        (360, "half", 1),
        (240, "half", 0),
        (180, "quarter", 1),
        (120, "quarter", 0),
        (90, "eighth", 1),
        (60, "eighth", 0),
        (45, "16th", 1),
        (30, "16th", 0),
        (15, "32nd", 0)
    ]

    private static func regularPieces(_ length: Int) -> [Piece]? {
        var remaining = length
        var pieces: [Piece] = []
        for coin in regularCoins {
            while remaining >= coin.slots {
                pieces.append(Piece(slots: coin.slots, musicType: coin.type, dots: coin.dots,
                                    actualNotes: nil, normalNotes: nil,
                                    durationOnlyFallback: false))
                remaining -= coin.slots
            }
        }
        return remaining == 0 ? pieces : nil
    }

    private static func decomposeLength(_ length: Int,
                                        tupletN: Int?,
                                        report: inout LeadSheetExportReport,
                                        measure: Int) -> [Piece] {
        // 连音网格优先：不能让 40 slots（三连音八分）落进常规表变成 30+10。
        if tupletN == 3 {
            if length % 40 == 0 {
                return Array(repeating: Piece(slots: 40, musicType: "eighth", dots: 0,
                                               actualNotes: 3, normalNotes: 2,
                                               durationOnlyFallback: false),
                             count: length / 40)
            }
            if length % 20 == 0 {
                return Array(repeating: Piece(slots: 20, musicType: "16th", dots: 0,
                                               actualNotes: 3, normalNotes: 2,
                                               durationOnlyFallback: false),
                             count: length / 20)
            }
        } else if tupletN == 5 {
            if length % 48 == 0 {
                return Array(repeating: Piece(slots: 48, musicType: "eighth", dots: 0,
                                               actualNotes: 5, normalNotes: 4,
                                               durationOnlyFallback: false),
                             count: length / 48)
            }
            if length % 24 == 0 {
                return Array(repeating: Piece(slots: 24, musicType: "16th", dots: 0,
                                               actualNotes: 5, normalNotes: 4,
                                               durationOnlyFallback: false),
                             count: length / 24)
            }
        }

        if let regular = regularPieces(length) {
            return regular
        }

        // 无法映射到标准符头/连音原子：保留精确 duration（谱面可能非标准），交真机目检。
        report.nonDecomposableDurations += 1
        report.warnings.append(
            "m\(measure): \(length)-slot segment has no standard notehead decomposition; duration-only.")
        return [Piece(slots: length, musicType: nil, dots: 0,
                      actualNotes: nil, normalNotes: nil, durationOnlyFallback: true)]
    }

    // MARK: - 原始时值字符串解析（仅用于记谱类型/附点/连音，不用于发声时长）

    private struct DurationSpec {
        var base: String
        var dots: Int
        var tupletN: Int?

        var musicType: String? {
            switch base {
            case "w": return "whole"
            case "h": return "half"
            case "q": return "quarter"
            case "8": return "eighth"
            case "16": return "16th"
            case "32": return "32nd"
            default: return nil
            }
        }

        var tupletActual: Int? { tupletN }
        var tupletNormal: Int? {
            guard let n = tupletN else { return nil }
            return n == 3 ? 2 : (n == 5 ? 4 : n - 1)
        }

        static func parse(_ raw: String, isTriplet: Bool) -> DurationSpec {
            var text = raw
            var tuplet: Int?

            if let range = text.range(of: "_t") {
                let numberText = text[range.upperBound...]
                tuplet = Int(numberText)
                text = String(text[..<range.lowerBound])
            }

            let dotCount = text.filter { $0 == "d" }.count
            text = text
                .replacingOccurrences(of: "r", with: "")
                .replacingOccurrences(of: "d", with: "")
                .replacingOccurrences(of: "_", with: "")

            if tuplet == nil, isTriplet { tuplet = 3 }
            return DurationSpec(base: text, dots: dotCount, tupletN: tuplet)
        }
    }
}

// MARK: - 输出模型

enum LeadSheetNoteKind {
    case pitched(LeadSheetSupport.Pitch)
    case rest
}

struct LeadSheetGrace {
    let pitch: LeadSheetSupport.Pitch
    let musicType: String?
}

struct LeadSheetAtom {
    var kind: LeadSheetNoteKind
    var slots: Int
    var musicType: String?
    var dots: Int
    var actualNotes: Int?
    var normalNotes: Int?
    var tieIn: Bool
    var tieOut: Bool
    var grace: [LeadSheetGrace]
    var harmony: LeadSheetChordSymbol.Model?
}

struct LeadSheetMeasureModel {
    let index: Int
    let number: Int
    let spm: Int
    let sectionName: String?
    let atoms: [LeadSheetAtom]
}

struct LeadSheetExportReport {
    var passes: Int = 1
    var usedWorkerCache: Bool = false
    var measureCount: Int = 0
    var atomCount: Int = 0
    var harmonyCount: Int = 0
    var tieCount: Int = 0
    var graceCount: Int = 0
    var droppedSilentMarkers: Int = 0
    var unparsedChords: Int = 0
    var duplicateSlots: Int = 0
    var skippedOutOfBoundsChords: Int = 0
    var nonDecomposableDurations: Int = 0
    var warnings: [String] = []
}

enum LeadSheetExportError: Error, LocalizedError {
    case emptyMeasures
    case durationOverflow(measure: Int, expected: Int, actual: Int)
    case negativeChordSlot(measure: Int, slot: Int)
    case keyUnsupported(String)
    case loopbackFailed(String)

    var errorDescription: String? {
        switch self {
        case .emptyMeasures:
            return "No measures available to export."
        case .durationOverflow(let measure, let expected, let actual):
            return "Measure \(measure) overflows: \(actual) slots vs \(expected). Export aborted to avoid misaligned bars."
        case .negativeChordSlot(let measure, let slot):
            return "Measure \(measure) has a chord at negative slot \(slot)."
        case .keyUnsupported(let key):
            return "Unsupported export key: \(key)."
        case .loopbackFailed(let detail):
            return "Generated MusicXML failed self-validation: \(detail)"
        }
    }
}
