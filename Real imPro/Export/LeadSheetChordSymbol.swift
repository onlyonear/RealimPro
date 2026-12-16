import Foundation

/// [M-E1b] lead sheet 和弦标记解析：根音/斜杠 bass、已知 kind 或未知原文。
///
/// - 已知后缀：`ChordSymbolMapper.resolve` 得到 canonical，再复用
///   `LickChord.kindForCanonical`（与 Lick 录入/校验同一映射，不复制表）。
/// - 未知后缀但根音可解析：保留原文，由 Writer 写入 `<kind text="原文">other</kind>`。
/// - NC / 空 / 根音无法解析：返回 nil，由 slicer 计数跳过（一期不导出 NC）。
enum LeadSheetChordSymbol {
    struct Bass: Equatable {
        let step: String
        let alter: Int
    }

    struct Model: Equatable {
        let rootStep: String
        let rootAlter: Int
        /// 已知和弦的 MusicXML `<kind>`；未知后缀时为 nil（此时 `unknownText` 非空）。
        let kind: String?
        /// 无法识别的后缀原文（仍保留可解析的根音）。
        let unknownText: String?
        let bass: Bass?
        let original: String

        var isUnknown: Bool { unknownText != nil }
    }

    static func parse(_ raw: String) -> Model? {
        let symbol = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !symbol.isEmpty else { return nil }

        let normalizedForNC = symbol.uppercased().replacingOccurrences(of: ".", with: "")
        if normalizedForNC == "NC" || normalizedForNC == "N C" {
            return nil
        }

        let slashParts = symbol.split(separator: "/", maxSplits: 1).map(String.init)
        let body = slashParts[0].trimmingCharacters(in: .whitespaces)
        guard let root = parseRoot(body) else { return nil }

        // 斜杠后的 bass 独立解析；解析失败不影响主体和弦。
        let bass: Bass?
        if slashParts.count == 2 {
            bass = parseRoot(slashParts[1]).map { Bass(step: $0.step, alter: $0.alter) }
        } else {
            bass = nil
        }

        if let resolved = ChordSymbolMapper.resolve(body) {
            let kind = LickChord.kindForCanonical(resolved.canonical)
            return Model(rootStep: root.step, rootAlter: root.alter,
                         kind: kind, unknownText: nil, bass: bass, original: symbol)
        } else {
            // 根音合法但后缀超出宽表：保留原文，避免静默丢和弦。
            return Model(rootStep: root.step, rootAlter: root.alter,
                         kind: nil, unknownText: body, bass: bass, original: symbol)
        }
    }

    private struct Root {
        let step: String
        let alter: Int
    }

    /// 与 `LickChord.parseRoot` 同语义（该方法为 private，导出模块自建只读解析）。
    private static func parseRoot(_ text: String) -> Root? {
        let trimmed = text.trimmingCharacters(in: .whitespaces)
        let chars = Array(trimmed)
        guard let first = chars.first,
              ["C", "D", "E", "F", "G", "A", "B"].contains(String(first).uppercased()) else {
            return nil
        }
        var alter = 0
        if chars.count > 1 {
            if chars[1] == "#" { alter = 1 }
            else if chars[1] == "b" { alter = -1 }
        }
        return Root(step: String(first).uppercased(), alter: alter)
    }
}
