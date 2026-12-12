import Foundation

/// 可被 UI/JS 桥消费的编辑器失败。
///
/// `code` 是稳定机器码，L1b 的 SwiftUI/WKWebView 应按 code 做英文本地化。
/// `debugMessage` 只包含英文诊断和原始关联值，不承担最终 UI 文案。
struct LickEditorFailure: Error, Equatable, Codable {
    let code: String
    let debugMessage: String

    static let unknownCode = "unknown"

    static func from(_ error: Error) -> LickEditorFailure {
        if let editorError = error as? LickEditorError {
            return LickEditorFailure(
                code: editorError.code,
                debugMessage: editorError.debugMessage
            )
        }

        if error is LickContractError {
            let contractError = error as! LickContractError
            let context = associatedValueContext(error)
            let message = context.isEmpty
                ? contractError.lickCode
                : "\(contractError.lickCode): \(context)"
            return LickEditorFailure(code: contractError.lickCode, debugMessage: message)
        }

        return LickEditorFailure(
            code: unknownCode,
            debugMessage: String(describing: error)
        )
    }

    /// 提取枚举关联值标签，例如 measure=0,tick=480；不调用中文 description。
    private static func associatedValueContext(_ error: Error) -> String {
        let mirror = Mirror(reflecting: error)
        let parts = mirror.children.compactMap { child -> String? in
            guard let label = child.label else { return nil }
            return "\(label)=\(child.value)"
        }
        return parts.joined(separator: ", ")
    }
}

/// L1b UI 使用的英文文案映射。后续本地化时只替换这一层，reducer code 保持稳定。
enum LickEditorCopy {
    static func englishMessage(for failure: LickEditorFailure) -> String {
        englishMessage(code: failure.code)
    }

    static func englishMessage(code: String) -> String {
        switch code {
        case "editor.no_selection":
            return "Select a note first."
        case "editor.measure_full":
            return "This measure is full. Add a measure or choose a shorter duration."
        case "editor.caret_outside":
            return "The caret is outside the score."
        case "editor.interval_overlap":
            return "This duration overlaps an existing note."
        case "editor.key_change_with_notes_unsupported":
            return "Change key before entering notes. Respelling existing notes will be added later."
        case "editor.chord_requires_selection":
            return "Select a note before adding a chord."
        case "editor.unresolved_chord":
            return "That chord symbol is not in the built-in chord library."
        case "editor.caret_before_start":
            return "The caret cannot move before the start."
        case "editor.rest_cannot_replace_pitch":
            return "A rest cannot take a pitch."
        case "editor.rest_cannot_tie":
            return "A rest cannot be tied."

        case "contract.unsupported_time_signature":
            return "Only 4/4 is supported in this version."
        case "contract.unsupported_key":
            return "Use C, F, Bb, or Eb in this version."
        case "contract.invalid_tempo":
            return "Tempo must be between 40 and 240 BPM."
        case "contract.empty_score":
            return "The score is empty."
        case "contract.invalid_measure_start":
            return "A measure boundary is invalid."
        case "contract.events_not_sorted":
            return "Notes must stay in chronological order."
        case "contract.event_outside_measure":
            return "That duration crosses a measure boundary."
        case "contract.overlapping_events":
            return "This duration overlaps an existing note."
        case "contract.missing_pitch":
            return "A note is missing its pitch."
        case "contract.rest_has_pitch":
            return "A rest cannot have a pitch."
        case "contract.chord_outside_measure":
            return "The chord is outside its measure."
        case "contract.duplicate_chord_position":
            return "A chord already exists at this position."
        case "contract.chord_without_note_position":
            return "Attach the chord to a note or the first beat of a measure."
        case "contract.inconsistent_chord_model":
            return "The chord spelling is inconsistent."
        case "contract.invalid_duration":
            return "That duration is invalid."
        case "contract.unsupported_duration":
            return "That duration is not supported in this version."
        case "contract.fractional_duration":
            return "That duration creates a fractional tick and cannot be quantized safely."
        case "contract.invalid_pitch_spell":
            return "The note spelling is invalid."
        case "contract.pitch_out_of_range",
             "contract.pitch_outside_p1_range":
            return "Notes must be between A2 and G6."
        case "contract.pitch_midi_mismatch",
             "contract.invalid_natural_pitch":
            return "The spelled pitch does not match the MIDI note."
        case "contract.unsupported_accidental":
            return "That accidental is not supported."
        case "contract.invalid_chord_symbol",
             "contract.unsupported_chord_suffix":
            return "That chord symbol is not supported by the built-in chord library."
        case "contract.unsupported_gap":
            return "This rhythm leaves a gap that cannot be filled exactly. Choose a compatible duration."
        case "contract.invalid_tie":
            return "That note cannot be tied to the next note."

        case "draft.read_failed":
            return "A draft could not be read."
        case "draft.decode_failed":
            return "A draft is damaged and could not be opened."

        default:
            return "The score could not be updated."
        }
    }
}

extension LickContractError {
    /// 稳定的底层乐谱合约错误码。L0 枚举本身保持不变，映射放在 L1a/L1b 边界层。
    var lickCode: String {
        switch self {
        case .unsupportedTimeSignature:
            return "contract.unsupported_time_signature"
        case .unsupportedKey:
            return "contract.unsupported_key"
        case .invalidTempo:
            return "contract.invalid_tempo"
        case .emptyScore:
            return "contract.empty_score"
        case .invalidMeasureStart:
            return "contract.invalid_measure_start"
        case .eventsNotSorted:
            return "contract.events_not_sorted"
        case .eventOutsideMeasure:
            return "contract.event_outside_measure"
        case .overlappingEvents:
            return "contract.overlapping_events"
        case .missingPitch:
            return "contract.missing_pitch"
        case .restHasPitch:
            return "contract.rest_has_pitch"
        case .chordOutsideMeasure:
            return "contract.chord_outside_measure"
        case .duplicateChordPosition:
            return "contract.duplicate_chord_position"
        case .chordWithoutNotePosition:
            return "contract.chord_without_note_position"
        case .inconsistentChordModel:
            return "contract.inconsistent_chord_model"
        case .invalidDuration:
            return "contract.invalid_duration"
        case .unsupportedDuration:
            return "contract.unsupported_duration"
        case .fractionalDuration:
            return "contract.fractional_duration"
        case .invalidPitchSpell:
            return "contract.invalid_pitch_spell"
        case .pitchOutOfRange:
            return "contract.pitch_out_of_range"
        case .pitchOutsideP1Range:
            return "contract.pitch_outside_p1_range"
        case .pitchMidiMismatch:
            return "contract.pitch_midi_mismatch"
        case .invalidNaturalPitch:
            return "contract.invalid_natural_pitch"
        case .unsupportedAccidental:
            return "contract.unsupported_accidental"
        case .invalidChordSymbol:
            return "contract.invalid_chord_symbol"
        case .unsupportedChordSuffix:
            return "contract.unsupported_chord_suffix"
        case .unsupportedGap:
            return "contract.unsupported_gap"
        case .invalidTie:
            return "contract.invalid_tie"
        }
    }
}
