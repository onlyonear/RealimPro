import Foundation

/// 卷帘专用音名映射。
/// 与 JazzMidiPlayer.convertPitchToMidi 同公式 `(octave+1)*12+pc`，
/// 但失败语义不同：无法解析返回 nil（不兜底为 MIDI 0），避免把脏音画到最低音。
/// 全工程另有 Pad/Phone/MelodyTransformAdapter 多份近似实现，本模块不依赖 private 实现。
enum RollPitchMapping {
    static func midiNumber(from raw: String) -> Int? {
        let cleaned = raw
            .replacingOccurrences(of: " 前导", with: "")
            .lowercased()

        let parts = cleaned.split(separator: "/", omittingEmptySubsequences: false)
        let nameString: String
        let octave: Int

        if parts.count >= 2 {
            nameString = String(parts[0])
            octave = Int(parts[1]) ?? 4
        } else {
            // 兼容无八度老格式（播放器默认八度 4 = 中央 C）。
            nameString = cleaned
            octave = 4
        }

        let pitchClass: Int
        switch nameString {
        case "c": pitchClass = 0
        case "c#", "db": pitchClass = 1
        case "d": pitchClass = 2
        case "d#", "eb": pitchClass = 3
        case "e": pitchClass = 4
        case "f": pitchClass = 5
        case "f#", "gb": pitchClass = 6
        case "g": pitchClass = 7
        case "g#", "ab": pitchClass = 8
        case "a": pitchClass = 9
        case "a#", "bb": pitchClass = 10
        case "b": pitchClass = 11
        default: return nil
        }

        let midi = (octave + 1) * 12 + pitchClass
        return (0...127).contains(midi) ? midi : nil
    }
}
