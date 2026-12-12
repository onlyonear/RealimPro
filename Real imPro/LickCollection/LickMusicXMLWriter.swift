import Foundation

/// 把 Lick 录入模型写成现有导入链可消费的单声部 MusicXML 4.0。
///
/// 设计约束：
/// - divisions 固定 120（与 App PPQ 一致）；
/// - 只输出 G 谱号、4/4、实际音高，不输出 `<transpose>`；
/// - 空隙自动补休止，但不改变音符时长、不做乐理吸附；
/// - 不输出反复、导航、多声部、和弦双音，避免触碰现有高风险解析分支。
enum LickMusicXMLWriter {
    static let divisions = LickScore.ticksPerQuarter

    static func write(_ score: LickScore) throws -> String {
        try score.validate()
        let fifths = try score.keyFifths()
        let tieSets = tiePairSets(score)

        var xml = """
        <?xml version="1.0" encoding="UTF-8"?>
        <!DOCTYPE score-partwise PUBLIC "-//Recordare//DTD MusicXML 4.0 Partwise//EN" "http://www.musicxml.org/dtds/partwise.dtd">
        <score-partwise version="4.0">
          <work>
            <work-title>\(escape(score.title))</work-title>
          </work>
          <identification>
            <creator type="composer">\(escape(score.composer))</creator>
          </identification>
          <part-list>
            <score-part id="P1">
              <part-name>Lick</part-name>
            </score-part>
          </part-list>
          <part id="P1">

        """

        for (measureIndex, measure) in score.measures.enumerated() {
            xml += try writeMeasure(
                measure,
                index: measureIndex,
                fifths: fifths,
                isFirst: measureIndex == 0,
                tieStartIDs: tieSets.start,
                tieEndIDs: tieSets.end
            )
        }

        xml += """
          </part>
        </score-partwise>
        """
        return xml
    }

    // MARK: - Measure

    private struct PlacedItem {
        let tick: Int
        let duration: LickDuration
        let event: LickEvent?
        let chords: [LickChord]
    }

    private static func writeMeasure(_ measure: LickMeasure,
                                     index: Int,
                                     fifths: Int,
                                     isFirst: Bool,
                                     tieStartIDs: Set<UUID>,
                                     tieEndIDs: Set<UUID>) throws -> String {
        let measureStart = index * LickScore.ticksPer44Measure
        let measureEnd = measureStart + LickScore.ticksPer44Measure
        let chordMap = Dictionary(grouping: measure.chords, by: \.startTick)

        var items: [PlacedItem] = []
        var cursor = measureStart

        func appendGap(until targetTick: Int) throws {
            let gap = targetTick - cursor
            guard gap >= 0 else {
                throw LickContractError.overlappingEvents(measure: index, tick: targetTick)
            }
            guard gap > 0 else { return }

            let pieces = try decomposeGap(gap, measureIndex: index)
            for duration in pieces {
                let chords = chordMap[cursor] ?? []
                items.append(PlacedItem(tick: cursor, duration: duration, event: nil, chords: chords))
                cursor += try duration.ticks()
            }
        }

        // 锚点 = 事件 tick ∪ 和弦 tick；空拍和弦由占位 rest 携带，不要求同拍存在事件。
        let eventByTick = Dictionary(measure.events.map { ($0.startTick, $0) },
                                     uniquingKeysWith: { a, _ in a })
        let anchorTicks = Array(Set(eventByTick.keys).union(chordMap.keys).sorted())

        for (anchorIndex, tick) in anchorTicks.enumerated() {
            try appendGap(until: tick)
            let chords = chordMap[tick] ?? []

            if let event = eventByTick[tick] {
                items.append(PlacedItem(tick: tick, duration: event.duration,
                                        event: event, chords: chords))
                cursor = try event.endTick()
            } else {
                // 空拍和弦：补一枚占位 rest 携带和弦，时长填到下一锚点或小节末。
                let nextTick = anchorIndex + 1 < anchorTicks.count
                    ? anchorTicks[anchorIndex + 1] : measureEnd
                let restGap = max(0, nextTick - tick)
                if restGap > 0 {
                    let pieces = try decomposeGap(restGap, measureIndex: index)
                    for (pieceIndex, duration) in pieces.enumerated() {
                        let pieceChords = pieceIndex == 0 ? chords : []
                        items.append(PlacedItem(tick: cursor, duration: duration,
                                                event: nil, chords: pieceChords))
                        cursor += try duration.ticks()
                    }
                }
            }
        }

        try appendGap(until: measureEnd)

        var xml = "    <measure number=\"\(index + 1)\">\n"
        if isFirst {
            xml += """
                  <attributes>
                    <divisions>\(divisions)</divisions>
                    <key>
                      <fifths>\(fifths)</fifths>
                    </key>
                    <time>
                      <beats>4</beats>
                      <beat-type>4</beat-type>
                    </time>
                    <clef>
                      <sign>G</sign>
                      <line>2</line>
                    </clef>
                  </attributes>

            """
        }

        for (itemIndex, item) in items.enumerated() {
            for chord in item.chords {
                xml += harmonyXML(chord)
            }
            xml += noteXML(item, itemIndex: itemIndex, allItems: items,
                           tieStartIDs: tieStartIDs, tieEndIDs: tieEndIDs)
        }

        if measure.endBarType == LickMeasure.barTypeDouble {
            xml += """
                      <barline location="right"><bar-style>light-light</bar-style></barline>
                """
        }

        xml += "    </measure>\n"
        return xml
    }

    // MARK: - Note / harmony XML

    private static func harmonyXML(_ chord: LickChord) -> String {
        var xml = """
              <harmony>
                <root>
                  <root-step>\(chord.rootStep)</root-step>
                  <root-alter>\(chord.rootAlter)</root-alter>
                </root>
                <kind>\(chord.musicXMLKind)</kind>

        """
        if let bassStep = chord.bassStep {
            xml += """
                    <bass>
                      <bass-step>\(bassStep)</bass-step>
                      <bass-alter>\(chord.bassAlter ?? 0)</bass-alter>
                    </bass>

            """
        }
        xml += "      </harmony>\n"
        return xml
    }

    private static func noteXML(_ item: PlacedItem,
                                itemIndex: Int,
                                allItems: [PlacedItem],
                                tieStartIDs: Set<UUID>,
                                tieEndIDs: Set<UUID>) -> String {
        let durationTicks: Int
        do {
            durationTicks = try item.duration.ticks()
        } catch {
            // validate() 已在 write 入口执行；这里保留防御性回退，不生成非法时长。
            return ""
        }

        let event = item.event
        let isNote = event?.kind == .note && event?.pitch != nil

        // 连音比值：仅音符参与分组；rest 不套 time-modification / tuplet / tied 记号（R3）。
        let tuplet = item.duration.tuplet
        let actual: Int?
        switch tuplet {
        case .none: actual = nil
        case .triplet: actual = 3
        case .quintuplet: actual = 5
        }

        // 向前连续同比值计数；rest 作为组内成员不断组（仅不挂连音记号）。异值 / 普通音断组。
        var consecutiveBefore = 0
        if actual != nil {
            var scanIndex = itemIndex - 1
            while scanIndex >= 0,
                  let prev = allItems[scanIndex].event,
                  prev.duration.tuplet == tuplet {
                consecutiveBefore += 1
                scanIndex -= 1
            }
        }
        let nextSame: Bool
        if actual != nil && itemIndex + 1 < allItems.count {
            let nextEvent = allItems[itemIndex + 1].event
            nextSame = nextEvent?.duration.tuplet == tuplet
        } else {
            nextSame = false
        }
        let groupSize = actual ?? 1
        let positionInGroup = consecutiveBefore % groupSize
        let tupletStart = isNote && actual != nil && positionInGroup == 0
        let tupletStop = isNote && actual != nil && (positionInGroup == groupSize - 1 || !nextSame)

        // Tie 配对（仅音符）：start/stop 由全曲配对集合按 eventID 对齐。
        let eventID = event?.id
        let tieStart = isNote && eventID.map { tieStartIDs.contains($0) } ?? false
        let tieStop = isNote && eventID.map { tieEndIDs.contains($0) } ?? false

        var xml = "      <note>\n"

        if isNote, let pitch = event?.pitch {
            xml += """
                    <pitch>
                      <step>\(pitch.step)</step>
                      <alter>\(pitch.alter)</alter>
                      <octave>\(pitch.octave)</octave>
                    </pitch>

            """
        } else {
            xml += "        <rest/>\n"
        }

        xml += "        <duration>\(durationTicks)</duration>\n"

        // <tie> 是 <note> 直接子元素，位于 duration 后、type 前（C1）。
        if tieStart {
            xml += "        <tie type=\"start\" number=\"1\"/>\n"
        }
        if tieStop {
            xml += "        <tie type=\"stop\" number=\"1\"/>\n"
        }

        xml += "        <type>\(item.duration.base.musicXMLType)</type>\n"

        if item.duration.dots > 0 {
            for _ in 0..<item.duration.dots {
                xml += "        <dot/>\n"
            }
        }

        if isNote, let accidental = event?.pitch?.musicXMLAccidentalName {
            xml += "        <accidental>\(accidental)</accidental>\n"
        }

        if isNote, let modification = item.duration.musicXMLTimeModification {
            xml += """
                    <time-modification>
                      <actual-notes>\(modification.actualNotes)</actual-notes>
                      <normal-notes>\(modification.normalNotes)</normal-notes>
                    </time-modification>

            """
        }

        // notations：同一 note 的 tuplet 括号与 tied 弧线合并进同一 notations 块（C1）。
        var notationLines: [String] = []
        if tupletStart {
            notationLines.append("          <tuplet type=\"start\" number=\"1\" bracket=\"yes\"/>")
        }
        if tupletStop {
            notationLines.append("          <tuplet type=\"stop\" number=\"1\"/>")
        }
        if tieStart {
            notationLines.append("          <tied type=\"start\" number=\"1\"/>")
        }
        if tieStop {
            notationLines.append("          <tied type=\"stop\" number=\"1\"/>")
        }
        if !notationLines.isEmpty {
            xml += "        <notations>\n"
            xml += notationLines.joined(separator: "\n") + "\n"
            xml += "        </notations>\n"
        }

        xml += "      </note>\n"
        return xml
    }

    // MARK: - Tie pairing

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

    // MARK: - Rest decomposition

    /// 标准时值贪心；若空隙落在三连音网格上，则使用含三连音时值的精确组合。
    private static func decomposeGap(_ ticks: Int, measureIndex: Int) throws -> [LickDuration] {
        if let standard = decomposeStandard(ticks) {
            return standard
        }

        let coins: [(ticks: Int, duration: LickDuration)] = [
            (480, LickDuration(base: .whole)),
            (360, LickDuration(base: .half, dots: 1)),
            (240, LickDuration(base: .half)),
            (180, LickDuration(base: .quarter, dots: 1)),
            (160, LickDuration(base: .half, tuplet: .triplet)),
            (120, LickDuration(base: .quarter)),
            (96, LickDuration(base: .quarter, tuplet: .quintuplet)),
            (90, LickDuration(base: .eighth, dots: 1)),
            (80, LickDuration(base: .quarter, tuplet: .triplet)),
            (60, LickDuration(base: .eighth)),
            (48, LickDuration(base: .eighth, tuplet: .quintuplet)),
            (45, LickDuration(base: .sixteenth, dots: 1)),
            (40, LickDuration(base: .eighth, tuplet: .triplet)),
            (30, LickDuration(base: .sixteenth)),
            (24, LickDuration(base: .sixteenth, tuplet: .quintuplet)),
            (20, LickDuration(base: .sixteenth, tuplet: .triplet)),
            (15, LickDuration(base: .thirtySecond))
        ]

        // 空隙最多 480 tick，DP 成本可忽略；优先使用音符数更少的组合。
        var bestCount = Array(repeating: Int.max, count: ticks + 1)
        var bestCoin = Array(repeating: -1, count: ticks + 1)
        bestCount[0] = 0

        for value in 1...ticks {
            for (coinIndex, coin) in coins.enumerated() where coin.ticks <= value {
                let previous = value - coin.ticks
                if bestCount[previous] != Int.max, bestCount[previous] + 1 < bestCount[value] {
                    bestCount[value] = bestCount[previous] + 1
                    bestCoin[value] = coinIndex
                }
            }
        }

        guard bestCount[ticks] != Int.max else {
            throw LickContractError.unsupportedGap(measure: measureIndex, ticks: ticks)
        }

        var result: [LickDuration] = []
        var remaining = ticks
        while remaining > 0 {
            let coinIndex = bestCoin[remaining]
            guard coinIndex >= 0 else {
                throw LickContractError.unsupportedGap(measure: measureIndex, ticks: ticks)
            }
            let coin = coins[coinIndex]
            result.append(coin.duration)
            remaining -= coin.ticks
        }
        return result
    }

    private static func decomposeStandard(_ ticks: Int) -> [LickDuration]? {
        let pieces: [(ticks: Int, duration: LickDuration)] = [
            (480, LickDuration(base: .whole)),
            (360, LickDuration(base: .half, dots: 1)),
            (240, LickDuration(base: .half)),
            (180, LickDuration(base: .quarter, dots: 1)),
            (120, LickDuration(base: .quarter)),
            (90, LickDuration(base: .eighth, dots: 1)),
            (60, LickDuration(base: .eighth)),
            (45, LickDuration(base: .sixteenth, dots: 1)),
            (30, LickDuration(base: .sixteenth)),
            (15, LickDuration(base: .thirtySecond))
        ]

        var remaining = ticks
        var result: [LickDuration] = []
        for piece in pieces {
            while remaining >= piece.ticks {
                result.append(piece.duration)
                remaining -= piece.ticks
            }
        }
        return remaining == 0 ? result : nil
    }

    private static func escape(_ text: String) -> String {
        text
            .replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
            .replacingOccurrences(of: "\"", with: "&quot;")
            .replacingOccurrences(of: "'", with: "&apos;")
    }
}
