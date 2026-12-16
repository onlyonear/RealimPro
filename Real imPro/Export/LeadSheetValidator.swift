import Foundation

/// [M-E1b] 导出后粗校验：用现有 MusicXMLParser 回环，确认不是“看似成功但无法解析”的文件。
///
/// 边界（v3 裁定 §4.4）：只断言
/// - 解析器无 `parseError`；
/// - 小节数与导出一致；
/// - 确实写了和弦时能读回非空 harmony（DEBUG 断言，避免对未知 kind 文本差异做 Release 硬拦截）。
/// 不要求 grace/tie/tuplet 计数与量化导入器完全一致。
enum LeadSheetValidator {
    static func validate(data: Data,
                         expectedMeasures: Int,
                         wroteHarmony: Bool) throws {
        let score = MusicXMLParser.parse(data: data)

        if let parseError = score.parseError, !parseError.isEmpty {
            throw LeadSheetExportError.loopbackFailed("parser error: \(parseError)")
        }

        guard score.measures.count == expectedMeasures else {
            throw LeadSheetExportError.loopbackFailed(
                "measure count mismatch: xml=\(score.measures.count), expected=\(expectedMeasures)")
        }

        if wroteHarmony {
            let harmonyCount = score.measures.reduce(0) { $0 + $1.harmonies.count }
            if harmonyCount == 0 {
                #if DEBUG
                assertionFailure("[M-E1b] loopback expected harmonies but parser read none")
                #endif
            }
        }
    }
}
