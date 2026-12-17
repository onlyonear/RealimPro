import Foundation

/// [MIDI-VELCOMP] 实时监听力度补偿档位。
///
/// 仅作用于外接键盘/实时回听的**发声末端**（JazzMidiPlayer.monitorNoteOn → monitorSampler）。
/// 不改变 Trading 记谱、评分、MIDI 导出、录音与自动伴奏所使用的原始力度。
///
/// gamma < 1 时抬升弱奏：out = 127 * (in/127)^gamma；端点 1/127 基本保持、输出不超过 127，
/// 相比线性乘法不会把强音顶到削波，代价是适度压缩演奏力度动态（仅监听听感）。
enum MonitorVelocityMode: String, CaseIterable, Identifiable {
    case original
    case light
    case medium
    case strong

    var id: String { rawValue }

    var gamma: Double {
        switch self {
        case .original: return 1.0
        case .light:    return 0.8
        case .medium:   return 0.7
        case .strong:   return 0.55
        }
    }

    var label: String {
        switch self {
        case .original: return "Original (γ1.0)"
        case .light:    return "Light (γ0.8)"
        case .medium:   return "Medium (γ0.7)"
        case .strong:   return "Strong (γ0.55)"
        }
    }

    /// 面板上紧凑显示的短名。
    var shortLabel: String {
        switch self {
        case .original: return "VEL Original"
        case .light:    return "VEL Light"
        case .medium:   return "VEL Medium"
        case .strong:   return "VEL Strong"
        }
    }
}

enum MonitorVelocitySetting {
    /// DEBUG 档位持久化 key（@AppStorage 与后台线程 UserDefaults 读取共用）。
    static let defaultsKey = "midi.monitor.velocityMode"

    /// 当前发声整形 gamma。Release 固定 1.0（原声），DEBUG 才读取用户在键盘面板选择的档位。
    static func currentGamma(defaults: UserDefaults = .standard) -> Double {
        #if DEBUG
        let raw = defaults.string(forKey: defaultsKey) ?? MonitorVelocityMode.original.rawValue
        return (MonitorVelocityMode(rawValue: raw) ?? .original).gamma
        #else
        return 1.0
        #endif
    }

    /// 纯力度曲线：输入/输出均为 MIDI 力度 1...127。gamma≈1 或非法值时原样返回。
    static func shape(_ velocity: UInt8, gamma: Double) -> UInt8 {
        let clamped = Double(max(1, min(127, Int(velocity))))
        let g = (gamma.isFinite && gamma > 0.01) ? gamma : 1.0
        if abs(g - 1.0) < 0.001 {
            return UInt8(clamped)
        }
        let normalized = clamped / 127.0
        let shaped = pow(normalized, g) * 127.0
        return UInt8(max(1, min(127, shaped.rounded())))
    }

    /// 供实时发声出口调用：按当前档位整形。Release 下等价于 clamp 后的原力度。
    static func shapedForMonitor(_ velocity: UInt8) -> UInt8 {
        shape(velocity, gamma: currentGamma())
    }
}
