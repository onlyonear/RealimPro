//
//  ChordChartView.swift
//  RealimPro
//
//  C1（iReal 风格静态和弦谱）纯展示视图。
//  - 输入 ChordChartSong，不订阅播放状态、不持有播放器、不触发 stop()。
//  - 排版：根音大字 + 性质后缀小字（角标式）；纵线贴合和弦行高；头部仅保留歌名。
//  - 纵线模型：每格右侧按 普通单线 / 段落双纵线 / 全曲终止线 绘制；每行首格补一条起线。
//  C1b：可选叠加 Chord Degrees / Key Sections 辅助行（数据来自 ChordChartAnalysisMapper）。
//       关闭分析时不渲染辅助行，内容总高严格回到 C1 r2 的 46pt。
//  - 播放高亮/自动跟随（C2）、反复导航记号（C3）不在本批。
//

import SwiftUI

typealias ChartMapper = ChordChartAnalysisMapper

struct ChordChartView: View {
    let song: ChordChartSong

    // C1 首版排版常量（真机目验后可调；列数/字号持久化归 C3）。
    private let rootSize: CGFloat = 38
    private let qualitySize: CGFloat = 18
    private let bassSize: CGFloat = 26
    private let chordRowHeight: CGFloat = 46
    private let badgeHeight: CGFloat = 18
    private let gridSpacing: CGFloat = 26
    /// LazyVGrid 列间距；分析色块向列缝对称外扩一半以跨小节连续（对齐五线谱 JS）。
    private let columnGap: CGFloat = 14
    private let sectionRed = Color(red: 0.78, green: 0.27, blue: 0.22)

    // C1b 分析叠加（默认全关，保持 C1 外观与 Preview 兼容）。
    var overlays: [Int: ChartMapper.MeasureOverlay] = [:]
    var showsDegrees: Bool = false
    var showsKeySections: Bool = false

    // C2a 播放跟随（默认 nil/0：不高亮、不自动滚动，Preview 与旧调用零变化）。
    /// 高亮和弦所在小节 / 该小节可见 chord 下标（可能与滚动小节不同，见 C2a v1.1）。
    var highlightMeasureID: Int? = nil
    var highlightChordIndex: Int? = nil
    /// 自动滚动目标小节与单调 token；View 在 token 变化时 scrollTo。
    var scrollTargetMeasureID: Int? = nil
    var scrollToken: Int = 0
    var scrollAnimated: Bool = true
    /// 用户手动滚动回调（预留）。
    /// [C2a-r1] 暂不通过挂 DragGesture 接线：simultaneous DragGesture 会与 ScrollView
    /// 原生 pan 竞争，导致谱面（尤其横屏可滚动行程较短时）难以上下滑动。手动挂起改由
    /// 后续“滚动偏移 + 程序滚动时间窗”方案识别；当前版本换小节仍自动居中（规格允许的降级）。
    var onUserBeginScroll: (() -> Void)? = nil

    private var showsAccessory: Bool { showsDegrees || showsKeySections }
    private let accessorySpacing: CGFloat = 2
    private let accessoryHeight: CGFloat = 15
    /// 关闭分析 = 46（r2 已验收密度）；打开任一辅助行 = 46 + 2 + 15 = 63。
    private var contentHeight: CGFloat {
        showsAccessory ? chordRowHeight + accessorySpacing + accessoryHeight : chordRowHeight
    }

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
                ScrollViewReader { proxy in
                ScrollView(.vertical, showsIndicators: true) {
                    VStack(alignment: .leading, spacing: 10) {
                        header
                        LazyVGrid(
                            columns: Array(
                                repeating: GridItem(.flexible(), spacing: columnGap),
                                count: columns
                            ),
                            alignment: .leading,
                            spacing: gridSpacing
                        ) {
                            ForEach(Array(song.measures.enumerated()), id: \.element.id) { index, measure in
                                let isRowEnd = (index + 1) % columns == 0
                                    || index == song.measures.count - 1
                                MeasureCell(
                                    measure: measure,
                                    reserveLabelSlot: labeledRows.contains(index / columns),
                                    showsLeadingBar: index % columns == 0,
                                    bleedLeading: index % columns != 0,
                                    bleedTrailing: !isRowEnd,
                                    columnGap: columnGap,
                                    trailingBar: ChordChartFormatter.trailingBarline(
                                        index: index,
                                        measureCount: song.measures.count,
                                        sectionStartIndices: sectionStarts
                                    ),
                                    overlay: overlays[measure.id],
                                    showsDegrees: showsDegrees,
                                    showsKeySections: showsKeySections,
                                    rootRowHeight: chordRowHeight,
                                    contentHeight: contentHeight,
                                    accessorySpacing: accessorySpacing,
                                    accessoryHeight: accessoryHeight,
                                    badgeHeight: badgeHeight,
                                    sectionRed: sectionRed,
                                    rootSize: rootSize,
                                    qualitySize: qualitySize,
                                    bassSize: bassSize,
                                    highlightedChordIndex: highlightMeasureID == measure.id
                                        ? highlightChordIndex : nil
                                )
                                .id("chord-measure-\(measure.id)")
                            }
                        }
                    }
                    .padding(.horizontal, 18)
                    // [C1b-r1] 标题与左上悬浮键同一行（按钮中心 y≈30），谱面整体上移。
                    .padding(.top, 8)
                    .padding(.bottom, 28)
                    // [C2a-r1] 不在内容上挂 DragGesture：会与 ScrollView 原生滚动竞争导致滑不动。
                    // 手动滚动挂起待偏移检测方案（见 onUserBeginScroll 注释）。
                }
                .onChange(of: scrollToken) { _ in
                    // C2a：仅小节变化产生新 token；同小节和弦变化不滚动。
                    guard let target = scrollTargetMeasureID else { return }
                    let anchorID = "chord-measure-\(target)"
                    if scrollAnimated {
                        withAnimation(.easeOut(duration: 0.2)) {
                            proxy.scrollTo(anchorID, anchor: .center)
                        }
                    } else {
                        var transaction = Transaction()
                        transaction.disablesAnimations = true
                        withTransaction(transaction) {
                            proxy.scrollTo(anchorID, anchor: .center)
                        }
                    }
                }
                } // ScrollViewReader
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
            // 与左上 44pt 按钮热区同高，标题垂直居中后与 # / 切换键同一行。
            .frame(height: 44)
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
    /// 是否向左侧/右侧列缝延伸色块（行首不向左、行尾不向右）。
    let bleedLeading: Bool
    let bleedTrailing: Bool
    let columnGap: CGFloat
    let trailingBar: ChordChartFormatter.TrailingBarline

    /// 小节线与和弦行之间的 HStack 间距（与下方 body 的 spacing 保持一致）。
    private let barChordGap: CGFloat = 6
    private var leadingBarWidth: CGFloat { showsLeadingBar ? 2 : 0 }
    private var trailingBarWidth: CGFloat {
        switch trailingBar {
        case .single: return 2
        case .sectionDouble: return 2 + 3 + 2       // 两条 2pt，间距 3
        case .finalThick: return 2 + 3 + 4         // 细 2 + 间距 3 + 粗 4
        }
    }
    /// 和弦行外缘到 HStack 外缘（含小节线与间距）的距离，供色块延伸到小节线下方。
    private var leadingPaintInset: CGFloat {
        showsLeadingBar ? barChordGap + leadingBarWidth : 0
    }
    private var trailingPaintInset: CGFloat { barChordGap + trailingBarWidth }

    // C1b 分析叠加与统一高度链。
    let overlay: ChartMapper.MeasureOverlay?
    let showsDegrees: Bool
    let showsKeySections: Bool
    let rootRowHeight: CGFloat
    let contentHeight: CGFloat
    let accessorySpacing: CGFloat
    let accessoryHeight: CGFloat

    let badgeHeight: CGFloat
    let sectionRed: Color
    let rootSize: CGFloat
    let qualitySize: CGFloat
    let bassSize: CGFloat
    /// C2a：本小节当前应高亮的可见 chord 下标；nil 表示本小节无高亮（高亮可能在别的小节）。
    let highlightedChordIndex: Int?

    private var showsAccessory: Bool { showsDegrees || showsKeySections }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            if reserveLabelSlot {
                badge
                    .frame(height: badgeHeight)
            }

            HStack(alignment: .top, spacing: barChordGap) {
                if showsLeadingBar {
                    barLine(width: 2).zIndex(1)
                }

                if measure.chords.isEmpty {
                    Color.clear
                        .frame(maxWidth: .infinity)
                        .frame(height: contentHeight)
                } else {
                    WeightedChordRow(
                        chords: measure.chords,
                        overlay: overlay,
                        showsDegrees: showsDegrees,
                        showsKeySections: showsKeySections,
                        rootRowHeight: rootRowHeight,
                        contentHeight: contentHeight,
                        accessorySpacing: accessorySpacing,
                        accessoryHeight: accessoryHeight,
                        rootSize: rootSize,
                        qualitySize: qualitySize,
                        bassSize: bassSize,
                        leadingPaintInset: leadingPaintInset,
                        trailingPaintInset: trailingPaintInset,
                        columnBleed: columnGap / 2,
                        bleedLeading: bleedLeading,
                        bleedTrailing: bleedTrailing,
                        highlightedIndex: highlightedChordIndex
                    )
                    .zIndex(0)
                }

                trailingBarView.zIndex(1)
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
            .frame(width: width, height: contentHeight)
    }
}

// MARK: - 按权重横向分布的和弦行

private struct WeightedChordRow: View {
    let chords: [ChordChartChord]

    // C1b
    let overlay: ChartMapper.MeasureOverlay?
    let showsDegrees: Bool
    let showsKeySections: Bool
    let rootRowHeight: CGFloat
    let contentHeight: CGFloat
    let accessorySpacing: CGFloat
    let accessoryHeight: CGFloat

    let rootSize: CGFloat
    let qualitySize: CGFloat
    let bassSize: CGFloat

    // C1b-r1 色块外扩几何（由 MeasureCell 按小节线宽度/列缝计算）。
    let leadingPaintInset: CGFloat
    let trailingPaintInset: CGFloat
    let columnBleed: CGFloat
    let bleedLeading: Bool
    let bleedTrailing: Bool
    /// C2a：当前播放高亮的可见 chord 下标。
    let highlightedIndex: Int?

    private let hSpacing: CGFloat = 10
    private let minChordWidth: CGFloat = 40
    // 与 SheetMusicView 内联 JS 一致：Degrees 0.10、Key Sections 0.16。
    private let degreePaintAlpha: Double = 0.10
    private let ksPaintAlpha: Double = 0.16
    private let brickBrown = Color(red: 0x8b / 255.0, green: 0x5e / 255.0, blue: 0x00 / 255.0)

    var body: some View {
        GeometryReader { geo in
            let frames = layoutFrames(in: geo.size.width)
            let widths = frames.map(\.w)

            ZStack(alignment: .topLeading) {
                // C1b-r1：Degrees(alpha 0.10) / Key Sections(alpha 0.16) 连续色带。
                // 色块向和弦间距、小节线两侧与列缝外扩，相邻同色/异色都在间隙中点相接；
                // 小节线由 MeasureCell 以 zIndex 压在色带之上。降级/NC 位无色。
                if showsDegrees || showsKeySections {
                    ForEach(Array(frames.enumerated()), id: \.offset) { index, frame in
                        if let color = paintColor(at: index) {
                            let ext = paintExtensions(at: index)
                            Rectangle()
                                .fill(color)
                                .frame(
                                    width: frame.w + ext.left + ext.right,
                                    height: contentHeight
                                )
                                .offset(x: frame.x - ext.left, y: 0)
                        }
                    }
                }

                // C2a 播放高亮：位于分析色带之上、和弦文字之下；不拦截点按。
                if let hi = highlightedIndex, hi < frames.count {
                    let frame = frames[hi]
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(Color.accentColor.opacity(0.13))
                        .overlay(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .stroke(Color.accentColor.opacity(0.55), lineWidth: 2)
                        )
                        .frame(width: frame.w + 8, height: contentHeight - 2)
                        .offset(x: frame.x - 4, y: 1)
                        .allowsHitTesting(false)
                }

                HStack(alignment: .top, spacing: hSpacing) {
                    ForEach(Array(chords.enumerated()), id: \.offset) { index, chord in
                        chordCell(chord, index: index)
                            .frame(width: widths[index], alignment: .leading)
                    }
                }
            }
        }
        .frame(height: contentHeight)
    }

    /// 与 HStack 布局一致的累加帧（固定 width + hSpacing），供底层色块定位。
    private func layoutFrames(in containerWidth: CGFloat) -> [(x: CGFloat, w: CGFloat)] {
        let totalWeight = chords.reduce(0.0) { $0 + $1.weight }
        let gaps = hSpacing * CGFloat(max(0, chords.count - 1))
        let usable = max(0, containerWidth - gaps)

        var frames: [(x: CGFloat, w: CGFloat)] = []
        var cursor: CGFloat = 0
        for chord in chords {
            let w = max(
                minChordWidth,
                usable * CGFloat(chord.weight / (totalWeight > 0 ? totalWeight : 1))
            )
            frames.append((cursor, w))
            cursor += w + hSpacing
        }
        return frames
    }

    /// 首尾和弦向外延伸到小节线/列缝；中间和弦各覆盖一半 chord 间距。
    private func paintExtensions(at index: Int) -> (left: CGFloat, right: CGFloat) {
        let last = chords.count - 1
        let left: CGFloat = (index == 0)
            ? leadingPaintInset + (bleedLeading ? columnBleed : 0)
            : hSpacing / 2
        let right: CGFloat = (index == last)
            ? trailingPaintInset + (bleedTrailing ? columnBleed : 0)
            : hSpacing / 2
        return (left, right)
    }

    /// Degrees 用级数功能色（0.10）；Key Sections 用调中心色（0.16）。互斥显示。
    private func paintColor(at index: Int) -> Color? {
        if showsDegrees,
           let hex = degreeTag(at: index)?.colorHex,
           let parsed = ChordChartColor.parse(hex) {
            return parsed.opacity(degreePaintAlpha)
        }
        if showsKeySections,
           let pc = ksTag(at: index)?.tonalPC,
           let hex = Optional(PostProcessorFull.color(forTonalCenter: pc)),
           let parsed = ChordChartColor.parse(hex) {
            return parsed.opacity(ksPaintAlpha)
        }
        return nil
    }

    // MARK: 单个和弦：大字行 + 可选分析辅助行

    @ViewBuilder
    private func chordCell(_ chord: ChordChartChord, index: Int) -> some View {
        let degree = degreeTag(at: index)
        let ks = ksTag(at: index)

        VStack(alignment: .leading, spacing: accessorySpacing) {
            chordText(chord.display)
                .frame(height: rootRowHeight, alignment: .top)

            if showsDegrees || showsKeySections {
                accessoryView(degree: degree, ks: ks)
                    .frame(height: accessoryHeight, alignment: .leading)
            }
        }
        .padding(.horizontal, 2)
    }

    @ViewBuilder
    private func accessoryView(degree: ChartMapper.DegreeTag?,
                               ks: ChartMapper.KeySectionTag?) -> some View {
        if showsDegrees {
            if let degree {
                Text(degree.label)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundColor(ChordChartColor.parse(degree.colorHex) ?? .secondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
            } else {
                Color.clear
            }
        } else if showsKeySections {
            if let span = ks?.spanText {
                Text(span)
                    .font(.system(size: 11, weight: .bold))
                    .foregroundColor(Color(white: 0.1))
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
            } else if let brick = ks?.brickText {
                Text(brick)
                    .font(.system(size: 10))
                    .foregroundColor(brickBrown)
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
            } else {
                Color.clear
            }
        } else {
            Color.clear
        }
    }

    private func degreeTag(at index: Int) -> ChartMapper.DegreeTag? {
        guard showsDegrees, let tags = overlay?.degrees, index < tags.count else { return nil }
        return tags[index]
    }

    private func ksTag(at index: Int) -> ChartMapper.KeySectionTag? {
        guard showsKeySections, let tags = overlay?.keySections, index < tags.count else { return nil }
        return tags[index]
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

// MARK: - 颜色解析（Chord Degrees colorHex / KS PC 取色）

private enum ChordChartColor {
    /// 支持 `#RRGGBB` / `RRGGBB`；非法返回 nil（调用方回退 .secondary）。
    static func parse(_ hex: String) -> Color? {
        var s = hex.trimmingCharacters(in: .whitespacesAndNewlines)
        if s.hasPrefix("#") { s.removeFirst() }
        guard s.count == 6, let value = UInt64(s, radix: 16) else { return nil }
        let r = Double((value >> 16) & 0xFF) / 255.0
        let g = Double((value >> 8) & 0xFF) / 255.0
        let b = Double(value & 0xFF) / 255.0
        return Color(red: r, green: g, blue: b)
    }
}
