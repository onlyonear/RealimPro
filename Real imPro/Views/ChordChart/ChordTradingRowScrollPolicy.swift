//
//  ChordTradingRowScrollPolicy.swift
//  RealimPro
//
//  C2c-3b-S1.1 换行滚动意图纯策略（Foundation，可 /tmp 离线 harness）。
//
//  职责：把“bar/row 翻转 → 是否需要纵向居中滚动、滚到哪一行、属于首次/进给/折回”
//  从 SwiftUI 视图中抽离。不持有 ScrollViewProxy、不启动动画、不 import SwiftUI。
//
//  关键口径（见 C2c-3b-S1.1 外审 §3）：
//  - reset 只由显式会话生命周期（新 session token / 切歌）触发；slot=nil 或头像
//    叶子临时消失（onDisappear）不得 reset，避免停止态与重建态混淆、停止后闪回第 0。
//  - 多遍折回的 pass 统一由单调 globalBar / roadmapCount 计算，不额外维护
//    lastPhysicalBar；row 回 0 且 pass 增大标记 wrapRepeat。
//  - 动画变体/锚点是“每次事件的外部参数”，不写进位置状态；DEBUG 切换只改外部选择，
//    不重新构造 policy，因此不会清空 didInitial/lastRow/lastPass。
//

import Foundation
import CoreGraphics

/// 边界触发的居中动画变体（S1.1 真机 A/B；均为固定感知时长，不绑定整行音乐秒数）。
enum ChordTradingScrollVariant: String, Equatable, CaseIterable {
    /// C2c-1/C2c-2 现状基线。
    case v0EaseInOut032
    /// 边界处更快起步，弱化“滚动慢半拍再追”。
    case v1EaseOut022
    /// 匀速短动画，对照时间曲线不同源假设。
    case v2Linear020
    /// 关闭动画事务，诊断“动画本身是否为顿挫源”。
    case v3None

    var debugLabel: String {
        switch self {
        case .v0EaseInOut032: return "v0 easeInOut 0.32"
        case .v1EaseOut022:   return "v1 easeOut 0.22"
        case .v2Linear020:    return "v2 linear 0.20"
        case .v3None:         return "v3 no animation"
        }
    }

    /// v3 为 0（配合 disablesAnimation 事务）；其余为首版经验常量，落在外审建议区间。
    var duration: Double {
        switch self {
        case .v0EaseInOut032: return 0.32
        case .v1EaseOut022:   return 0.22
        case .v2Linear020:    return 0.20
        case .v3None:         return 0
        }
    }

    var disablesAnimation: Bool { self == .v3None }
}

/// 纵向锚点 A/B。y=0.5 为现状居中；0.38 为偏上，给头像与下一行预留视觉位。
enum ChordTradingScrollAnchor: String, Equatable, CaseIterable {
    case center
    case upperMid

    var debugLabel: String {
        switch self {
        case .center:   return "center 0.50"
        case .upperMid: return "upper 0.38"
        }
    }

    /// SwiftUI UnitPoint 的 y 分量（x 固定 0.5）；保持纯类型不依赖 SwiftUI。
    var anchorY: Double {
        switch self {
        case .center:   return 0.5
        case .upperMid: return 0.38
        }
    }
}

enum ChordTradingScrollKind: String, Equatable {
    /// 会话/头像生命周期首次定位（count-in 允许落在第 0 小节）。
    case initial
    /// 视觉行进给（含末行不足 columns）。
    case advanceRow
    /// 多遍 repeat 末行折回第 0 行。
    case wrapRepeat
}

struct ChordTradingScrollIntent: Equatable {
    var targetBar: Int
    var row: Int
    var kind: ChordTradingScrollKind
    var variant: ChordTradingScrollVariant
    var anchor: ChordTradingScrollAnchor
    var duration: Double
    var disablesAnimation: Bool
}

/// 离散事件判定结果。View 据此执行滚动或记录去重/忽略探针。
enum ChordTradingScrollDecision: Equatable {
    /// 不滚动（停止/终态/越界/形状降级），且不改变“是否首次/上次行”等定位记忆。
    case inactive
    /// 同视觉行内推进、单视觉行 repeat 折回或重复 appear：去重，不启动动画。
    case dedupSameRow
    /// 需要真正提交一次 scrollTo。
    case intent(ChordTradingScrollIntent)
}

/// 换行滚动意图状态机（值类型；仅在 bar/appear/token 等离散事件上 mutating）。
struct ChordTradingRowScrollPolicy: Equatable {
    private(set) var didInitialPosition = false
    private(set) var lastGlobalBar: Int?
    private(set) var lastRow: Int?
    private(set) var lastPass: Int?

    init() {}

    static func row(forPhysicalBar bar: Int, columns: Int) -> Int {
        bar / max(1, columns)
    }

    /// 多遍 repeat 的遍数；count-in 负 slot 在 mapper 已钳为 globalBar=0，因此 pass=0，不推进。
    static func pass(forGlobalBar globalBar: Int, roadmapCount: Int) -> Int {
        guard roadmapCount > 0 else { return 0 }
        return max(0, globalBar) / roadmapCount
    }

    /// 显式会话生命周期复位（新 session token / 切歌 / 新会话）。
    /// 不得在 slot=nil 或头像 onDisappear 时调用。
    mutating func reset() {
        self = ChordTradingRowScrollPolicy()
    }

    /// 头像首次渲染 / 目标几何到达（avatar onAppear）。
    /// 同一叶子的重复 appear 由 didInitialPosition 去重；换行不依赖此回调（见 barChanged）。
    mutating func avatarAppear(globalBar: Int?,
                               physicalBar: Int?,
                               columns: Int,
                               measureCount: Int,
                               roadmapCount: Int,
                               variant: ChordTradingScrollVariant,
                               anchor: ChordTradingScrollAnchor) -> ChordTradingScrollDecision {
        guard let bar = physicalBar, (0..<measureCount).contains(bar) else {
            return .inactive
        }
        if didInitialPosition {
            return .dedupSameRow
        }
        didInitialPosition = true
        let g = globalBar ?? bar
        let row = Self.row(forPhysicalBar: bar, columns: columns)
        let pass = Self.pass(forGlobalBar: g, roadmapCount: roadmapCount)
        remember(globalBar: g, row: row, pass: pass)
        return .intent(makeIntent(bar: bar, row: row, kind: .initial,
                                  variant: variant, anchor: anchor))
    }

    /// bar/globalBar 翻转事件（SwiftUI onChange，非每帧调用）。
    ///
    /// - Parameters:
    ///   - isCountIn: count-in 阶段标记；当前行判定已保证 bar 恒 0 时不产生进给，
    ///     保留参数用于调用侧语义对齐与未来收紧，不据此重置定位记忆。
    mutating func barChanged(globalBar: Int?,
                             physicalBar: Int?,
                             columns: Int,
                             measureCount: Int,
                             roadmapCount: Int,
                             isCountIn: Bool,
                             variant: ChordTradingScrollVariant,
                             anchor: ChordTradingScrollAnchor) -> ChordTradingScrollDecision {
        _ = isCountIn
        guard let bar = physicalBar, (0..<measureCount).contains(bar) else {
            // nil/越界/终态：保留 lastRow/didInitial，不产生 target 0。
            return .inactive
        }

        let g = globalBar ?? bar
        let row = Self.row(forPhysicalBar: bar, columns: columns)
        let pass = Self.pass(forGlobalBar: g, roadmapCount: roadmapCount)

        // onChange 早于首次 appear 的理论兜底：按首次定位处理，不冒进为换行。
        if !didInitialPosition {
            didInitialPosition = true
            remember(globalBar: g, row: row, pass: pass)
            return .intent(makeIntent(bar: bar, row: row, kind: .initial,
                                      variant: variant, anchor: anchor))
        }

        guard let previousRow = lastRow else {
            remember(globalBar: g, row: row, pass: pass)
            return .dedupSameRow
        }

        if row != previousRow {
            let previousPass = lastPass ?? 0
            // 正常换行 pass 不变 -> advanceRow；末行折回第 0 行且 pass 增大 -> wrapRepeat。
            // 单视觉行（measureCount <= columns）时 row 恒等，不会进入此分支，故不纵向滚动。
            let kind: ChordTradingScrollKind = pass > previousPass ? .wrapRepeat : .advanceRow
            remember(globalBar: g, row: row, pass: pass)
            return .intent(makeIntent(bar: bar, row: row, kind: kind,
                                      variant: variant, anchor: anchor))
        }

        // 行内小节推进，或只有一行时的 repeat 折回：只更新单调状态，不滚动。
        lastGlobalBar = g
        lastPass = pass
        return .dedupSameRow
    }

    private mutating func remember(globalBar: Int, row: Int, pass: Int) {
        lastGlobalBar = globalBar
        lastRow = row
        lastPass = pass
    }

    private func makeIntent(bar: Int,
                            row: Int,
                            kind: ChordTradingScrollKind,
                            variant: ChordTradingScrollVariant,
                            anchor: ChordTradingScrollAnchor) -> ChordTradingScrollIntent {
        ChordTradingScrollIntent(
            targetBar: bar,
            row: row,
            kind: kind,
            variant: variant,
            anchor: anchor,
            duration: variant.duration,
            disablesAnimation: variant.disablesAnimation)
    }
}

/// [C2c-3b-S1.2] 头像横向走带的“连续轨道”映射（纯函数，可离线 harness）。
///
/// 背景：grid 列间存在固定 columnGap，且该间隙不占音乐时间。旧映射
/// `minX + barFraction * width` 在小节末帧停在本列右缘、下一小节首帧跳到
/// 下列左缘，bar 翻转同一帧瞬时跨过整个列间隙（等宽列时为 14pt），听感上是
/// 小节线处“小跳”，且与换行滚动曲线（S1.1 v0–v3）无关。
///
/// flowGap=true 时，把右侧同列间隙摊入本小节的行程宽度，使 fraction=1 的位置
/// 恰好等于下一列 minX，跨小节位置连续；间隙时间被均匀摊到整小节（仅视觉速度
/// 轻微变化）。行尾/全曲最后一小节右侧是换行或无内容，不得跨列间隙。
enum ChordTradingTrackGeometry {
    /// 当前物理小节右侧是否为同一视觉行的下一列。
    /// 与 ChordChartView LazyVGrid 的 isRowEnd 判定保持同一口径。
    static func crossesToNextColumn(bar: Int, columns: Int, measureCount: Int) -> Bool {
        guard columns > 0, bar >= 0, bar < measureCount else { return false }
        let isRowEnd = (bar + 1) % columns == 0 || bar == measureCount - 1
        return !isRowEnd
    }

    /// 头像在 grid 命名坐标空间内的 x（头像中心）。
    ///
    /// - Parameters:
    ///   - minX: 当前小节 cell 左缘（GeometryReader 全局 frame.minX）。
    ///   - width: 当前小节 cell 列宽（LazyVGrid 等宽列）。
    ///   - barFraction: 小节内时间进度，调用方保证约在 0...1。
    ///   - columnGap: LazyVGrid 列间距。
    ///   - crossesGap: 右侧是否为同一下一列（见上）。
    ///   - flowGap: 是否摊入列间隙（true=S1.2 连续轨道；false=S1.1 及以前旧行为）。
    static func markerX(minX: CGFloat,
                       width: CGFloat,
                       barFraction: Double,
                       columnGap: CGFloat,
                       crossesGap: Bool,
                       flowGap: Bool) -> CGFloat {
        let extraGap = (flowGap && crossesGap) ? columnGap : 0
        return minX + CGFloat(barFraction) * (width + extraGap)
    }
}
