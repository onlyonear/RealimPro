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
import UIKit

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

    // C2c-1 Trading 走带（默认 nil：不挂几何上报、不显示 HUD/头像，C2a 与 Preview 零变化）。
    var tradingPlayhead: ChordTradingPlayhead? = nil

    /// 仅 Trading 且形状门通过时，由 cell GeometryReader 上报的小节 frame（grid 坐标空间）。
    @State private var tradingMeasureFrames: [Int: CGRect] = [:]

    // [C2c-3b 定稿] S1.1 曲线/锚点 A/B 无显著差异，固定为验收默认；
    // S1.2 列间隙连续化真机认可并转正，DEBUG/Release 均启用，调试开关与菜单已移除。
    private var scrollVariant: ChordTradingScrollVariant { .v0EaseInOut032 }
    private var scrollAnchor: ChordTradingScrollAnchor { .center }
    private var gapFlowEnabled: Bool { true }

    /// Trading 形状门是否通过（不依赖高频 slot，只在配置/形状变化时计算）。
    private var tradingShapeValid: Bool {
        guard let ph = tradingPlayhead else { return false }
        return ChordTradingBarMapper.shapeGate(config: ph.config, shape: ph.shape) == nil
    }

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
                                // [C2c-1] 仅 Trading 且形状门通过时上报小节几何；
                                // 非 Trading 不挂 GeometryReader，保持 C2a 已验收层级。
                                .background {
                                    if tradingPlayhead != nil && tradingShapeValid {
                                        GeometryReader { gp in
                                            Color.clear.preference(
                                                key: ChordMeasureFrameKey.self,
                                                value: [measure.id: gp.frame(
                                                    in: .named(ChordTradingLayout.spaceName))]
                                            )
                                        }
                                    }
                                }
                            }
                        }
                        .coordinateSpace(name: ChordTradingLayout.spaceName)
                        .onPreferenceChange(ChordMeasureFrameKey.self) { frames in
                            // 布局/换行变化才整体写入；slot 帧不经过这里，避免逐帧扩散。
                            ChordTradingProbe.preference(measureCount: frames.count) // C2c-3b-S1.0 DEBUG 计数
                            tradingMeasureFrames = frames
                        }
                        .overlay {
                            // [C2c-1] 头像走带叶子层（TimelineView 限叶子，不重算 grid 主体）。
                            if let ph = tradingPlayhead, tradingShapeValid {
                                ChordTradingMarkerLayer(
                                    playhead: ph,
                                    frames: tradingMeasureFrames,
                                    columns: columns,
                                    measureIDs: song.measures.map(\.id),
                                    proxy: proxy,
                                    variant: scrollVariant,
                                    anchor: scrollAnchor,
                                    columnGap: columnGap,
                                    gapFlowEnabled: gapFlowEnabled)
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
        .overlay(alignment: .bottom) {
            // [C2c-1] 回合 HUD：形状门降级时仍显示（轮次进度）；终态 slot=nil 时叶子自隐藏。
            if let ph = tradingPlayhead {
                ChordTradingHUD(playhead: ph)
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

    // [C4a] 间距随和弦数收紧；槽宽严格按权重归一，不再使用会把总宽抬出容器的 40pt 硬下限。
    private var gap: CGFloat { ChordChartTextFit.gap(forChordCount: chords.count) }
    /// chordCell 每侧水平内边距（与 chordCell 的 .padding(.horizontal, 2) 对齐，度量需扣除）。
    private let cellHPadding: CGFloat = 2
    /// 根音/bass 变音号相对各自字母字号的比例，以及上移量（按对应字号的 em 比例）。
    private let accidentalRatio: CGFloat = 0.60
    private let accidentalLiftEm: CGFloat = 0.24
    /// 性质后缀轻微上提（em），贴近 iReal 角标层级。
    private let qualityLiftEm: CGFloat = 0.06
    /// slash 字号相对 bass 字号的比例。
    private let slashRatioToBass: CGFloat = 0.78
    /// [C4a.1] slash 与整个 bass 组相对主根音基线的下沉量（按 bass 字号 em），贴近 iReal 低音偏下排版。
    private let bassSinkEm: CGFloat = 0.16
    /// 同一小节统一缩放下限（38pt 根音最低约 19pt）。
    private let minBarScale: CGFloat = 0.50
    /// 字体度量与 SwiftUI 存在误差时的二次缩放安全网（相对已缩放字号）；正常数据不应触发。
    private let safetyMinimumScaleFactor: CGFloat = 0.5
    /// 上标上移后在 46pt 行高内预留的顶部内边距（不改变行高与外部几何）。
    private let topInset: CGFloat = 1
    // 与 SheetMusicView 内联 JS 一致：Degrees 0.10、Key Sections 0.16。
    private let degreePaintAlpha: Double = 0.10
    private let ksPaintAlpha: Double = 0.16
    private let brickBrown = Color(red: 0x8b / 255.0, green: 0x5e / 255.0, blue: 0x00 / 255.0)

    var body: some View {
        GeometryReader { geo in
            let frames = layoutFrames(in: geo.size.width)
            let widths = frames.map(\.w)
            // [C4a] 用与渲染一致的分段基准字体量自然宽，按本小节“最挤和弦”求统一缩放。
            let naturals = chords.map { naturalTextWidth($0.display) }
            let barScale = ChordChartTextFit.uniformScale(
                availableWidths: widths.map { max(0, $0 - cellHPadding * 2) },
                naturalWidths: naturals,
                minScale: minBarScale)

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

                HStack(alignment: .top, spacing: gap) {
                    ForEach(Array(chords.enumerated()), id: \.offset) { index, chord in
                        chordCell(chord, index: index, scale: barScale)
                            .frame(width: widths[index], alignment: .leading)
                    }
                }
            }
        }
        .frame(height: contentHeight)
    }

    /// 与 HStack 布局一致的累加帧（严格归一槽宽 + gap），供底层色块/高亮定位。
    private func layoutFrames(in containerWidth: CGFloat) -> [(x: CGFloat, w: CGFloat)] {
        let widths = ChordChartTextFit.slotWidths(
            weights: chords.map(\.weight),
            containerWidth: containerWidth,
            gap: gap)

        var frames: [(x: CGFloat, w: CGFloat)] = []
        var cursor: CGFloat = 0
        for w in widths {
            frames.append((cursor, w))
            cursor += w + gap
        }
        return frames
    }

    /// 首尾和弦向外延伸到小节线/列缝；中间和弦各覆盖一半 chord 间距。
    private func paintExtensions(at index: Int) -> (left: CGFloat, right: CGFloat) {
        let last = chords.count - 1
        let left: CGFloat = (index == 0)
            ? leadingPaintInset + (bleedLeading ? columnBleed : 0)
            : gap / 2
        let right: CGFloat = (index == last)
            ? trailingPaintInset + (bleedTrailing ? columnBleed : 0)
            : gap / 2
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
    private func chordCell(_ chord: ChordChartChord, index: Int, scale: CGFloat) -> some View {
        let degree = degreeTag(at: index)
        let ks = ksTag(at: index)

        // [C4a.1] 缩放后文本行盒变小，按实际行高在 rootRowHeight 内垂直居中；
        // scale=1 时居中内边距小于 topInset，仍回退到 topInset，保持大和弦原顶部位置不变。
        let scaledLineHeight = UIFont.systemFont(
            ofSize: rootSize * scale, weight: .bold).lineHeight
        let rootTopPad = max(topInset, (rootRowHeight - scaledLineHeight) / 2)

        VStack(alignment: .leading, spacing: accessorySpacing) {
            chordText(chord.display, scale: scale)
                .padding(.top, rootTopPad)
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

    /// [C4a] 按 `ChordChartFormatter.displayRuns` 分段渲染：
    /// 根音字母大、根音变音号小且上标、性质后缀小字轻上提、slash bass 次大；
    /// 所有字号与 baseline 偏移统一乘本小节 `scale`（只缩不放）。
    /// 最外层 lineLimit + minimumScaleFactor 仅作字体度量误差的安全网。
    private func chordText(_ display: String, scale s: CGFloat) -> some View {
        let runs = ChordChartFormatter.displayRuns(display)

        var text = Text("")
        for run in runs {
            text = text + Text(run.text)
                .font(font(for: run.role, scale: s))
                .baselineOffset(baselineOffset(for: run.role, scale: s))
        }

        return text
            .lineLimit(1)
            .minimumScaleFactor(safetyMinimumScaleFactor)
            .allowsTightening(true)
    }

    private func baseFontSize(for role: ChordChartFormatter.DisplayRun.Role) -> CGFloat {
        switch role {
        case .rootLetter, .plain:
            return rootSize
        case .rootAccidental:
            return rootSize * accidentalRatio
        case .quality:
            return qualitySize
        case .slash:
            return bassSize * slashRatioToBass
        case .bassLetter, .bassQuality:
            return bassSize
        case .bassAccidental:
            return bassSize * accidentalRatio
        }
    }

    private func fontWeight(for role: ChordChartFormatter.DisplayRun.Role) -> Font.Weight {
        switch role {
        case .quality:
            return .semibold
        case .slash:
            return .medium
        default:
            return .bold
        }
    }

    private func font(for role: ChordChartFormatter.DisplayRun.Role, scale s: CGFloat) -> Font {
        .system(size: baseFontSize(for: role) * s, weight: fontWeight(for: role))
    }

    private func baselineOffset(for role: ChordChartFormatter.DisplayRun.Role,
                                scale s: CGFloat) -> CGFloat {
        switch role {
        case .rootAccidental:
            return rootSize * accidentalLiftEm * s
        case .quality:
            return rootSize * qualityLiftEm * s
        // [C4a.1] slash 与整个 bass 组下沉到主基线之下；bass 变音号在下沉后的 bass 基线上再做上标。
        case .slash, .bassLetter, .bassQuality:
            return -bassSize * bassSinkEm * s
        case .bassAccidental:
            return bassSize * (accidentalLiftEm - bassSinkEm) * s
        default:
            return 0
        }
    }

    /// 用与 `chordText` 完全一致的分段和基准字体度量自然宽度。
    /// baselineOffset 只改变字形纵向位置，不影响文本宽度，故不参与度量。
    /// 度量使用 scale=1 基准字号；缩放后宽度按线性 `natural * barScale` 估算。
    private func naturalTextWidth(_ display: String) -> CGFloat {
        let runs = ChordChartFormatter.displayRuns(display)
        guard !runs.isEmpty else { return 0 }

        let attributed = NSMutableAttributedString()
        for run in runs {
            let uiFont = UIFont.systemFont(
                ofSize: baseFontSize(for: run.role),
                weight: uiFontWeight(for: run.role))
            attributed.append(NSAttributedString(
                string: run.text,
                attributes: [.font: uiFont]))
        }
        return ceil(attributed.size().width)
    }

    private func uiFontWeight(for role: ChordChartFormatter.DisplayRun.Role) -> UIFont.Weight {
        switch role {
        case .quality:
            return .semibold
        case .slash:
            return .medium
        default:
            return .bold
        }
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

// MARK: - C2c-1 Trading 回合 HUD + 头像走带
//
// 分层：
//  · PURE 区为只依赖基础类型的推导（slot→小节/轮次/进度、形状门、头像裁决），
//    可被 /tmp harness 按 C2C1-PURE 标记抽取后用 macOS swiftc 直接编译断言；
//  · View 区为独立叶子 TimelineView：高频 slot 刷新只重算叶子，不扩散到
//    ChordChartView grid 主体，也不写入任何逐帧布局状态。
//  本特性不改 ChordChartFollowModel / ChordFollowTimeline（逐和弦高亮归 C2c-2）。

// C2C1-PURE-START

/// Trading 实际发声引擎类别（由 Coordinator 按 Active/Passive 模式裁决后 latch）。
enum TradingAvatarEngine: String, Equatable {
    case activeRepeat
    case activeRepeatAndRectify
    case activeModifyAndRectify
    case activeGrammar
    case activeTransform
    case passiveGrammar
    case passiveGrammarAndTransform
    case passiveDL
}

/// start 时锁定的传输配置；渲染期不读可变 repeatCount/roadmap/generatedSolo。
struct TradingTransportConfiguration: Equatable {
    let roadmapCount: Int
    let slotsPerBar: Int
    let barsPerTurn: Int
    let repeatCount: Int
    let baseTurns: Int
    let countInBars: Int
    let userStarts: Bool
    let engine: TradingAvatarEngine
}

/// chord 谱侧形状输入（全局拍号 + 导入/导航标志 + 小节数）。
struct ChordTradingShapeInput: Equatable {
    let chartMeasureCount: Int
    let chartSlotsPerBar: Int
    let hasMixedMeter: Bool
    let repeatsNotExpanded: Bool
    let navigationNotExpanded: Bool
}

/// 头像解析结果。
enum TradingAvatarKind: Equatable {
    /// 用户轮固定为 App 猫图标（关联值为 imageset 名）。
    case userCat(String)
    /// 可加载的真实大师 imageset。
    case master(String)
    /// 非大师/无法权威映射时的 SF Symbol 兜底。
    case systemFallback(String)
}

/// 单帧走带推导结果。chartBar=nil 表示形状降级、越界或终态：不把位置造假到 0。
struct ChordTradingFrame: Equatable {
    var isCountIn: Bool
    var isUserTurn: Bool
    var derivedTurn: Int
    var turnFraction: Double
    var barFraction: Double
    var globalBar: Int
    var chartBar: Int?
    var shapeValid: Bool
    var gateReason: String?
}

enum ChordTradingBarMapper {
    /// 电脑侧兜底 SF Symbol（后续可替换为 RealimPro 专属电脑形象）。
    static let fallbackSymbol = "pianokeys"
    /// 用户轮猫图标 imageset（同时是基础语法的 LaunchIcon，电脑侧必须拒绝）。
    static let userCatName = "LaunchIcon"

    /// 由全局拍号换算每小节 slot：quarterBeats = numerator*4/denominator，1 拍=120 slot。
    /// 4/4=480、3/4 与 6/8=360；无法解析返回 nil。
    static func expectedSlotsPerBar(timeSignature: String) -> Int? {
        let parts = timeSignature.split(separator: "/")
        guard parts.count == 2,
              let n = Int(parts[0].trimmingCharacters(in: .whitespaces)),
              let d = Int(parts[1].trimmingCharacters(in: .whitespaces)),
              n > 0, d > 0 else { return nil }
        let quarterBeats = Double(n) * 4.0 / Double(d)
        return Int((quarterBeats * 120.0).rounded())
    }

    /// 形状门：nil=可贴具体小节；非 nil=降级原因（只显示 HUD/轮次进度）。
    static func shapeGate(config c: TradingTransportConfiguration,
                          shape s: ChordTradingShapeInput) -> String? {
        if s.repeatsNotExpanded || s.navigationNotExpanded { return "internalNavigation" }
        if s.hasMixedMeter { return "mixedMeter" }
        if c.slotsPerBar <= 0 || c.barsPerTurn <= 0 || c.roadmapCount <= 0 { return "invalidGrid" }
        if s.chartSlotsPerBar != c.slotsPerBar { return "slotsMismatch" }
        if s.chartMeasureCount != c.roadmapCount { return "countMismatch" }
        if s.chartMeasureCount % c.barsPerTurn != 0 { return "turnGridMismatch" }
        return nil
    }

    /// 由高频 slot 纯推导走带帧。slot=nil（时钟停止/终态）返回 nil，调用方不得当 0。
    static func frame(slot raw: Double?,
                      config c: TradingTransportConfiguration,
                      shape s: ChordTradingShapeInput) -> ChordTradingFrame? {
        guard let raw else { return nil }
        let gate = shapeGate(config: c, shape: s)
        let valid = gate == nil
        let turnLength = c.barsPerTurn * c.slotsPerBar

        // count-in（负 slot）：在第 0 小节就位、不前进；首轮角色由 latch userStarts 决定。
        if raw < 0 {
            return ChordTradingFrame(
                isCountIn: true,
                isUserTurn: c.userStarts,
                derivedTurn: 0,
                turnFraction: 0,
                barFraction: 0,
                globalBar: 0,
                chartBar: valid ? 0 : nil,
                shapeValid: valid,
                gateReason: gate)
        }

        let slot = max(0, raw)
        let spb = Double(c.slotsPerBar)
        let globalBar = Int(floor(slot / spb))
        let barFraction = (slot.truncatingRemainder(dividingBy: spb)) / spb

        let derivedTurn: Int
        let turnFraction: Double
        if turnLength > 0 {
            let tl = Double(turnLength)
            derivedTurn = Int(floor(slot / tl))
            turnFraction = (slot.truncatingRemainder(dividingBy: tl)) / tl
        } else {
            derivedTurn = 0
            turnFraction = 0
        }

        // 多遍外部 repeat：globalBar 对单遍 roadmapCount 取模折回；
        // 到达总长度（自然结束末帧）时 chartBar=nil，不 clamp 到假位置。
        var chartBar: Int?
        if valid, c.roadmapCount > 0 {
            let totalBars = c.roadmapCount * max(1, c.repeatCount)
            if globalBar >= 0, globalBar < totalBars {
                let physical = globalBar % c.roadmapCount
                if physical >= 0, physical < s.chartMeasureCount {
                    chartBar = physical
                }
            }
        }

        // userStarts=true：偶数轮为用户；false：奇数轮为用户。
        let isUserTurn = ((derivedTurn % 2 == 0) == c.userStarts)

        return ChordTradingFrame(
            isCountIn: false,
            isUserTurn: isUserTurn,
            derivedTurn: derivedTurn,
            turnFraction: min(1, max(0, turnFraction)),
            barFraction: min(1, max(0, barFraction)),
            globalBar: globalBar,
            chartBar: chartBar,
            shapeValid: valid,
            gateReason: gate)
    }
}

enum TradingAvatarResolver {
    /// 仅当名字非空、不是用户猫（LaunchIcon）且资源确实存在时才作为大师头像。
    static func validMaster(_ name: String?,
                            imageExists: (String) -> Bool) -> TradingAvatarKind? {
        guard let trimmed = name?.trimmingCharacters(in: .whitespacesAndNewlines),
              !trimmed.isEmpty,
              trimmed != ChordTradingBarMapper.userCatName,
              imageExists(trimmed) else { return nil }
        return .master(trimmed)
    }

    /// 电脑侧头像裁决：
    /// · Grammar / Passive Grammar：用 grammarFile 反查出的权威头像名；
    /// · Transform / GrammarAndTransform：仅用 transformMusician 且资源存在，不回退残留 grammar；
    /// · Repeat / Modify / Rectify / DL：统一 SF 兜底，不读 grammarFile。
    static func computerKind(engine: TradingAvatarEngine,
                             grammarImage: String?,
                             transformImage: String?,
                             imageExists: (String) -> Bool) -> TradingAvatarKind {
        let fallback = TradingAvatarKind.systemFallback(ChordTradingBarMapper.fallbackSymbol)
        switch engine {
        case .activeGrammar, .passiveGrammar:
            return validMaster(grammarImage, imageExists: imageExists) ?? fallback
        case .activeTransform, .passiveGrammarAndTransform:
            return validMaster(transformImage, imageExists: imageExists) ?? fallback
        case .activeRepeat, .activeRepeatAndRectify, .activeModifyAndRectify, .passiveDL:
            return fallback
        }
    }

    /// 按当前轮角色在“用户猫”和“电脑头像”间选择。
    static func markerKind(isUserTurn: Bool,
                           computer: TradingAvatarKind) -> TradingAvatarKind {
        isUserTurn
            ? .userCat(ChordTradingBarMapper.userCatName)
            : computer
    }
}

// C2C1-PURE-END

/// Pad 注入 chord 页的走带输入（含高频 slot 拉取闭包；含闭包故不合成 Equatable）。
struct ChordTradingPlayhead {
    /// [C2c-3b-S1.1] Coordinator 单调会话 token（每次 start 递增，停止不清零）。
    /// 仅用于滚动策略在“新会话”显式复位；slot=nil/头像临时消失不得触发复位。
    let sessionToken: UInt64
    let config: TradingTransportConfiguration
    let shape: ChordTradingShapeInput
    let isPaused: Bool
    /// 经 TradingSettingsCard.grammarAlgos -> MasterProfileDirectory 反查的头像名（可能为 LaunchIcon）。
    let grammarAvatarName: String?
    /// 原始 transformMusician；View 层按 imageset 是否存在决定是否采用。
    let transformMusician: String?
    /// 高频拉取当前 transport slot；nil=停止/终态。
    let slotProvider: () -> Double?
    /// [C2c-3a] 构造时一次性裁决的电脑头像（避免 60/30fps 闭包内重复 resolver/UIImage 查询）。
    let computerKind: TradingAvatarKind
}

/// cell 小节 frame 上报 Key（仅 Trading 形状门通过时挂载）。
struct ChordMeasureFrameKey: PreferenceKey {
    static var defaultValue: [Int: CGRect] = [:]
    static func reduce(value: inout [Int: CGRect], nextValue: () -> [Int: CGRect]) {
        value.merge(nextValue()) { _, new in new }
    }
}

enum ChordTradingLayout {
    static let spaceName = "chordGridSpace"
    static let markerSize: CGFloat = 30
    static let hudAvatarSize: CGFloat = 28
}

/// 头像渲染（猫/大师位图/SF 兜底），圆形白边。
private struct ChordTradingAvatar: View {
    let kind: TradingAvatarKind
    var size: CGFloat = ChordTradingLayout.markerSize

    var body: some View {
        Group {
            switch kind {
            case .userCat(let name), .master(let name):
                if let img = UIImage(named: name) {
                    Image(uiImage: img)
                        .resizable()
                        .scaledToFill()
                } else {
                    fallbackSymbol("music.note")
                }
            case .systemFallback(let symbol):
                fallbackSymbol(UIImage(systemName: symbol) != nil ? symbol : "music.note")
            }
        }
        .frame(width: size, height: size)
        .clipShape(Circle())
        .overlay(Circle().stroke(Color.white, lineWidth: 2))
        .shadow(color: Color.black.opacity(0.28), radius: 3, x: 0, y: 1)
    }

    private func fallbackSymbol(_ symbol: String) -> some View {
        ZStack {
            Circle().fill(Color.accentColor)
            Image(systemName: symbol)
                .font(.system(size: size * 0.46, weight: .bold))
                .foregroundColor(.white)
        }
    }
}

/// 小节上方沿横向平滑移动的头像走带层（独立叶子 TimelineView）。
private struct ChordTradingMarkerLayer: View {
    let playhead: ChordTradingPlayhead
    let frames: [Int: CGRect]
    let columns: Int
    let measureIDs: [Int]
    let proxy: ScrollViewProxy
    /// [C2c-3b-S1.1] 当前 A/B 变体与锚点（DEBUG 外部选择传入；Release 固定 v0/center）。
    let variant: ChordTradingScrollVariant
    let anchor: ChordTradingScrollAnchor
    /// [C2c-3b-S1.2] grid 列间距与是否把它连续摊入横向映射（DEBUG 开关；Release 固定 false）。
    let columnGap: CGFloat
    let gapFlowEnabled: Bool

    /// 换行意图状态机；只在离散 appear/bar/token 事件上 mutating，不随 60Hz 帧写入。
    @State private var policy = ChordTradingRowScrollPolicy()

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 60.0, paused: false)) { _ in
            // [C2c-3b-S1.3] 同一帧只取一次原始 slot，供定位与拍点诊断共用。
            let rawSlot = playhead.slotProvider()
            // C2c-3b-S1.0：即使目标几何缺失也上报帧，用于量化“bar 翻转→frame 到达”等待；
            // 仅观测，不改变下方头像定位与滚动行为。
            if let tf = ChordTradingBarMapper.frame(
                slot: rawSlot,
                config: playhead.config,
                shape: playhead.shape),
               let bar = tf.chartBar,
               bar < measureIDs.count {
                let rect = frames[measureIDs[bar]]
                let _ = ChordTradingProbe.frame(
                    globalBar: tf.globalBar,
                    chartBar: bar,
                    row: bar / max(1, columns),
                    barFraction: tf.barFraction,
                    isCountIn: tf.isCountIn,
                    hasTargetRect: rect != nil,
                    rawSlot: rawSlot,
                    slotsPerBeat: 120)

                if let rect {
                // [C2c-3b-S1.2] 行内仍按 barFraction 线性；右侧为同列下一小节时，
                // 把 14pt 列间隙摊入本段行程，消除 bar 翻转瞬间的跨隙瞬移；行尾不跨。
                let crossesGap = ChordTradingTrackGeometry.crossesToNextColumn(
                    bar: bar, columns: columns, measureCount: measureIDs.count)
                let centerX = ChordTradingTrackGeometry.markerX(
                    minX: rect.minX,
                    width: rect.width,
                    barFraction: tf.barFraction,
                    columnGap: columnGap,
                    crossesGap: crossesGap,
                    flowGap: gapFlowEnabled)
                let centerY = rect.minY - ChordTradingLayout.markerSize / 2 - 2
                let kind = TradingAvatarResolver.markerKind(
                    isUserTurn: tf.isUserTurn, computer: playhead.computerKind)

                ChordTradingAvatar(kind: kind)
                    .position(x: centerX, y: centerY)
                    .allowsHitTesting(false)
                    .onAppear {
                        // 仅首次/几何到达：策略内部对重复 appear 去重。
                        ChordTradingProbe.triggerSource("appear", bar: bar)
                        perform(
                            policy.avatarAppear(
                                globalBar: tf.globalBar,
                                physicalBar: bar,
                                columns: columns,
                                measureCount: measureIDs.count,
                                roadmapCount: max(1, playhead.config.roadmapCount),
                                variant: variant,
                                anchor: anchor),
                            bar: bar, source: "appear")
                    }
                    .onChange(of: tf.globalBar) { _ in
                        // bar/globalBar 翻转离散事件；行内推进与同 row 折回由策略去重。
                        ChordTradingProbe.triggerSource("barChange", bar: bar)
                        perform(
                            policy.barChanged(
                                globalBar: tf.globalBar,
                                physicalBar: bar,
                                columns: columns,
                                measureCount: measureIDs.count,
                                roadmapCount: max(1, playhead.config.roadmapCount),
                                isCountIn: tf.isCountIn,
                                variant: variant,
                                anchor: anchor),
                            bar: bar, source: "barChange")
                    }
                }
            }
        }
        .onChange(of: playhead.sessionToken) { _ in
            // [C2c-3b-S1.1 外审 P1] 仅新会话 token 显式复位；slot=nil/终态/onDisappear 不复位、不闪回 0。
            policy.reset()
        }
    }

    /// 执行策略决策；去重/越界只记探针，真正提交时按变体建立动画事务。
    private func perform(_ decision: ChordTradingScrollDecision, bar: Int, source: String) {
        let row = ChordTradingRowScrollPolicy.row(forPhysicalBar: bar, columns: columns)
        switch decision {
        case .inactive:
            ChordTradingProbe.scroll(bar: bar, row: row, outcome: "rejected",
                                     source: source, detail: "reason=inactive")
            return
        case .dedupSameRow:
            ChordTradingProbe.scroll(bar: bar, row: row, outcome: "dedup", source: source)
            return
        case .intent(let intent):
            guard intent.targetBar >= 0, intent.targetBar < measureIDs.count else {
                ChordTradingProbe.scroll(bar: bar, row: row, outcome: "rejected",
                                         source: source, detail: "reason=outOfRange")
                return
            }
            let detail = "kind=\(intent.kind.rawValue) variant=\(intent.variant.rawValue) "
                + "anchor=\(intent.anchor.rawValue) dur=\(String(format: "%.2f", intent.duration))"
            ChordTradingProbe.scroll(bar: intent.targetBar, row: intent.row,
                                     outcome: "commit", source: source, detail: detail)

            let targetID = "chord-measure-\(measureIDs[intent.targetBar])"
            let anchorPoint = UnitPoint(x: 0.5, y: intent.anchor.anchorY)
            if intent.disablesAnimation {
                var transaction = Transaction()
                transaction.disablesAnimations = true
                withTransaction(transaction) {
                    proxy.scrollTo(targetID, anchor: anchorPoint)
                }
            } else {
                withAnimation(Self.animation(for: intent.variant)) {
                    proxy.scrollTo(targetID, anchor: anchorPoint)
                }
            }
        }
    }

    private static func animation(for variant: ChordTradingScrollVariant) -> Animation {
        switch variant {
        case .v0EaseInOut032: return .easeInOut(duration: 0.32)
        case .v1EaseOut022:   return .easeOut(duration: 0.22)
        case .v2Linear020:    return .linear(duration: 0.20)
        case .v3None:         return .easeInOut(duration: 0) // 实际走 disablesAnimation 事务
        }
    }
}

/// 底部回合 HUD：Count-in / Your Turn / RealimPro / Paused + 轮内进度。
/// 形状门降级时仍显示（此时无 marker 层）；终态 slot=nil 时自隐藏，避免闪 0。
private struct ChordTradingHUD: View {
    let playhead: ChordTradingPlayhead

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: false)) { _ in
            if playhead.isPaused {
                capsule(label: "Paused", fraction: nil, isUser: true)
            } else if let frame = ChordTradingBarMapper.frame(
                slot: playhead.slotProvider(),
                config: playhead.config,
                shape: playhead.shape) {
                let label: String = frame.isCountIn
                    ? "Count-in"
                    : (frame.isUserTurn ? "Your Turn" : "RealimPro")
                capsule(label: label,
                        fraction: frame.turnFraction,
                        isUser: frame.isUserTurn)
            }
        }
    }

    private func capsule(label: String, fraction: Double?, isUser: Bool) -> some View {
        let kind = TradingAvatarResolver.markerKind(isUserTurn: isUser,
                                                    computer: playhead.computerKind)
        return HStack(spacing: 10) {
            ChordTradingAvatar(kind: kind, size: ChordTradingLayout.hudAvatarSize)
            VStack(alignment: .leading, spacing: 5) {
                Text(label)
                    .font(.system(size: 15, weight: .heavy))
                    .foregroundColor(.white)
                    .lineLimit(1)
                if let fraction {
                    ProgressView(value: fraction)
                        .frame(width: 150)
                        .tint(.white)
                }
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(Capsule().fill(Color.black.opacity(0.72)))
        .overlay(Capsule().stroke(Color.white.opacity(0.14), lineWidth: 1))
        .padding(.bottom, 14)
        .allowsHitTesting(false)
    }
}
