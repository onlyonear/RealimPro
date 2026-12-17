import SwiftUI
import Combine

/// LiveKeys 三轨。channel 映射与 JazzMidiPlayer 实际 MIDI 通道一致。
enum LiveKeyTrack: Int, CaseIterable, Identifiable {
    case solo
    case piano
    case bass

    var id: Int { rawValue }

    init?(channel: UInt8) {
        switch channel {
        case 0: self = .solo
        case 1: self = .piano
        case 2: self = .bass
        default: return nil   // 鼓 9 / monitor / 其它通道不进键盘
        }
    }

    var title: String {
        switch self {
        case .solo:  return "SOLO"
        case .piano: return "PIANO"
        case .bass:  return "BASS"
        }
    }

    /// 与 PianoRoll 三轨配色保持一致。
    var color: Color {
        switch self {
        case .solo:  return Color.orange
        case .piano: return Color(red: 0.30, green: 0.55, blue: 0.95)
        case .bass:  return Color(red: 0.20, green: 0.70, blue: 0.45)
        }
    }

    /// 同键多轨时键体主色优先级：SOLO > PIANO > BASS。
    static let priority: [LiveKeyTrack] = [.solo, .piano, .bass]
}

/// 实时键盘活动态（主线程）。由 PadRootView 持有，Jazz 回调经 Task hop 到 MainActor。
/// 同轨同音用引用计数，兼容 tie/重叠同音；reset 幂等。
@MainActor
final class LiveKeyStore: ObservableObject {

    @Published private(set) var counts: [LiveKeyTrack: [UInt8: Int]] = [
        .solo: [:], .piano: [:], .bass: [:]
    ]

    /// [C2c-3b-S1.4] KEYS 可视化面板是否挂载可见。
    /// 普通存储而非 @Published：可见性翻转本身不需要驱动键体重绘；
    /// 仅由 LiveKeysPanel 的 onAppear/onDisappear 在主线程维护，供写入入口门控读取。
    private(set) var visualActive: Bool = false

    /// 由键盘叶子视图生命周期调用。仅在 DEBUG 降载启用、且“不可见→可见”时清一次，
    /// 因为不可见期间的 on/off 已被丢弃，旧计数可能停在残留状态；清空后由后续音符重建。
    /// DEBUG 开关关闭（A/B 旧行为）或 Release 下不额外 reset，保持历史行为。
    func setVisualActive(_ active: Bool) {
        guard active != visualActive else { return }
        visualActive = active
        #if DEBUG
        if active, LiveKeyApplyPolicy.debugGateEnabled {
            reset()
        }
        #endif
    }

    func apply(pitch: UInt8, channel: UInt8, isNoteOn: Bool) {
        guard let track = LiveKeyTrack(channel: channel) else { return }
        var perKey = counts[track] ?? [:]
        if isNoteOn {
            perKey[pitch, default: 0] += 1
        } else {
            let next = (perKey[pitch] ?? 0) - 1
            if next <= 0 { perKey[pitch] = nil } else { perKey[pitch] = next }
        }
        counts[track] = perKey
    }

    /// channel=nil 全清；否则只清对应轨（切换 solo 音色）。
    func reset(channel: UInt8? = nil) {
        if let channel, let track = LiveKeyTrack(channel: channel) {
            counts[track] = [:]
        } else {
            counts = [.solo: [:], .piano: [:], .bass: [:]]
        }
    }

    func isDown(_ midi: Int, track: LiveKeyTrack) -> Bool {
        (counts[track]?[UInt8(midi)] ?? 0) > 0
    }

    /// 当前按下该键的全部轨，按主色优先级排序；首项为键体主色，其余作画点。
    func tracksDown(_ midi: Int) -> [LiveKeyTrack] {
        let key = UInt8(midi)
        return LiveKeyTrack.priority.filter { (counts[$0]?[key] ?? 0) > 0 }
    }
}
