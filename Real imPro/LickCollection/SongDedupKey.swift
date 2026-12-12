import Foundation

/// 歌单 / 外部旋律统一去重键（标题|作曲家，不区分大小写、去首尾空格）。
/// 单一事实源：PadRoot 与 LickCollectionStore / Mapper 共用，避免双写口径漂移（H2）。
enum SongDedupKey {
    static func normalized(title: String, composer: String) -> String {
        "\(title.trimmingCharacters(in: .whitespaces).lowercased())|\(composer.trimmingCharacters(in: .whitespaces).lowercased())"
    }

    static func normalized(song: JazzSong) -> String {
        normalized(title: song.title, composer: song.composer)
    }
}
