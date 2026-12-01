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

    var body: some View {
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
                    if !song.composer.isEmpty {
                        Text(song.composer)
                            .font(.caption2)
                            .foregroundColor(.secondary)
                    }
                    Text("\(song.timeSignature) · \(badge)")
                        .font(.caption2)
                        .foregroundColor(.secondary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                } else if !song.composer.isEmpty {
                    // WP6：副信息补拍号与小节数（全平台共用、一处改三端显）；窄屏缩字兜底，一行不截断
                    Text("\(song.composer) · \(song.style) · \(song.timeSignature) · \(song.measures.count) \(NSLocalizedString("小节", comment: ""))")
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
