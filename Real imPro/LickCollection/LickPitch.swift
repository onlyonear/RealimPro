import Foundation

/// 临时升降号的显式拼写。等音在 Lick 录入器中保留用户选择，例如 C#4 与 Db4 不互相覆盖。
enum LickAccidental: String, Codable, Equatable {
    case doubleFlat
    case flat
    case natural
    case sharp
    case doubleSharp

    var alter: Int {
        switch self {
        case .doubleFlat: return -2
        case .flat: return -1
        case .natural: return 0
        case .sharp: return 1
        case .doubleSharp: return 2
        }
    }

    var musicXMLName: String {
        switch self {
        case .doubleFlat: return "double-flat"
        case .flat: return "flat"
        case .natural: return "natural"
        case .sharp: return "sharp"
        case .doubleSharp: return "double-sharp"
        }
    }
}

/// 一个单旋律音高。
///
/// 同时保存 MIDI 与 MusicXML 拼写（step/alter/octave），避免 Cb5 被简单音高表误写成 B4。
/// P1 按实际音高输出，不输出 `<transpose>`；Bb/Eb 调号只影响记谱升降号。
struct LickPitch: Codable, Equatable {
    /// 录入音域对齐爵士旋律 / 中音萨克斯实用区：下探 A2、上探 G6（MIDI 45–91）。越界直接提示，不静默升降八度。
    static let supportedMIDIRange = 45...91

    var midi: Int
    var step: String
    var alter: Int
    var octave: Int
    var accidental: LickAccidental?

    init(step: String,
         alter: Int,
         octave: Int,
         accidental: LickAccidental? = nil) throws {
        let normalizedStep = step.uppercased()
        guard LickPitch.naturalSemitone[normalizedStep] != nil else {
            throw LickContractError.invalidPitchSpell(step: step, alter: alter, octave: octave)
        }
        guard (-2...2).contains(alter) else {
            throw LickContractError.invalidPitchSpell(step: step, alter: alter, octave: octave)
        }
        self.step = normalizedStep
        self.alter = alter
        self.octave = octave
        self.accidental = accidental
        self.midi = LickPitch.midiValue(step: normalizedStep, alter: alter, octave: octave)
        try validate()
    }

    /// 从 MIDI 构造；黑键拼写优先使用显式 accidental，否则按调号选择升/降体系。
    init(midi: Int,
         keyFifths: Int = 0,
         accidental: LickAccidental? = nil) throws {
        guard (0...127).contains(midi) else {
            throw LickContractError.pitchOutOfRange(midi)
        }

        let pitchClass = midi % 12
        let spelling: (step: String, alter: Int)

        if let accidental {
            switch accidental {
            case .sharp:
                guard let resolved = LickPitch.sharpSpelling[pitchClass] else {
                    throw LickContractError.pitchOutOfRange(midi)
                }
                spelling = resolved
            case .flat:
                guard let resolved = LickPitch.flatSpelling[pitchClass] else {
                    throw LickContractError.pitchOutOfRange(midi)
                }
                spelling = resolved
            case .natural:
                guard let natural = LickPitch.naturalSpelling[pitchClass] else {
                    throw LickContractError.invalidNaturalPitch(midi)
                }
                spelling = natural
            case .doubleSharp, .doubleFlat:
                // P1 键盘不产生重升/重降的特殊等音；直接拼写可走 step/alter 指定初始化器。
                throw LickContractError.unsupportedAccidental(accidental.rawValue)
            }
        } else if keyFifths < 0 {
            guard let resolved = LickPitch.flatSpelling[pitchClass] else {
                throw LickContractError.pitchOutOfRange(midi)
            }
            spelling = resolved
        } else {
            guard let resolved = LickPitch.sharpSpelling[pitchClass] else {
                throw LickContractError.pitchOutOfRange(midi)
            }
            spelling = resolved
        }

        let naturalBase = LickPitch.naturalSemitone[spelling.step] ?? 0
        let resolvedOctave = (midi - naturalBase - spelling.alter) / 12 - 1
        try self.init(step: spelling.step,
                      alter: spelling.alter,
                      octave: resolvedOctave,
                      accidental: accidental)
    }

    func validate() throws {
        guard (0...127).contains(midi) else {
            throw LickContractError.pitchOutOfRange(midi)
        }
        guard LickPitch.supportedMIDIRange.contains(midi) else {
            throw LickContractError.pitchOutsideP1Range(midi)
        }
        let recomputed = LickPitch.midiValue(step: step, alter: alter, octave: octave)
        guard recomputed == midi else {
            throw LickContractError.pitchMidiMismatch(midi: midi, recomputed: recomputed)
        }
    }

    var musicXMLAccidentalName: String? {
        if let accidental {
            return accidental.musicXMLName
        }
        switch alter {
        case -2: return LickAccidental.doubleFlat.musicXMLName
        case -1: return LickAccidental.flat.musicXMLName
        case 1: return LickAccidental.sharp.musicXMLName
        case 2: return LickAccidental.doubleSharp.musicXMLName
        default: return nil
        }
    }

    private static let naturalSemitone: [String: Int] = [
        "C": 0, "D": 2, "E": 4, "F": 5, "G": 7, "A": 9, "B": 11
    ]

    private static let sharpSpelling: [Int: (step: String, alter: Int)] = [
        0: ("C", 0), 1: ("C", 1), 2: ("D", 0), 3: ("D", 1),
        4: ("E", 0), 5: ("F", 0), 6: ("F", 1), 7: ("G", 0),
        8: ("G", 1), 9: ("A", 0), 10: ("A", 1), 11: ("B", 0)
    ]

    private static let flatSpelling: [Int: (step: String, alter: Int)] = [
        0: ("C", 0), 1: ("D", -1), 2: ("D", 0), 3: ("E", -1),
        4: ("E", 0), 5: ("F", 0), 6: ("G", -1), 7: ("G", 0),
        8: ("A", -1), 9: ("A", 0), 10: ("B", -1), 11: ("B", 0)
    ]

    private static let naturalSpelling: [Int: (step: String, alter: Int)] = [
        0: ("C", 0), 2: ("D", 0), 4: ("E", 0), 5: ("F", 0),
        7: ("G", 0), 9: ("A", 0), 11: ("B", 0)
    ]

    private static func midiValue(step: String, alter: Int, octave: Int) -> Int {
        let base = naturalSemitone[step] ?? 0
        return (octave + 1) * 12 + base + alter
    }

    /// 对手色系等音拼写（C# ↔ Db）。仅支持 abs(alter)==1 的黑键；自然音 / 重升降无对手，
    /// 由调用方置灰并在 Reducer 层静默 no-op，不进入有效拼写路径。MIDI 与八度保持不变。
    func enharmonic() throws -> LickPitch {
        guard abs(alter) == 1 else {
            throw LickContractError.invalidPitchSpell(step: step, alter: alter, octave: octave)
        }
        let target: LickAccidental = (alter == 1) ? .flat : .sharp
        return try LickPitch(midi: midi, keyFifths: 0, accidental: target)
    }
}
