import Foundation
import os

/// Lick Collection 持久化边界。
///
/// - 条目 `[JazzSong]`：UserDefaults（可注入 suite，便于探针隔离）。
/// - 源文档：`Documents/LickCollection/<id>.json`（可注入目录）。
/// - 旋律不落地：由 `LickPlaybackAdapter` 现算；本类型不持有旋律 JSON。
final class LickCollectionStore {
    private let defaults: UserDefaults
    private let directory: URL
    private let storeKey: String

    init(defaults: UserDefaults = .standard,
         directory: URL? = nil,
         storeKey: String = "lickPlaylist_v1") {
        self.defaults = defaults
        self.storeKey = storeKey
        let documents = FileManager.default
            .urls(for: .documentDirectory, in: .userDomainMask)[0]
        self.directory = directory ?? documents
            .appendingPathComponent("LickCollection", isDirectory: true)
    }

    // MARK: - 条目

    func loadSongs() -> [JazzSong] {
        guard let data = defaults.data(forKey: storeKey),
              let songs = try? JSONDecoder().decode([JazzSong].self, from: data)
        else { return [] }
        return songs
    }

    func song(byDocumentID id: UUID) -> JazzSong? {
        loadSongs().first { $0.lickDocumentID == id }
    }

    @discardableResult
    func upsert(_ song: JazzSong) -> [JazzSong] {
        var songs = loadSongs()
        if let idx = songs.firstIndex(where: { $0.lickDocumentID == song.lickDocumentID }) {
            songs[idx] = song
        } else {
            songs.append(song)
        }
        persist(songs)
        return songs
    }

    func delete(id: UUID) {
        var songs = loadSongs()
        songs.removeAll { $0.lickDocumentID == id }
        persist(songs)
        deleteDocument(id: id)
    }

    private func persist(_ songs: [JazzSong]) {
        do {
            let data = try JSONEncoder().encode(songs)
            defaults.set(data, forKey: storeKey)
        } catch {
            // 条目量小、Codable 稳定；失败留一条线索，避免"界面在、重启丢"无线索。
            os_log("⚠️ [LickStore] 条目持久化失败: %{public}@", error.localizedDescription)
        }
    }

    // MARK: - 源文档

    func saveDocument(_ document: LickEditorDocument) throws {
        try FileManager.default.createDirectory(
            at: directory, withIntermediateDirectories: true)
        let data = try JSONEncoder().encode(document)
        try data.write(to: documentURL(id: document.id))
    }

    func loadDocument(id: UUID) -> LickEditorDocument? {
        guard let data = try? Data(contentsOf: documentURL(id: id)),
              let doc = try? JSONDecoder().decode(LickEditorDocument.self, from: data)
        else { return nil }
        return doc
    }

    func deleteDocument(id: UUID) {
        try? FileManager.default.removeItem(at: documentURL(id: id))
    }

    private func documentURL(id: UUID) -> URL {
        directory.appendingPathComponent("\(id.uuidString).json")
    }
}
