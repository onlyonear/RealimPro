import Foundation

/// [M-E1b] MusicXML lead sheet 导出的纯工具：调号归一、拍号推断、音高拼写解析、XML 转义。
/// 不持有状态、不碰播放/UI。
enum LeadSheetSupport {
    /// MusicXML divisions 固定 120（quarter=120），与 App slot / chordSlots / LickScore 同源。
    static let divisions = 120

    struct Meter: Equatable {
        var beats: Int
        var beatType: Int
        var firstSpm: Int
        /// 检测到混合拍号时为 true；一期只写一个全局 `<time>`，不逐小节还原拍号变化。
        var mixedMeter: Bool
        var warning: String?
    }

    // MARK: - 调号

    enum KeyError: Error, LocalizedError {
        case unsupported(String)

        var errorDescription: String? {
            switch self {
            case .unsupported(let raw):
                return "Unsupported key for MusicXML export: \"\(raw)\"."
            }
        }
    }

    /// 把当前选择调号归一到 `LickScore.supportedKeyFifths` 的键名。
    /// - 旧小调后缀 `A-` / `Bb-` → `Am` / `Bbm`；
    /// - `Amin` / `A minor` / `Am` 统一为 `Am`；
    /// - 表外小调等音（如 `Dbm`）归一到表内关系调拼写（`C#m`）。
    /// 仅作用于导出查表，不修改全局 `selectedKey`。
    static func normalizedKey(_ raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return trimmed }

        let chars = Array(trimmed)
        let step = String(chars[0]).uppercased()
        var root = step
        var index = 1
        if chars.count > 1 && (chars[1] == "#" || chars[1] == "b") {
            root += String(chars[1])
            index = 2
        }

        let tail = index < chars.count ? String(chars[index...]).lowercased() : ""
        let compact = trimmed.lowercased().replacingOccurrences(of: " ", with: "")

        let isMinor: Bool
        if tail.hasPrefix("-") {
            // 旧写法：A-、Bb-（“-”表示小调）。
            isMinor = true
        } else if compact.contains("minor") {
            isMinor = true
        } else if tail == "m" || tail.hasPrefix("min") {
            // Am / Amin / minor 缩写；maj/major 不会命中。
            isMinor = true
        } else {
            isMinor = false
        }

        guard isMinor else { return root }
        let minorRoot = enharmonicMinorRoot[root] ?? root
        return minorRoot + "m"
    }

    /// 表外小调根音 → `supportedKeyFifths` 小调表使用的等音拼写。
    /// 仅小调分支使用；大调的 Db/Gb 等本就在大调表中，不受影响。
    private static let enharmonicMinorRoot: [String: String] = [
        "Db": "C#", "Gb": "F#", "Cb": "B",
        "D#": "Eb", "A#": "Bb", "Ab": "G#",
        "E#": "F", "B#": "C"
    ]

    static func fifths(for raw: String) throws -> Int {
        let normalized = normalizedKey(raw)
        guard let value = LickScore.supportedKeyFifths[normalized] else {
            throw KeyError.unsupported(raw)
        }
        return value
    }

    // MARK: - 拍号

    /// 一期拍号口径：优先使用歌曲 `timeSignature` 文本（可区分 3/4 与 6/8，二者 spm 都是 360）；
    /// 缺失时按首小节 spm 粗推断。检测到 spm 变化或歌曲标记混合拍号时只给警告，不逐小节写 `<time>`。
    static func meter(songTimeSignature: String?,
                      songMixedMeter: Bool,
                      measures: [GeneratedMeasure]) -> Meter {
        let fallbackSpm = measures.first?.slotsPerMeasure ?? 480
        let spmSet = Set(measures.map { $0.slotsPerMeasure > 0 ? $0.slotsPerMeasure : 480 })

        var beats = 4
        var beatType = 4
        if let text = songTimeSignature {
            let parts = text.split(separator: "/")
            if parts.count == 2,
               let b = Int(parts[0].trimmingCharacters(in: .whitespaces)),
               let bt = Int(parts[1].trimmingCharacters(in: .whitespaces)),
               b > 0, bt > 0 {
                beats = b
                beatType = bt
            }
        } else if fallbackSpm > 0 && fallbackSpm <= 360 {
            beats = 3
            beatType = 4
        }

        let mixed = songMixedMeter || spmSet.count > 1
        let warning = mixed
            ? "Mixed meter detected: lead sheet writes a single global time signature; per-measure meter changes are not reconstructed."
            : nil

        return Meter(beats: beats, beatType: beatType, firstSpm: fallbackSpm,
                     mixedMeter: mixed, warning: warning)
    }

    // MARK: - 音高拼写

    struct Pitch: Equatable {
        var step: String
        var alter: Int
        var octave: Int
    }

    /// 解析 `"E/5"` / `"F#/4"` / `"Bb/3"`；清理历史“前导”标记与空白。无法解析返回 nil。
    static func parsePitch(_ raw: String) -> Pitch? {
        let cleaned = raw
            .replacingOccurrences(of: " 前导", with: "")
            .trimmingCharacters(in: .whitespaces)

        let parts = cleaned.split(separator: "/", omittingEmptySubsequences: false)
        guard let name = parts.first, !name.isEmpty else { return nil }

        let chars = Array(name)
        let step = String(chars[0]).uppercased()
        guard ["C", "D", "E", "F", "G", "A", "B"].contains(step) else { return nil }

        var alter = 0
        if chars.count > 1 {
            switch chars[1] {
            case "#": alter = 1
            case "b": alter = -1
            default: break
            }
        }

        let octave = parts.count > 1 ? (Int(parts[1]) ?? 4) : 4
        return Pitch(step: step, alter: alter, octave: octave)
    }

    // MARK: - XML 转义

    /// 文本节点与属性统一转义五个实体；属性（如 `<kind text="...">`）必须覆盖引号。
    static func escape(_ text: String) -> String {
        text
            .replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
            .replacingOccurrences(of: "\"", with: "&quot;")
            .replacingOccurrences(of: "'", with: "&apos;")
    }
}
