import Foundation

/// [M-E1a] 最小标准 MIDI 文件（SMF format 1）写出器：纯 Foundation，不依赖 AVFoundation。
///
/// 结构：Track0 = tempo/拍号 map；其后每轨一个声部。
/// 时间分辨率 PPQ=480；调用方负责把 slot（120 slot = 四分拍）换算为 tick（×4）。
/// 鼓轨由调用方强制到 ch9（GM 第 10 通道），不盲信伴奏模型里的 channel 字段。
enum MIDIFileWriter {
    struct Note {
        let startTick: Int
        let durationTicks: Int
        let pitch: Int
        let velocity: Int
        let channel: Int
    }

    struct Track {
        let name: String
        /// program change 音色号；鼓轨传 nil。
        let program: Int?
        let channel: Int
        let notes: [Note]
    }

    static func encode(
        bpm: Double,
        timeSignatureNumerator: Int = 4,
        timeSignatureDenominatorExponent: Int = 2, // 2 => 四分音符为一拍
        ticksPerQuarter: UInt16 = 480,
        tracks: [Track]
    ) -> Data {
        var data = Data()

        // MARK: Header chunk（format 1：第 0 轨为 tempo map，后续为各声部）
        data.appendAscii("MThd")
        data.appendUInt32BE(6)
        data.appendUInt16BE(1)
        data.appendUInt16BE(UInt16(tracks.count + 1))
        data.appendUInt16BE(ticksPerQuarter)

        // MARK: Tempo / time-signature conductor track
        var conductor = Data()
        let microsecondsPerQuarter = UInt32(
            max(1, min(16_777_215, 60_000_000.0 / max(1.0, bpm)))
        )
        conductor.appendVLQ(0)
        conductor.append(contentsOf: [0xFF, 0x51, 0x03,
                                       UInt8((microsecondsPerQuarter >> 16) & 0xFF),
                                       UInt8((microsecondsPerQuarter >> 8) & 0xFF),
                                       UInt8(microsecondsPerQuarter & 0xFF)])

        conductor.appendVLQ(0)
        conductor.append(contentsOf: [0xFF, 0x58, 0x04,
                                       UInt8(max(1, timeSignatureNumerator)),
                                       UInt8(timeSignatureDenominatorExponent),
                                       24, 8]) // metronome=24, 32nds/quarter=8

        conductor.appendVLQ(0)
        conductor.append(contentsOf: [0xFF, 0x2F, 0x00])
        appendChunk("MTrk", conductor, to: &data)

        // MARK: Note tracks
        for track in tracks {
            appendChunk("MTrk", renderTrack(track), to: &data)
        }

        return data
    }

    private static func renderTrack(_ track: Track) -> Data {
        var bytes = Data()
        let channel = UInt8(track.channel & 0x0F)

        // Track name meta
        let nameBytes = Array(track.name.utf8)
        bytes.appendVLQ(0)
        bytes.append(contentsOf: [0xFF, 0x03])
        bytes.appendVLQ(UInt32(nameBytes.count))
        bytes.append(contentsOf: nameBytes)

        // Program change（鼓轨不写旋律音色）
        if let program = track.program {
            bytes.appendVLQ(0)
            bytes.append(UInt8(0xC0 | channel))
            bytes.append(UInt8(max(0, min(127, program))))
        }

        struct Event {
            let tick: Int
            let order: Int   // 同 tick：note-off(0) 先于 note-on(1)，避免重叠同音粘连
            let raw: [UInt8]
        }

        var events: [Event] = []
        events.reserveCapacity(track.notes.count * 2)

        for note in track.notes {
            let pitch = UInt8(max(0, min(127, note.pitch)))
            let velocity = UInt8(max(1, min(127, note.velocity)))
            let start = max(0, note.startTick)
            let duration = max(1, note.durationTicks)
            let end = start + duration

            events.append(Event(tick: start, order: 1,
                                raw: [0x90 | channel, pitch, velocity]))
            events.append(Event(tick: end, order: 0,
                                raw: [0x80 | channel, pitch, 0]))
        }

        events.sort { lhs, rhs in
            if lhs.tick != rhs.tick { return lhs.tick < rhs.tick }
            return lhs.order < rhs.order
        }

        var lastTick = 0
        for event in events {
            bytes.appendVLQ(UInt32(max(0, event.tick - lastTick)))
            lastTick = event.tick
            bytes.append(contentsOf: event.raw)
        }

        // End of track
        bytes.appendVLQ(0)
        bytes.append(contentsOf: [0xFF, 0x2F, 0x00])
        return bytes
    }

    private static func appendChunk(_ identifier: String, _ chunk: Data, to output: inout Data) {
        output.appendAscii(identifier)
        output.appendUInt32BE(UInt32(chunk.count))
        output.append(chunk)
    }
}

private extension Data {
    mutating func appendAscii(_ text: String) {
        append(contentsOf: Array(text.utf8))
    }

    mutating func appendUInt16BE(_ value: UInt16) {
        append(UInt8((value >> 8) & 0xFF))
        append(UInt8(value & 0xFF))
    }

    mutating func appendUInt32BE(_ value: UInt32) {
        append(UInt8((value >> 24) & 0xFF))
        append(UInt8((value >> 16) & 0xFF))
        append(UInt8((value >> 8) & 0xFF))
        append(UInt8(value & 0xFF))
    }

    /// MIDI 可变长度数量（VLQ），大端、每字节低 7 位，除最后一字节外最高位置 1。
    mutating func appendVLQ(_ value: UInt32) {
        var groups = [UInt8](repeating: 0, count: 5)
        var remaining = value
        var count = 0
        repeat {
            groups[count] = UInt8(remaining & 0x7F)
            remaining >>= 7
            count += 1
        } while remaining > 0

        // groups[0] 为最低 7 位组；从最高组向最低组输出。
        for index in stride(from: count - 1, through: 0, by: -1) {
            var byte = groups[index]
            if index > 0 { byte |= 0x80 }
            append(byte)
        }
    }
}
