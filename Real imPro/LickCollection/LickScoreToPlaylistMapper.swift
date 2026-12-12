import Foundation

/// 空和弦小节填充策略（真机耳验后切换默认值；结构不变）。
enum LickEmptyChordPolicy: Equatable {
    /// 空小节填 "NC"，占满 4 拍。
    case nc
    /// 延续上一和弦；首小节之前无可延续时回退 NC。
    case carryPrevious
}

/// Lick 文档 → 主库和声层 `JazzSong` 的纯映射。
///
/// 旋律层不在此重复实现：统一由 `LickPlaybackAdapter.measures(for:)` 现算（B2）。
/// 本类型无状态，revision 由调用方传入（首次 1、更新 old+1），不自增（H3）。
/// 仅支持等长 4/4（与 `LickScore` 自身拍号假设一致）；未来支持 3/4、6/8 或混合拍号时，
/// `measureStart` 需改为累加真实小节长度，否则会静默错位。
enum LickScoreToPlaylistMapper {
    static let lickSource = "lick"
    static let slotsPerMeasure = LickScore.ticksPer44Measure   // 480
    static let slotsPerBeat = LickScore.ticksPerQuarter         // 120

    /// 保存门槛：任一 measure 带和弦即 true。
    static func hasAnyChord(_ score: LickScore) -> Bool {
        score.measures.contains { !$0.chords.isEmpty }
    }

    /// 生成和声层条目。
    /// - Parameters:
    ///   - document: Lick 编辑器文档。
    ///   - revision: 修订号（调用方按旧条目 +1 或首次 1）。
    ///   - emptyChordPolicy: 空和弦小节填充策略。
    static func song(from document: LickEditorDocument,
                     revision: Int,
                     emptyChordPolicy: LickEmptyChordPolicy = .nc) throws -> JazzSong {
        let score = document.score
        var measures: [[String]] = []
        var durations: [[Double]] = []
        var previousChord: String? = nil

        for (measureIndex, measure) in score.measures.enumerated() {
            let measureStart = measureIndex * LickScore.ticksPer44Measure
            let sorted = measure.chords.sorted { $0.startTick < $1.startTick }

            if sorted.isEmpty {
                let fill: String
                if emptyChordPolicy == .carryPrevious, let prev = previousChord {
                    fill = prev
                } else {
                    fill = "NC"
                }
                measures.append([fill])
                durations.append([4.0])
                continue
            }

            var chords: [String] = []
            var beats: [Double] = []

            // 首和弦之前的头部 gap：补一个占位和弦（NC 或延续上一小节），
            // 使每小节 durations 合计 4.0 拍，与旋律层 480 tick 对齐（C1）。
            let firstSlot = (sorted.first?.startTick ?? measureStart) - measureStart
            if firstSlot > 0 {
                let placeholder: String
                if emptyChordPolicy == .carryPrevious, let prev = previousChord {
                    placeholder = prev
                } else {
                    placeholder = "NC"
                }
                chords.append(placeholder)
                beats.append(Double(firstSlot) / Double(LickScore.ticksPerQuarter))
            }

            for (i, chord) in sorted.enumerated() {
                // 1:1 槽位：全曲绝对 tick 减去本小节起点；不乘 4（B1）。
                let startSlot = chord.startTick - measureStart
                chords.append(chord.symbol)
                let nextSlot: Int
                if i + 1 < sorted.count {
                    nextSlot = sorted[i + 1].startTick - measureStart
                } else {
                    nextSlot = LickScore.ticksPer44Measure
                }
                let beat = Double(nextSlot - startSlot) / Double(LickScore.ticksPerQuarter)
                beats.append(beat)
            }
            measures.append(chords)
            durations.append(beats)
            // 延续语义取小节内时间序最后一个和弦（小节末），供下一小节空拍延续。
            previousChord = sorted.last?.symbol
        }

        return JazzSong(
            id: document.id,
            title: score.title,
            composer: score.composer,
            style: "Medium Swing",
            tempo: score.tempo,
            key: score.keyName,
            timeSignature: "4/4",
            measures: measures,
            measureDurations: durations,
            sectionMarkers: [:],
            hasMixedTimeSignature: false,
            repeatsNotExpanded: false,
            navigationNotExpanded: false,
            source: Self.lickSource,
            lickDocumentID: document.id,
            lickRevision: revision
        )
    }
}
