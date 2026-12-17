//
//  TradingRoadmapFingerprint.swift
//  RealimPro
//
//  C2c-2：Trading 实际送入播放器的和弦“发声时间形状”指纹（启动 skeleton 单遍快照）。
//
//  设计约束（外审 v1.1 / 终审 §4）：
//  - 只存过滤后的“小节内 onset slot”，不存和弦名、不依赖 SwiftUI / chord 视图目录；
//    转调只替换和弦名、保留 startSlot，因此指纹不会因移调失效。
//  - 过滤规则（标准空串 / NC）由调用方在构造时注入并立即执行完；本类型不持有闭包，
//    自身 Equatable、可序列化做 DEBUG 诊断。Pad 传 TradingChordSkeleton.isSilence，
//    但本文件不反向依赖 TradingChordSkeleton，便于 /tmp 单文件 harness。
//  - 非标准 NC 拼写（n.c. / N C 等）不在此隐式归一：是否过滤完全取决于注入的 isSilence，
//    与 C2a timeline 的 ChordChartFormatter.isNoChord 宽口径不一致时，由 mapper 判 mismatch
//    保守降级，不在 C2c-2 修改音频/骨架的 NC 语义。
//

import Foundation

struct TradingRoadmapFingerprint: Equatable {

    struct Bar: Equatable {
        /// 该小节的 slot 网格（4/4=480，3/4、6/8=360）。
        var slotsPerBar: Int
        /// 真实发声和弦的【小节内】startSlot，已按注入规则排除空串/NC，并升序排列。
        var onsetSlots: [Int]
    }

    /// 单遍小节指纹（与传给 TradingCoordinator.start 的 roadmap 同一 skeleton 数组）。
    private(set) var bars: [Bar]
    let roadmapCount: Int
    let slotsPerBar: Int

    /// 由 skeleton 标量数组构造。
    ///
    /// - Parameters:
    ///   - measures: 每小节 `(slotsPerBar, chordSlots)`；`chordSlots` 为
    ///     `(chord, startSlot)`，startSlot 为小节内偏移（Pad 主 producer 每小节从 0 累计）。
    ///   - isSilence: 发声过滤谓词；构造完成后不保留该闭包。
    init(measures: [(slotsPerBar: Int, chordSlots: [(chord: String, startSlot: Int)])],
         isSilence: (String) -> Bool) {
        self.roadmapCount = measures.count
        self.slotsPerBar = measures.first?.slotsPerBar ?? 0
        self.bars = measures.map { measure in
            let onsetSlots = measure.chordSlots
                .filter { !isSilence($0.chord) }
                .map(\.startSlot)
                .sorted()
            return Bar(slotsPerBar: measure.slotsPerBar, onsetSlots: onsetSlots)
        }
    }

    /// 测试 / 诊断用：直接提供已过滤的每小节 onset。
    init(bars: [Bar], roadmapCount: Int, slotsPerBar: Int) {
        self.bars = bars
        self.roadmapCount = roadmapCount
        self.slotsPerBar = slotsPerBar
    }
}
