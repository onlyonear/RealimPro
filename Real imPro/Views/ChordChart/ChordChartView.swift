//
//  ChordChartView.swift
//  RealimPro
//
//  C1（iReal 风格静态和弦谱）纯展示视图。
//  - 输入 ChordChartSong，不订阅播放状态、不持有播放器、不触发 stop()。
//  - 排版：根音大字 + 性质后缀小字（角标式）；纵线贴合和弦行高；头部仅保留歌名。
//  - 纵线模型：每格右侧按 普通单线 / 段落双纵线 / 全曲终止线 绘制；每行首格补一条起线。
//  - 播放高亮/自动跟随（C2）、反复导航记号（C3）不在本批。
//

import SwiftUI

struct ChordChartView: View {
    let song: ChordChartSong

    // C1 首版排版常量（真机目验后可调；列数/字号持久化归 C3）。
    private let rootSize: CGFloat = 38
    private let qualitySize: CGFloat = 18
    private let bassSize: CGFloat = 26
    private let chordRowHeight: CGFloat = 46
    private let badgeHeight: CGFloat = 18
    private let gridSpacing: CGFloat = 26
    private let sectionRed = Color(red: 0.78, green: 0.27, blue: 0.22)

    var body: some View {
        GeometryReader { geo in
            let columns = ChordChartFormatter.columnCount(containerWidth: Double(geo.size.width))
            let sectionStarts = Set(
                song.measures.compactMap { $0.sectionLabel != nil ? $0.id : nil }
            )
            // 含段落标的“视觉行”：整行统一预留标签高度，避免有 A/B 标的小节把和弦挤低。
            let labeledRows = Set(
                song.measures.enumerated().compactMap { index, measure in
                    measure.sectionLabel != nil ? index / columns : nil
                }
            )

            if song.measures.isEmpty {
                emptyState
            } else {
                ScrollView(.vertical, showsIndicators: true) {
                    VStack(alignment: .leading, spacing: 18) {
                        header
                        LazyVGrid(
                            columns: Array(
                                repeating: GridItem(.flexible(), spacing: 14),
                                count: columns
                            ),
                            alignment: .leading,
                            spacing: gridSpacing
                        ) {
                            ForEach(Array(song.measures.enumerated()), id: \.element.id) { index, measure in
                                MeasureCell(
                                    measure: measure,
                                    reserveLabelSlot: labeledRows.contains(index / columns),
                                    showsLeadingBar: index % columns == 0,
                                    trailingBar: ChordChartFormatter.trailingBarline(
                                        index: index,
                                        measureCount: song.measures.count,
                                        sectionStartIndices: sectionStarts
                                    ),
                                    chordRowHeight: chordRowHeight,
                                    badgeHeight: badgeHeight,
                                    sectionRed: sectionRed,
                                    rootSize: rootSize,
                                    qualitySize: qualitySize,
                                    bassSize: bassSize
                                )
                            }
                        }
                    }
                    .padding(.horizontal, 18)
                    // 为左上角悬浮谱式切换键（44pt 热区 + 顶部间距）预留空间。
                    .padding(.top, 52)
                    .padding(.bottom, 28)
                }
            }
        }
        .background(Color.white)
        .clipShape(RoundedRectangle(cornerRadius: 12))
    }

    // MARK: Header（C1：仅保留歌名；风格/BPM/调号/拍号/作者按需求移除）

    private var header: some View {
        Text(song.title)
            .font(.system(size: 24, weight: .bold))
            .lineLimit(2)
            .minimumScaleFactor(0.6)
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity)
    }

    private var emptyState: some View {
        VStack(spacing: 10) {
            Image(systemName: "music.text")
                .font(.system(size: 34))
                .foregroundColor(.gray.opacity(0.6))
            Text("No chord chart available for this song.")
                .font(.subheadline)
                .foregroundColor(.secondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(40)
    }
}

// MARK: - 小节格

private struct MeasureCell: View {
    let measure: ChordChartMeasure
    /// 本格所在视觉行是否需要为段落标预留统一高度（无论本格是否真有标签）。
    let reserveLabelSlot: Bool
    /// 每行第一格绘制左侧起线。
    let showsLeadingBar: Bool
    let trailingBar: ChordChartFormatter.TrailingBarline

    let chordRowHeight: CGFloat
    let badgeHeight: CGFloat
    let sectionRed: Color
    let rootSize: CGFloat
    let qualitySize: CGFloat
    let bassSize: CGFloat

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            if reserveLabelSlot {
                badge
                    .frame(height: badgeHeight)
            }

            HStack(alignment: .top, spacing: 6) {
                if showsLeadingBar {
                    barLine(width: 2)
                }

                if measure.chords.isEmpty {
                    Color.clear
                        .frame(maxWidth: .infinity)
                        .frame(height: chordRowHeight)
                } else {
                    WeightedChordRow(
                        chords: measure.chords,
                        rowHeight: chordRowHeight,
                        rootSize: rootSize,
                        qualitySize: qualitySize,
                        bassSize: bassSize
                    )
                }

                trailingBarView
            }
        }
        .padding(.vertical, 4)
    }

    @ViewBuilder
    private var badge: some View {
        if let label = measure.sectionLabel {
            Text(label)
                .font(.caption2)
                .fontWeight(.bold)
                .foregroundColor(.white)
                .padding(.horizontal, 6)
                .padding(.vertical, 2)
                .background(sectionRed)
                .clipShape(RoundedRectangle(cornerRadius: 4))
        } else {
            Color.clear
        }
    }

    @ViewBuilder
    private var trailingBarView: some View {
        switch trailingBar {
        case .single:
            barLine(width: 2)
        case .sectionDouble:
            // 段落结束：两条等粗细线，间距 3pt。
            HStack(alignment: .top, spacing: 3) {
                barLine(width: 2)
                barLine(width: 2)
            }
        case .finalThick:
            // 全曲终止：细线 + 粗线。
            HStack(alignment: .top, spacing: 3) {
                barLine(width: 2)
                barLine(width: 4)
            }
        }
    }

    private func barLine(width: CGFloat) -> some View {
        Rectangle()
            .fill(Color.black.opacity(0.85))
            .frame(width: width, height: chordRowHeight)
    }
}

// MARK: - 按权重横向分布的和弦行

private struct WeightedChordRow: View {
    let chords: [ChordChartChord]
    let rowHeight: CGFloat
    let rootSize: CGFloat
    let qualitySize: CGFloat
    let bassSize: CGFloat

    private let hSpacing: CGFloat = 10
    private let minChordWidth: CGFloat = 40

    var body: some View {
        GeometryReader { geo in
            let totalWeight = chords.reduce(0.0) { $0 + $1.weight }
            let gaps = hSpacing * CGFloat(max(0, chords.count - 1))
            let usable = max(0, geo.size.width - gaps)

            HStack(alignment: .top, spacing: hSpacing) {
                ForEach(Array(chords.enumerated()), id: \.offset) { _, chord in
                    chordText(chord.display)
                        .lineLimit(1)
                        .minimumScaleFactor(0.4)
                        .frame(
                            width: max(
                                minChordWidth,
                                usable * CGFloat(chord.weight / (totalWeight > 0 ? totalWeight : 1))
                            ),
                            alignment: .leading
                        )
                }
            }
        }
        .frame(height: rowHeight)
    }

    /// 根音大字 + 性质后缀小字（角标式，基线对齐，贴近 iReal）；slash bass 用次大字。
    private func chordText(_ display: String) -> Text {
        let (body, bass) = ChordChartFormatter.splitSlash(display)

        var text: Text
        if let parts = ChordChartFormatter.splitRootSuffix(body) {
            text = Text(parts.root)
                .font(.system(size: rootSize, weight: .bold))
            if !parts.suffix.isEmpty {
                text = text
                    + Text(parts.suffix)
                        .font(.system(size: qualitySize, weight: .semibold))
            }
        } else {
            // NC / 无法拆分的 token：整体按根字号显示。
            text = Text(body)
                .font(.system(size: rootSize, weight: .bold))
        }

        if let bass = bass {
            text = text
                + Text("/")
                    .font(.system(size: qualitySize, weight: .semibold))
                + Text(bass)
                    .font(.system(size: bassSize, weight: .bold))
        }
        return text
    }
}
