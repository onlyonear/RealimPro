//
//  BuiltinStandardsLibrary.swift
//  Real imPro
//
//  内置「Jazz Standards / 爵士标准曲」纯和弦骨架曲库加载器（99 首）。
//
//  设计原则：
//  1. 只引用工程已有类型（JazzSong / JazzPlaylist），不重复定义、不改动引擎与 solo 算法。
//  2. 数据来自随包编译的 builtin_jazz_standards.json（离线管线已保证：每小节至少一个
//     和弦、无空骨架、无旋律层字段、风格族标签保留）。
//  3. 纯和声层：不建旋律层、不接地区门控（RegionGate）、不读解禁日字段。
//  4. 主程序类型不可 Codable，先用私有可 Codable DTO 解码，再一次性转 JazzSong。
//

import Foundation

// MARK: - 对外模型

/// 内置纯和弦标准曲库（固定不可隐藏，单曲不进废纸篓）
struct BuiltinStandardsLibrary {
    /// 英文分组名："Jazz Standards"
    let name: String
    /// 中文分组名："爵士标准曲"
    let nameZh: String
    let songs: [JazzSong]

    /// 可直接挂到现有 playlists 的播放列表
    var playlist: JazzPlaylist {
        JazzPlaylist(name: name, songs: songs)
    }
}

// MARK: - 加载入口

enum BuiltinStandardsLoader {

    static let fileName = "builtin_jazz_standards"
    static let fileExtension = "json"

    enum LoadError: Error, LocalizedError {
        case fileMissing(String)
        case decodeFailed(Error)
        case empty

        var errorDescription: String? {
            switch self {
            case .fileMissing(let n):  return "内置标准曲库资源缺失：\(n).\(BuiltinStandardsLoader.fileExtension)"
            case .decodeFailed(let e): return "内置标准曲库解析失败：\(e.localizedDescription)"
            case .empty:               return "内置标准曲库为空"
            }
        }
    }

    /// 工程入口：从 Bundle 加载（默认主 Bundle）
    static func load(bundle: Bundle = .main) throws -> BuiltinStandardsLibrary {
        guard let url = bundle.url(forResource: fileName, withExtension: fileExtension) else {
            throw LoadError.fileMissing(fileName)
        }
        let data = try Data(contentsOf: url)
        return try load(from: data)
    }

    /// 可测试入口：直接喂 JSON Data
    static func load(from data: Data) throws -> BuiltinStandardsLibrary {
        let dto: LibraryDTO
        do {
            let decoder = JSONDecoder()
            dto = try decoder.decode(LibraryDTO.self, from: data)
        } catch {
            throw LoadError.decodeFailed(error)
        }
        let songs = (dto.songs ?? []).map { StandardsConverter.convert($0) }
        guard !songs.isEmpty else { throw LoadError.empty }
        return BuiltinStandardsLibrary(
            name: dto.playlistName ?? "Jazz Standards",
            nameZh: dto.playlistNameZh ?? "爵士标准曲",
            songs: songs
        )
    }
}

// MARK: - Codable DTO（字段全部容错 Optional，缺字段不崩）

private struct LibraryDTO: Codable {
    let playlistName: String?
    let playlistNameZh: String?
    let songCount: Int?
    let songs: [SongDTO]?
}

private struct SongDTO: Codable {
    let title: String?
    let composer: String?
    let key: String?
    let timeSignature: String?
    let style: String?
    let tempo: Int?
    let regionTag: String?   // 容错保留，本批不参与门控
    let measures: [MeasureDTO]?
}

private struct MeasureDTO: Codable {
    let chord: String?
    let chordSlots: [ChordSlotDTO]?
}

private struct ChordSlotDTO: Codable {
    let chord: String?
    let startSlot: Int?
}

// MARK: - DTO -> JazzSong 转换

private enum StandardsConverter {

    static func convert(_ dto: SongDTO) -> JazzSong {
        var measures: [[String]] = []
        for measure in (dto.measures ?? []) {
            let slots = measure.chordSlots ?? []
            let chords = slots.compactMap { $0.chord }.filter { !$0.isEmpty }
            if chords.isEmpty {
                // 兜底：用小节主和弦占满整小节
                measures.append([measure.chord ?? ""])
            } else {
                measures.append(chords)
            }
        }

        return JazzSong(
            title: dto.title ?? "Unknown",
            composer: dto.composer ?? "",
            style: dto.style ?? "Medium Swing",
            tempo: dto.tempo ?? 120,
            key: dto.key ?? "C",
            timeSignature: dto.timeSignature ?? "4/4",
            measures: measures
        )
    }
}
