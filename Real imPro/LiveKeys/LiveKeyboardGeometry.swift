import Foundation

/// [C2c-3b-S1.5a] 88 键键盘的固定乐理几何（与视图尺寸无关的部分）。
///
/// 只缓存“音域 / 黑白键序列 / 某音之前的白键累计数”这类不随布局宽度变化的量；
/// 实际键宽、黑键 x、高度等依赖 GeometryReader 尺寸的数值仍由视图按当前尺寸计算，
/// 因此旋转、分屏、窄宽横向滚动时自然失效，不存在全局静态坐标表。
enum LiveKeyboardGeometry {
    static let startMidi = 21   // A0
    static let endMidi = 108    // C8

    /// 触发横向滚动的最小白键宽（与旧 LiveKeyboardView 一致）。
    static let minWhiteWidth: Double = 13

    static func isWhite(_ midi: Int) -> Bool {
        [0, 2, 4, 5, 7, 9, 11].contains(((midi % 12) + 12) % 12)
    }

    static let whiteMidis: [Int] = (startMidi...endMidi).filter { isWhite($0) }
    static let blackMidis: [Int] = (startMidi...endMidi).filter { !isWhite($0) }

    /// 旧 `LiveKeyboardView.numberOfWhiteKeys(from:to:)` 同口径：含两端；lo>hi 为 0。
    static func whiteKeyCount(from lo: Int, to hi: Int) -> Int {
        guard lo <= hi else { return 0 }
        return (lo...hi).reduce(into: 0) { $0 += isWhite($1) ? 1 : 0 }
    }

    /// `midi` 之前（不含自身）的白键累计数。
    /// 对黑键 `m`，等价于旧实现 `whiteKeyCount(from: startMidi, to: m - 1)`，
    /// 但用一次 O(88) 预处理替代每个黑键 body 内的区间遍历。
    static let whitePrefixBefore: [Int: Int] = {
        var prefix: [Int: Int] = [:]
        var count = 0
        for midi in startMidi...endMidi {
            prefix[midi] = count
            if isWhite(midi) { count += 1 }
        }
        return prefix
    }()
}
