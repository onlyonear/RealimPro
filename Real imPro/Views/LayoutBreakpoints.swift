//
//  LayoutBreakpoints.swift
//  Real imPro
//
//  全局布局断点（单一事实源）：两维度解耦，全部基于容器实际宽度，不做设备型号/方向特判。
//  视图层一律引用本文件，禁止再写裸宽度魔法数。
//

import CoreGraphics

/// 全局布局断点常量：一处定义、多处引用。
enum LayoutBreakpoints {

    // MARK: 维度一 · 侧栏形态（内联分栏 vs 抽屉覆盖）
    /// 容器宽度 ≥ 该值才内联分栏；小于则侧栏以 overlay 抽屉呈现、主内容占满。
    /// 取 960 是为覆盖最大 iPhone 横屏（17 Pro Max = 956），确保 926 / 932 / 956 三档均不进内联三栏。
    /// 注意：960 − 956 = 4pt 紧边界，调整前必须回算横屏三档（G1 硬闸门）。
    static let sidebarInlineMinWidth: CGFloat = 960

    // MARK: 维度二 · 内容紧凑度（与侧栏形态独立，互不引用开关）
    /// < 480：最紧凑（iPhone 竖屏）
    static let densityCompactMaxWidth: CGFloat = 480
    /// 480..<768：中等（iPhone SE 横屏 667、iPad mini 竖屏 744）
    static let densityMediumMaxWidth: CGFloat = 768
    /// 768..<1024：大（iPhone 各档横屏 812–956、iPad 竖屏 810–834）
    static let densityLargeMaxWidth: CGFloat = 1024
    /// ≥ 1024：超大（iPad 大屏横屏），保持现有布局
}

/// 内容紧凑度档位（维度二）。仅描述内容排布密度，与侧栏内联/抽屉形态无关。
enum ContentDensity {
    case compact    // <480
    case medium     // 480..<768
    case large      // 768..<1024
    case extraLarge // ≥1024

    init(containerWidth width: CGFloat) {
        switch width {
        case ..<LayoutBreakpoints.densityCompactMaxWidth:
            self = .compact
        case LayoutBreakpoints.densityCompactMaxWidth..<LayoutBreakpoints.densityMediumMaxWidth:
            self = .medium
        case LayoutBreakpoints.densityMediumMaxWidth..<LayoutBreakpoints.densityLargeMaxWidth:
            self = .large
        default:
            self = .extraLarge
        }
    }
}
