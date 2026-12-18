//
//  ChordChartTextFit.swift
//  RealimPro
//
//  C4a 和弦谱密集排版纯计算层：
//  - 按和弦数收紧水平间距；
//  - 严格按拍值权重切分槽宽（Σ 槽宽 + 间距 = 容器宽，不设会撑爆容器的固定下限）；
//  - 同一小节按“最挤和弦”计算统一缩放系数（只缩不放，clamp 到下限）。
//
//  仅依赖 CoreGraphics，不依赖 UIKit/SwiftUI；和弦自然文本宽度由视图侧用
//  与渲染一致的字体/分段度量后，以参数注入，便于 /tmp 离线 harness 断言。
//

import CoreGraphics

enum ChordChartTextFit {

    /// 水平和弦间距：稀疏保持 C1 验收的 10pt，3 个收到 8pt，4 个及以上收到 6pt。
    static func gap(forChordCount k: Int) -> CGFloat {
        if k >= 4 { return 6 }
        if k == 3 { return 8 }
        return 10
    }

    /// 严格按权重切分可用宽度。
    ///
    /// - 总间距 = `gap * (k-1)`，剩余 `usable` 全部分给槽位；
    /// - 权重总和非法（0/含非有限值/负值）时按数量均分；
    /// - 不再使用 `max(固定最小宽, 权重宽)`：那会在 k 较大时让总宽超出容器。
    static func slotWidths(weights: [Double],
                           containerWidth: CGFloat,
                           gap: CGFloat) -> [CGFloat] {
        let k = weights.count
        guard k > 0 else { return [] }

        let totalGaps = gap * CGFloat(max(0, k - 1))
        let usable = max(0, containerWidth - totalGaps)

        let totalWeight = weights.reduce(0.0, +)
        let weightsValid = totalWeight > 0
            && weights.allSatisfy { $0.isFinite && $0 >= 0 }

        if weightsValid {
            return weights.map { usable * CGFloat($0 / totalWeight) }
        }
        return Array(repeating: usable / CGFloat(k), count: k)
    }

    /// 同一小节统一文本缩放系数。
    ///
    /// 对每个“可用宽 / 自然宽”取最小值；自然宽 <= 0（空显示串，如纯 `/` 占位）
    /// 的槽不参与约束。结果只缩不放，并 clamp 到 `[minScale, 1]`。
    /// 缩放为线性：基准字号量得的自然宽 × scale 即缩放后宽度。
    static func uniformScale(availableWidths: [CGFloat],
                             naturalWidths: [CGFloat],
                             minScale: CGFloat = 0.5) -> CGFloat {
        let lower = min(max(minScale, 0), 1)
        let count = min(availableWidths.count, naturalWidths.count)

        var scale: CGFloat = 1
        for i in 0..<count {
            let natural = naturalWidths[i]
            guard natural > 0 else { continue }
            let available = max(0, availableWidths[i])
            let candidate = available / natural
            if candidate < scale { scale = candidate }
        }

        if !scale.isFinite { return 1 }
        return min(1, max(lower, scale))
    }
}
