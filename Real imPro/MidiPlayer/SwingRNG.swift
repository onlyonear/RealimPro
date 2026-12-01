import Foundation

// MARK: - 可注入随机源（专题35）
// 生产默认走 SystemRNG（封装系统 Double.random/Int.random，听感与历史逐字一致）；
// 对拍 / A-B 耳验时注入 SeededRNG（确定性），固定种子后两次运行逐位一致。
protocol SwingRNG {
    func double(in range: ClosedRange<Double>) -> Double
    func int(in range: ClosedRange<Int>) -> Int
}

// 生产随机源：直接转发系统随机，保证默认行为不变。
final class SystemRNG: SwingRNG {
    func double(in range: ClosedRange<Double>) -> Double { Double.random(in: range) }
    func int(in range: ClosedRange<Int>) -> Int { Int.random(in: range) }
}

// 确定性随机源：xorshift64*，仅用于对拍与耳验，不用于生产听感。
final class SeededRNG: SwingRNG {
    private var state: UInt64

    init(seed: UInt64) {
        // 0 种子也映射到非零内部状态，避免 xorshift 退化为全 0。
        state = seed == 0 ? 0x9E3779B97F4A7C15 : seed
    }

    private func nextRaw() -> UInt64 {
        var x = state
        x ^= x >> 12
        x ^= x << 25
        x ^= x >> 27
        state = x
        return x &* 2685821657736338717
    }

    func double(in range: ClosedRange<Double>) -> Double {
        // 取高 53 位映射到 [0,1)，再线性缩放到目标闭区间。
        let unit = Double(nextRaw() >> 11) / Double(1 << 53)
        return range.lowerBound + (range.upperBound - range.lowerBound) * unit
    }

    func int(in range: ClosedRange<Int>) -> Int {
        let span = range.upperBound - range.lowerBound + 1
        return range.lowerBound + Int(nextRaw() % UInt64(span))
    }
}
