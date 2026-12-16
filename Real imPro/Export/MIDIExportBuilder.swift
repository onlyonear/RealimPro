import Foundation

/// [M-E1a] 把“已展开的整段谱”离线组装为多轨 MIDI。
///
/// 数据源（均为确定性逻辑网格，不发声、不调度、不碰播放器状态）：
/// - Solo：`PianoRollMirrorBuilder.makeSolo`（与钢琴卷帘同源的 slot/midi 换算）。
///   按外审 P1-3：本批不合并 tie、不导出倚音，仅输出主体音符边界；
///   tie 可能产生轻微重新 attack，倚音暂不写入 MIDI。
/// - Piano/Bass/Drums：与播放同一 `buildChordSegments` + `AccompanimentGenerator.generate`
///   离线生成；鼓强制 ch9。
///
/// 力度口径（外审 P1-2）：`CompanionNote.volume` 本身就是 MIDI velocity，
/// 直接 clamp 到 1...127；不除以 80，也不复制实时播放的随机 jitter。
enum MIDIExportBuilder {
    static let ticksPerQuarter = 480
    static let slotsPerQuarter = 120.0
    static let slotToTick = Double(ticksPerQuarter) / slotsPerQuarter // = 4

    struct Result {
        let data: Data
        let measureCount: Int
        let soloCount: Int
        let pianoCount: Int
        let bassCount: Int
        let drumCount: Int
    }

    static func makeMIDI(
        measures: [GeneratedMeasure],
        bpm: Double,
        style: String
    ) throws -> Result {
        guard !measures.isEmpty else { throw MIDIExportError.emptyMeasures }

        let spm = measures.first?.slotsPerMeasure ?? 480

        // Solo（startIndex=0：导出始终为展开后的完整长度，不跟随播放起点）。
        let soloBuilt = PianoRollMirrorBuilder.makeSolo(
            solo: measures,
            startIndex: 0,
            slotsPerMeasure: spm
        )

        // 伴奏：与 JazzMidiPlayer 播放入口相同的和弦段与生成器。
        let chordSymbols = measures.map { $0.chord }
        let segments = JazzMidiPlayer.buildChordSegments(
            solo: measures,
            startIndex: 0,
            globalSpm: spm
        )
        let backing = AccompanimentGenerator.shared.generate(
            style: style,
            measureCount: measures.count,
            chordSymbols: chordSymbols,
            chordSegments: segments,
            slotsPerMeasure: spm
        )

        func tick(_ slot: Double) -> Int {
            max(0, Int((slot * slotToTick).rounded()))
        }
        func velocity(_ value: Int) -> Int {
            max(1, min(127, value))
        }

        let soloNotes = soloBuilt.notes.map { note in
            MIDIFileWriter.Note(
                startTick: tick(note.startSlot),
                durationTicks: max(1, tick(note.durationSlots)),
                pitch: note.midi,
                velocity: velocity(note.velocity),
                channel: 0
            )
        }

        let pianoNotes = backing.pianoNotes.map { note in
            MIDIFileWriter.Note(
                startTick: tick(Double(note.startSlot)),
                durationTicks: max(1, tick(Double(note.durationSlots))),
                pitch: Int(note.midiPitch),
                velocity: velocity(Int(note.volume)),
                channel: 1 // 强制 piano comp 通道
            )
        }

        let bassNotes = backing.bassNotes.map { note in
            MIDIFileWriter.Note(
                startTick: tick(Double(note.startSlot)),
                durationTicks: max(1, tick(Double(note.durationSlots))),
                pitch: Int(note.midiPitch),
                velocity: velocity(Int(note.volume)),
                channel: 2 // 强制 bass 通道
            )
        }

        let drumNotes = backing.drumNotes.map { note in
            MIDIFileWriter.Note(
                startTick: tick(Double(note.startSlot)),
                durationTicks: max(1, tick(Double(note.durationSlots))),
                pitch: Int(note.midiPitch),
                velocity: velocity(Int(note.volume)),
                channel: 9 // GM 鼓轨（第 10 通道）；不使用 note.channel（鼓采样器可能记为 0）
            )
        }

        let tracks: [MIDIFileWriter.Track] = [
            MIDIFileWriter.Track(name: "Solo", program: 65, channel: 0, notes: soloNotes), // Tenor Sax 提示
            MIDIFileWriter.Track(name: "Piano", program: 0, channel: 1, notes: pianoNotes),
            MIDIFileWriter.Track(name: "Bass", program: 33, channel: 2, notes: bassNotes),
            MIDIFileWriter.Track(name: "Drums", program: nil, channel: 9, notes: drumNotes)
        ]

        // MIDI 拍号 meta 仅为粗略提示：360 slot 可能是 3/4 或 6/8（外审 4.3），
        // 真实逐小节拍号语义在 M-E1b 处理；这里不声称完整还原变拍号。
        let numerator = (spm > 0 && spm <= 360) ? 3 : 4

        let data = MIDIFileWriter.encode(
            bpm: bpm,
            timeSignatureNumerator: numerator,
            tracks: tracks
        )

        return Result(
            data: data,
            measureCount: measures.count,
            soloCount: soloNotes.count,
            pianoCount: pianoNotes.count,
            bassCount: bassNotes.count,
            drumCount: drumNotes.count
        )
    }
}

enum MIDIExportError: Error, LocalizedError {
    case emptyMeasures

    var errorDescription: String? {
        switch self {
        case .emptyMeasures:
            return "No measures available to export."
        }
    }
}
