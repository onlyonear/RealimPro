import Foundation

#if DEBUG
/// [MIDI-Keys] 实时监听 note-on 力度的时间窗聚合（仅 DEBUG 取证）。
///
/// 目的：定位“外接 MIDI 键盘在钢琴音色下实时弹奏偏小”是输入力度偏低，
/// 还是音色/采样力度层问题。纯值逻辑、不碰音频图与增益，便于离线 harness。
/// 线程安全由 JazzMidiPlayer 的锁保证；本结构自身不加锁。
struct MIDIVelocityWindow {
    /// 力度分桶：<40 / 40–69 / 70–99 / 100–127。
    enum Bucket: Int, CaseIterable {
        case soft = 0, midLow = 1, midHigh = 2, hard = 3
        static func index(for velocity: UInt8) -> Int {
            let v = Int(velocity)
            if v < 40 { return 0 }
            if v < 70 { return 1 }
            if v < 100 { return 2 }
            return 3
        }
    }

    private(set) var count = 0
    private(set) var sum = 0
    private(set) var minVelocity = 127
    private(set) var maxVelocity = 1
    private(set) var buckets = [0, 0, 0, 0]

    mutating func add(_ velocity: UInt8) {
        let v = Int(velocity)
        count += 1
        sum += v
        minVelocity = min(minVelocity, v)
        maxVelocity = max(maxVelocity, v)
        buckets[Bucket.index(for: velocity)] += 1
    }

    var average: Double {
        count > 0 ? Double(sum) / Double(count) : 0
    }

    var summaryLine: String {
        let lo = count > 0 ? minVelocity : 0
        let hi = count > 0 ? maxVelocity : 0
        return String(
            format: "n=%d avg=%.1f min=%d max=%d buckets[<40=%d,40-69=%d,70-99=%d,>=100=%d]",
            count, average, lo, hi,
            buckets[0], buckets[1], buckets[2], buckets[3])
    }

    mutating func reset() {
        self = MIDIVelocityWindow()
    }
}
#endif
