import Foundation

/// [MIDI-VELCOMP] 真人 MIDI 输入监听力度补偿（定稿固定曲线）。
///
/// 仅作用于**真人 MIDI 输入**的监听发声（外接键盘/Trading 用户轮回听）。
/// 电脑回应回放（TradingPlayback）、自动伴奏、记谱、评分、MIDI 导出与录音均不整形。
///
/// γ0.7：out = 127 * (in/127)^0.7，抬升日常偏轻的爵士乐句（实测均值力度约 54），
/// 端点基本保持、输出不超过 127，避免线性乘法把强音顶到削波；仅影响监听听感。
/// 2026-12-17 真机 A/B 后由用户拍板固定为 Medium，不再提供 App 内档位菜单。
enum MonitorNoteSource {
    /// 真人外接键盘/用户轮实时弹奏。
    case liveInput
    /// 电脑回应/谱面回放等程序化音符（保持原始力度）。
    case playback
}

enum MonitorVelocitySetting {
    /// 定稿补偿强度（<1 抬升弱奏；1.0 = 原声）。换键盘若力度曲线差异大可在此调整。
    static let liveGamma: Double = 0.7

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

    /// 统一路由：仅 `.liveInput` 应用固定补偿；`.playback` 只做合法范围夹取、保持力度。
    static func soundedVelocity(raw velocity: UInt8, source: MonitorNoteSource) -> UInt8 {
        switch source {
        case .liveInput:
            return shape(velocity, gamma: liveGamma)
        case .playback:
            return UInt8(max(1, min(127, Int(velocity))))
        }
    }
}
