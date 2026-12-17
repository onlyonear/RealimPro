import Foundation

/// [MIDI-VELCOMP] 实时监听力度补偿档位。
///
/// 仅作用于**真人 MIDI 输入**的监听发声（外接键盘/Trading 用户轮回听）。
/// 电脑回应回放（TradingPlayback）、自动伴奏、记谱、评分、MIDI 导出与录音均不经过该整形。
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
        case .original: return "Natural (γ1.0)"
        case .light:    return "Soft · Light (γ0.8)"
        case .medium:   return "Soft · Medium (γ0.7)"
        case .strong:   return "Soft · Strong (γ0.55)"
        }
    }

    /// 面板上紧凑显示的短名。
    var shortLabel: String {
        switch self {
        case .original: return "Natural"
        case .light:    return "Light"
        case .medium:   return "Medium"
        case .strong:   return "Strong"
        }
    }
}

/// 监听音符来源：决定是否对力度做真人输入补偿。
enum MonitorNoteSource {
    /// 真人外接键盘/用户轮实时弹奏。
    case liveInput
    /// 电脑回应/谱面回放等程序化音符（保持原始力度）。
    case playback
}

enum MonitorVelocitySetting {
    /// 档位持久化 key（@AppStorage 与 CoreMIDI 线程 UserDefaults 读取共用）。
    static let defaultsKey = "midi.monitor.velocityMode"

    /// 转正后的出厂默认：Medium γ0.7。用户可在键盘面板切回 Natural 关闭补偿。
    static let defaultMode: MonitorVelocityMode = .medium

    /// 当前 gamma（Debug/Release 一致）。未设置或值非法时回退默认 Medium。
    static func currentGamma(defaults: UserDefaults = .standard) -> Double {
        let raw = defaults.string(forKey: defaultsKey) ?? defaultMode.rawValue
        return (MonitorVelocityMode(rawValue: raw) ?? defaultMode).gamma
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

    /// 真人输入专用：按当前档位整形（Natural 档等价于 clamp 后原力度）。
    static func shapedForLiveInput(_ velocity: UInt8,
                                   defaults: UserDefaults = .standard) -> UInt8 {
        shape(velocity, gamma: currentGamma(defaults: defaults))
    }

    /// 统一路由：仅 `.liveInput` 应用补偿；`.playback` 只做合法范围夹取、保持力度。
    /// 供发声出口/离线 harness 明确区分来源，避免误改电脑回应。
    static func soundedVelocity(raw velocity: UInt8,
                                source: MonitorNoteSource,
                                defaults: UserDefaults = .standard) -> UInt8 {
        switch source {
        case .liveInput:
            return shapedForLiveInput(velocity, defaults: defaults)
        case .playback:
            return UInt8(max(1, min(127, Int(velocity))))
        }
    }
}
