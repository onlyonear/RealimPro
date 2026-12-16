import Foundation

/// [M-E1a] 导出专用 Repeat 展开（只读、无播放状态副作用）。
///
/// 与 `PadRootView.makeRepeatPlayback()` 的关键区别：
/// - 不写 `playbackMeasures` / `generatedSoloRepeats` / `measuresPerRepeat`；
/// - 不把 `currentRepeatIndex` 归零；
/// - 不触发任何 UI / 播放状态变化。
///
/// 数据源优先级与播放路径保持一致：
/// 1. Solo 且 worker 多遍缓存有效（每遍可能是不同即兴）→ 导出真实缓存 `playbackMeasures`；
/// 2. Original 多遍，或 Solo 缓存失效 → 确定性复制当前显示谱 `displayedMeasures`。
///
/// 限制（外审 P1-1）：缓存失效时，历史上各遍独立生成的 worker 即兴已无法重建，
/// 此时复制的是“当前显示谱”，导出结果不声称等于刚听到的那 N 遍独奏。
enum RepeatExportExpander {
    struct Expansion {
        let measures: [GeneratedMeasure]
        let passes: Int
        /// true=导出了真实多遍 worker 缓存；false=Original 或缓存失效后的确定性复制。
        let usedWorkerCache: Bool
    }

    static func expand(
        displayed: [GeneratedMeasure],
        passes rawPasses: Int,
        showOriginalMelody: Bool,
        playbackMeasures: [GeneratedMeasure],
        measuresPerRepeat: Int
    ) -> Expansion {
        let passes = max(1, rawPasses)
        let perRepeat = displayed.count

        guard passes > 1, perRepeat > 0 else {
            return Expansion(measures: displayed, passes: 1, usedWorkerCache: false)
        }

        // Solo worker 多遍缓存有效：长度恰为 N 遍且每遍小节数匹配。
        if !showOriginalMelody,
           measuresPerRepeat == perRepeat,
           playbackMeasures.count == passes * perRepeat {
            return Expansion(measures: playbackMeasures, passes: passes, usedWorkerCache: true)
        }

        // Original：同一份原旋律复制 N 遍。
        // Solo 缓存失效：确定性复制当前显示谱（无法恢复历史各遍独立即兴，见文件头限制）。
        let repeated = (0..<passes).flatMap { _ in displayed }
        return Expansion(measures: repeated, passes: passes, usedWorkerCache: false)
    }
}
