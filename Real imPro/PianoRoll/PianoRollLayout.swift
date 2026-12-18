import CoreGraphics

/// 卷帘坐标换算。slot 域：1 拍 = 120 slots；x 随拍宽缩放，y 按可见音域自适应。
/// [M3-b1b] 存储字段全为 CGFloat/Int，合成 Equatable 供静态层 `.equatable()` 跳过重复绘制。
struct PianoRollLayout: Equatable {
    let plotWidth: CGFloat
    let plotHeight: CGFloat
    let chordHeight: CGFloat = 18
    let keyWidth: CGFloat = 46
    let beatWidth: CGFloat          // 水平缩放
    let minMidi: Int
    let maxMidi: Int

    var keyHeight: CGFloat { plotHeight }
    var contentWidth: CGFloat {
        // totalSlots/120 = 总拍数
        CGFloat(totalSlots) / 120.0 * beatWidth
    }
    let totalSlots: Int

    private var span: Int { max(12, maxMidi - minMidi + 1) }
    private var rowHeight: CGFloat {
        max(2.5, plotHeight / CGFloat(span))
    }

    func x(slot: Double) -> CGFloat {
        CGFloat(slot / 120.0) * beatWidth
    }

    /// 主绘区顶部已留给和弦条；midi 越大 y 越小。
    func y(midi: Int) -> CGFloat {
        let clamped = max(minMidi, min(maxMidi, midi))
        let top = chordHeight
        return top + CGFloat(maxMidi - clamped) * rowHeight
    }

    func blockHeight() -> CGFloat { max(2.0, rowHeight * 0.82) }

    static func make(
        totalSlots: Int,
        notes: [PianoRollNote],
        plotWidth: CGFloat,
        plotHeight: CGFloat,
        beatWidth: CGFloat
    ) -> PianoRollLayout {
        let midis = notes.map(\.midi)
        var lo = midis.min() ?? 48
        var hi = midis.max() ?? 79
        // 至少 1.5 个八度，并留少量边距，避免块贴边。
        if hi - lo < 18 {
            let center = (hi + lo) / 2
            lo = center - 9
            hi = center + 9
        }
        lo = max(0, lo - 1)
        hi = min(127, hi + 1)
        return PianoRollLayout(
            plotWidth: plotWidth,
            plotHeight: plotHeight,
            beatWidth: beatWidth,
            minMidi: lo,
            maxMidi: hi,
            totalSlots: totalSlots
        )
    }
}
