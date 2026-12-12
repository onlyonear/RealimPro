import Foundation

/// Lick 谱面音符分色（展示态派生值，不进持久化 / undo / 导出）。
///
/// 判定复用 `Harmony/Coloration`，对齐 solo 四类：
/// 和弦音 Chord（黑）/ 色彩音 Color（青）/ 趋近音 Approach（蓝）/ 外音 Avoid（红）。
/// 配色与 `NoteHeadColors` 保持一致。
///
/// 口径：
/// - 和弦按全局 tick 归属：沿用截至事件 tick 的最后一个和弦；跨小节沿用。
/// - 截至该事件没有任何和弦标注的小节，音符不参与分色，保持黑色（误判兜底）。
/// - Approach 的前一音取时间序前一个发声音（跳过休止），与 solo 分类序列一致。
/// - 每次快照随文档重算，改谱后自动刷新，不写回 LickEvent。
enum LickNoteColoration {

    /// eventID（UUID 字符串）→ 符头颜色 hex；无和弦上下文的音符不入表。
    static func noteColors(for document: LickEditorDocument) -> [String: String] {
        let score = document.score

        var flat: [(event: LickEvent, measureIndex: Int)] = []
        for (measureIndex, measure) in score.measures.enumerated() {
            for event in measure.events {
                flat.append((event, measureIndex))
            }
        }
        flat.sort { $0.event.startTick < $1.event.startTick }

        var chords: [(tick: Int, symbol: String)] = []
        for measure in score.measures {
            for chord in measure.chords {
                chords.append((chord.startTick, chord.symbol))
            }
        }
        chords.sort { $0.tick < $1.tick }

        var currentChord: String? = nil
        var prevNoteMidi: Int? = nil
        var result: [String: String] = [:]

        for entry in flat {
            let event = entry.event

            if let last = chords.last(where: { $0.tick <= event.startTick }) {
                currentChord = last.symbol
            }

            guard event.kind == .note, let pitch = event.pitch else { continue }

            if let chord = currentChord {
                let category = Coloration.classify(
                    midiPitch: pitch.midi,
                    chordName: chord,
                    prevMidi: prevNoteMidi
                )
                result[event.id.uuidString] = colorHex(for: category)
            }

            prevNoteMidi = pitch.midi
        }

        return result
    }

    private static func colorHex(for category: Coloration) -> String {
        switch category {
        case .chordTone:    return NoteHeadColors.chordBlack
        case .colorTone:    return NoteHeadColors.colorGreen
        case .approachTone: return NoteHeadColors.approachBlue
        case .foreignTone:  return NoteHeadColors.foreignRed
        }
    }
}
