import SwiftUI

struct PlaylistGroupHeader: View {
    let name: String
    let count: Int
    let isExpanded: Bool

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: "chevron.right")
                .font(.caption2.weight(.semibold))
                .foregroundColor(.secondary)
                .rotationEffect(.degrees(isExpanded ? 90 : 0))
                .animation(.easeInOut(duration: 0.15), value: isExpanded)
                .frame(width: 12)
            Text(name)
                .font(.subheadline.weight(.semibold))
                .foregroundColor(.primary)
            Text("· \(count)")
                .font(.caption)
                .foregroundColor(.secondary)
            Spacer()
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
        .frame(minHeight: 44)   // G3：整行可点，保证最小 44pt 热区（视觉 padding 不变）
        .background(Color.gray.opacity(0.08))
    }
}

// MARK: - 歌曲行视图
struct SongRow: View {
    let song: JazzSong
    let isSelected: Bool
    var badge: String? = nil   // 可选骨架标注；默认 nil，现有全部调用零影响
    var masterTag: String? = nil   // 可选大师名（For Soloist 区分同名版本）；默认 nil 零影响
    /// 是否为 Lick 条目（仅决定副标题调号展示；默认 false，普通歌曲/废纸篓行零影响）。
    var isLick: Bool = false
    /// 是否隐藏作曲家署名（仅 Jazz Standards 内置组按来源传入；默认 false，其余行零影响）。
    var hideComposer: Bool = false

    var body: some View {
        // [Lick 副标题修复 20261209] 历史内置 Demo 的 composer 为空，导致第二行副标题被整体隐藏；
        // 对 Lick 来源在“显示层”兜底为 User Lick（与新建 Lick 默认值一致）。
        // 仅用于展示，不回写 song、不参与 SongDedupKey，避免 externalMelodies 旧键漂移/孤儿键。
        let composerText: String? = {
            if !song.composer.isEmpty { return song.composer }
            if song.source == LickScoreToPlaylistMapper.lickSource {
                return LickBlankLickSpec.defaultComposer
            }
            return nil
        }()
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 4) {
                    Text(song.title)
                        .font(.subheadline)
                        .fontWeight(isSelected ? .bold : .regular)
                    if let masterTag = masterTag {
                        // 大师名小胶囊：同名曲（如两位大师的 Now's The Time）一眼可分
                        Text(masterTag)
                            .font(.system(size: 9, weight: .medium))
                            .foregroundColor(.secondary)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 2)
                            .background(Color.secondary.opacity(0.14), in: Capsule())
                    }
                    if song.hasMixedTimeSignature {
                        Text("⚠️")
                            .font(.caption2)
                            .foregroundColor(.orange)
                    }
                }
                if let badge = badge {
                    // 骨架标注：保留真实作曲家；第二行补回拍号 + Harmonic Skeleton · N bars
                    if let c = composerText {
                        Text(c)
                            .font(.caption2)
                            .foregroundColor(.secondary)
                    }
                    Text("\(song.timeSignature) · \(badge)")
                        .font(.caption2)
                        .foregroundColor(.secondary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                } else if hideComposer {
                    // Standards 内置组：不展示作曲家署名，副标题只留 类型 · 拍号 · 小节数
                    let styleSlot = isLick ? song.key : song.style
                    Text("\(styleSlot) · \(song.timeSignature) · \(song.measures.count) \(NSLocalizedString("小节", comment: ""))")
                        .font(.caption2)
                        .foregroundColor(.secondary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                } else if let c = composerText {
                    // WP6：副信息补拍号与小节数（全平台共用、一处改三端显）；窄屏缩字兜底，一行不截断
                    // Lick 行第二槽位展示调号（直取 song.key 原值，简洁格式）；普通歌曲行维持风格标签。
                    let styleSlot = isLick ? song.key : song.style
                    Text("\(c) · \(styleSlot) · \(song.timeSignature) · \(song.measures.count) \(NSLocalizedString("小节", comment: ""))")
                        .font(.caption2)
                        .foregroundColor(.secondary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                }
            }
            
            Spacer()

            Text("\(song.tempo)")
                .font(.caption2)
                .foregroundColor(.secondary)
                .monospacedDigit()
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(isSelected ? Color.blue.opacity(0.1) : Color.clear)
        .contentShape(Rectangle())
    }
}

// MARK: - ⚙️ 设置面板视图
