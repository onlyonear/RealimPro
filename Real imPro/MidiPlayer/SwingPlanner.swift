import Foundation

// MARK: - 整拍精确网格规划器（专题35，对齐 Java Part.makeSwing）
// 播放前对每个小节先整拍规划，再逐音播放。纯函数、不依赖播放器、不输出力度。
// 时间口径与 Java 完全一致：拍内 0.25 无音、0.5 有音且时值≥0.5 才 swing；
// 0.5 起的附点/长切分同样在时间上推后（Java 不看附点标记），力度是否加重由播放侧另行判断。
struct SwingNotePlan {
    let startOffset: Double     // 相对数学起点的推后量（拍），反拍=swing−0.5，其余 0
    let playDuration: Double    // swing 后的发声窗口（拍，倚音扣减前）
    let isPushed: Bool          // 时间上是否被推后（反拍）；力度 82 还需播放侧确认是纯八分
}

struct SwingPlannerInput {
    let mathDuration: Double
    let tuplet: Int             // 0=非连音，3=三连音，5=五连音
    let isTriplet: Bool
}

enum SwingPlanner {
    private static let tol = 1e-6

    static func plan(_ inputs: [SwingPlannerInput], swing: Double) -> [SwingNotePlan] {
        let count = inputs.count
        // 1. 数学起点：由 mathDuration 累积，与播放 currentBeatPosition 同源。
        var start = [Double](repeating: 0.0, count: count)
        for i in 1..<count {
            start[i] = start[i - 1] + inputs[i - 1].mathDuration
        }

        // 2. 默认不 swing：零偏移、满 mathDuration、未推后。
        var offset = [Double](repeating: 0.0, count: count)
        var playDur = inputs.map { $0.mathDuration }
        var pushed = [Bool](repeating: false, count: count)

        // 3. 收集本小节涉及的拍（beat），逐拍独立决策，不假设小节必为 4 拍。
        var beats = Set<Int>()
        for s in start { beats.insert(Int((s + tol).rounded(.down))) }

        for b in beats.sorted() {
            let beat = Double(b)
            let qPos = beat + 0.25
            let hPos = beat + 0.5

            // 0.25 位置是否有任意音符起点（对应 Java unit1 非空）。
            let hasQ = start.contains { abs($0 - qPos) < tol }

            // 0.5 位置的音符（对应 Java unit2），且时值≥0.5、非连音。
            var hIdx: Int? = nil
            for i in 0..<count {
                guard abs(start[i] - hPos) < tol else { continue }
                let inp = inputs[i]
                if inp.mathDuration >= 0.5 - tol, inp.tuplet == 0, !inp.isTriplet {
                    hIdx = i
                }
            }

            // 三前提：0.25 空、0.5 有合格音，才 swing（Part.java:1386/1399）。
            guard !hasQ, let hi = hIdx else { continue }

            let push = swing - 0.5
            // 反拍音推后，结束点守恒：发声窗口等额缩短。
            offset[hi] = push
            playDur[hi] = inputs[hi].mathDuration - push
            pushed[hi] = true

            // 正拍音（拍起点、恰好 0.5 时值）被动延长到 swing（Java 1411-1419 重算时值）。
            for i in 0..<count {
                if abs(start[i] - beat) < tol, abs(inputs[i].mathDuration - 0.5) < tol {
                    playDur[i] = swing
                }
            }
        }

        return (0..<count).map {
            SwingNotePlan(startOffset: offset[$0], playDuration: playDur[$0], isPushed: pushed[$0])
        }
    }
}
