import Foundation

/// [M3-b1b] 伴奏活动块按当前播放头派生的纯查询。
///
/// 替代 M3-b1a 及之前 `PianoRollStore.updateActiveBackingWindow` 每帧扫描并发布的
/// `activeBackingIDs` 集合：现在只在卷帘动态叶子绘制时按当前显示头即时计算，
/// 不经过 `@Published`、不唤醒 Pad 或静态层。区间语义与历史实现逐字一致。
enum PianoRollActiveNotes {
    /// - Returns: 当前 head 落在 `[start, start+duration)` 内、轨道为 piano/bass 且可见的音符 id。
    static func backingIDs(head: Double,
                           notes: [PianoRollNote],
                           visibleTracks: Set<PianoRollTrack>) -> Set<String> {
        var ids = Set<String>()
        ids.reserveCapacity(8)
        for note in notes {
            guard (note.track == .piano || note.track == .bass),
                  visibleTracks.contains(note.track) else { continue }
            if note.startSlot <= head, head < note.startSlot + note.durationSlots {
                ids.insert(note.id)
            }
        }
        return ids
    }
}
