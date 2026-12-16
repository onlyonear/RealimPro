import Foundation

/// [M-E1a] 导出文件名清理与时间戳。扩展名由 FileDocument 的 UTType 提供，
/// `baseName` 不含扩展名，避免 fileExporter 重复追加。
enum ExportFilename {
    static func baseName(title: String, date: Date = Date()) -> String {
        // 显式清理 POSIX/用户可见非法字符、反斜杠、冒号，以及换行与控制字符。
        let invalid = CharacterSet(charactersIn: "/\\:")
            .union(.controlCharacters)
            .union(.newlines)

        let cleaned = title
            .components(separatedBy: invalid)
            .joined(separator: "_")
            .trimmingCharacters(in: .whitespacesAndNewlines)

        let safe = cleaned.isEmpty ? "Untitled" : cleaned

        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyyMMdd-HHmm"
        return "\(safe)_\(formatter.string(from: date))"
    }
}
