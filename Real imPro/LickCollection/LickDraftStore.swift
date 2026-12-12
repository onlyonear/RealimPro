import Foundation

/// 草稿库读取结果：有效草稿和损坏条目分离，绝不自动删除用户文件。
struct LickDraftLibrary: Equatable {
    var documents: [LickEditorDocument]
    var failures: [LickDraftLoadFailure]

    static let empty = LickDraftLibrary(documents: [], failures: [])
}

/// 单个无法读取/解码的草稿。L1b 可据此提供导出、隔离或由用户确认删除。
struct LickDraftLoadFailure: Equatable, Identifiable {
    var id: URL { url }
    let url: URL
    let code: String
    let debugMessage: String

    var fileName: String { url.lastPathComponent }
}

/// Lick 编辑器草稿存储。
///
/// 硬边界：只能使用 `Documents/LickDrafts/`。
/// 不得写入 `Documents/ImportedMelodies/`，因为后者由启动孤儿清理和歌单引用恢复逻辑管理；
/// 未建立 playlist/trash 引用的 JSON 可能被清理。
struct LickDraftStore: Equatable {
    let directory: URL
    private let fileManager: FileManager

    init(directory: URL? = nil, fileManager: FileManager = .default) {
        self.fileManager = fileManager
        if let directory {
            self.directory = directory
        } else {
            let documents = fileManager.urls(for: .documentDirectory, in: .userDomainMask)[0]
            self.directory = documents.appendingPathComponent("LickDrafts", isDirectory: true)
        }
    }

    /// 保存草稿；文件名由 document.id 决定，重复保存覆盖同一草稿。
    @discardableResult
    func save(_ document: LickEditorDocument) throws -> URL {
        try fileManager.createDirectory(at: directory, withIntermediateDirectories: true)

        let data = try encoder().encode(document)

        let url = draftURL(id: document.id)
        try data.write(to: url, options: [.atomic])
        return url
    }

    func load(id: UUID) throws -> LickEditorDocument {
        let data = try Data(contentsOf: draftURL(id: id))
        return try decoder().decode(LickEditorDocument.self, from: data)
    }

    /// 逐文件读取草稿。单个文件损坏不会阻止其他草稿加载；损坏项保留 URL 和错误码。
    /// 只有目录枚举本身失败（如权限/目录不可用）才向外抛出。
    func loadAll() throws -> LickDraftLibrary {
        guard fileManager.fileExists(atPath: directory.path) else { return .empty }

        let urls = try fileManager.contentsOfDirectory(
            at: directory,
            includingPropertiesForKeys: [.contentModificationDateKey],
            options: [.skipsHiddenFiles]
        )
        let jsonURLs = urls
            .filter { $0.pathExtension.lowercased() == "json" }
            .sorted { $0.lastPathComponent < $1.lastPathComponent }

        let decoder = decoder()
        var documents: [LickEditorDocument] = []
        var failures: [LickDraftLoadFailure] = []

        for url in jsonURLs {
            do {
                let data = try Data(contentsOf: url)
                let document = try decoder.decode(LickEditorDocument.self, from: data)
                documents.append(document)
            } catch is DecodingError {
                failures.append(
                    LickDraftLoadFailure(
                        url: url,
                        code: "draft.decode_failed",
                        debugMessage: "The draft exists but its JSON could not be decoded."
                    )
                )
            } catch {
                failures.append(
                    LickDraftLoadFailure(
                        url: url,
                        code: "draft.read_failed",
                        debugMessage: "The draft file could not be read: \(error.localizedDescription)"
                    )
                )
            }
        }

        documents.sort { $0.updatedAt > $1.updatedAt }
        return LickDraftLibrary(documents: documents, failures: failures)
    }

    func delete(id: UUID) throws {
        let url = draftURL(id: id)
        guard fileManager.fileExists(atPath: url.path) else { return }
        try fileManager.removeItem(at: url)
    }

    /// 清空草稿目录内全部草稿（含损坏/不可解码文件）；目录不存在按空处理。
    /// 仅枚举本草稿目录，不触碰 Collection 目录或其他存储。
    func deleteAll() throws {
        guard fileManager.fileExists(atPath: directory.path) else { return }
        let urls = try fileManager.contentsOfDirectory(
            at: directory,
            includingPropertiesForKeys: nil,
            options: [.skipsHiddenFiles]
        )
        for url in urls where url.pathExtension.lowercased() == "json" {
            try fileManager.removeItem(at: url)
        }
    }

    func draftURL(id: UUID) -> URL {
        directory.appendingPathComponent("lick-draft-\(id.uuidString).json")
    }

    private static let iso8601WithFractionalSeconds: ISO8601DateFormatter = {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return formatter
    }()

    private func encoder() -> JSONEncoder {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .custom { date, encoder in
            var container = encoder.singleValueContainer()
            try container.encode(Self.iso8601WithFractionalSeconds.string(from: date))
        }
        return encoder
    }

    private func decoder() -> JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .custom { decoder in
            let container = try decoder.singleValueContainer()
            let text = try container.decode(String.self)
            guard let date = Self.iso8601WithFractionalSeconds.date(from: text) else {
                throw DecodingError.dataCorruptedError(
                    in: container,
                    debugDescription: "Invalid ISO8601 date: \(text)"
                )
            }
            return date
        }
        return decoder
    }
}
