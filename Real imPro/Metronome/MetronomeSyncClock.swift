import Foundation

// MARK: - MET-1b-b1 节拍同步纯逻辑核心
//
// 不依赖 UIKit/SwiftUI/音频引擎/Jazz 单例，可直接用 swiftc 编译并在 /tmp 跑断言。
// 相位源是 JazzMidiPlayer.currentPlaybackSlot() 的 slot 域（1 拍 = 120 slots），
// 而不是 BPM 墙钟：setTempo 的变速结算与 pause/resume 冻结都已体现在 slot 上。
//
// 关键口径（b1 外审）：
// - 传输相位 paused 优先，与 PianoRollStore.resolveTransport 一致；异常 (true,true) 也 freeze。
// - 一次采样最多发声一声；轻微晚到（lateGraceSlots 内）补当前拍，跨多拍卡顿不补一串，
//   直接重对齐到当前可容忍/未来边界，强拍由边界拍序号对 beatsPerBar 取模得到。
// - sessionID 仅在成功建立播放会话后变化；暂停恢复期间不变，故 targetSlot/拍序号保留。

/// 节拍器观察到的传输相位。
enum MetronomeTransportPhase: Equatable {
    case playing
    case paused
    case stopped
}

/// pump 队列内持有的相位状态。所有字段只允许在同步 pump 的串行队列读写。
struct MetronomeBeatState: Equatable {
    var sessionID: UInt64
    var step: Double
    var beatsPerBar: Int
    /// 下一个待判定的拍边界（相对会话 slot=0）。nil 表示尚未对齐；freeze 时保留非 nil 值。
    var targetSlot: Double?
    /// 最近一次发声的拍序号（相对会话起点 0），用于小节强拍取模与诊断。
    var lastEmittedIndex: Int?

    init(sessionID: UInt64 = 0,
         step: Double,
         beatsPerBar: Int,
         targetSlot: Double? = nil,
         lastEmittedIndex: Int? = nil) {
        self.sessionID = sessionID
        self.step = step
        self.beatsPerBar = beatsPerBar
        self.targetSlot = targetSlot
        self.lastEmittedIndex = lastEmittedIndex
    }
}

/// 单次 slot 采样的推进结果。`accent == nil` 表示本采样不发声；true/false 为强/弱拍。
struct MetronomeTickResult: Equatable {
    var accent: Bool?
    var state: MetronomeBeatState
    var didRealign: Bool
}

enum MetronomeSyncClock {
    /// 轻微晚到容差（slot）。约 120bpm 下 25ms、200bpm 下 15ms 量级；与 BPM 无关的固定 slot 窗。
    static let lateGraceSlots: Double = 6.0
    /// 浮点到达判定小量（slot），避免正点因舍入被推迟一个轮询周期。
    static let epsSlots: Double = 1e-4

    /// paused 优先的传输裁决（b1 外审 P1-2）。
    static func phase(isPlaying: Bool, isPaused: Bool) -> MetronomeTransportPhase {
        if isPaused { return .paused }
        if isPlaying { return .playing }
        return .stopped
    }

    /// 把当前 slot 对齐到“容差内的当前边界”或“严格未来边界”。
    ///
    /// - 若 s 落在某拍边界之后且未超过 ``lateGraceSlots``，返回该当前边界（含精确正点）；
    ///   否则返回下一个未来边界。不使用会跳过正点强拍的纯 ceil 语义。
    static func alignTarget(slot s: Double, step: Double) -> Double {
        let k = floor(s / step)
        let currentBoundary = k * step
        if s - currentBoundary <= lateGraceSlots {
            return currentBoundary
        }
        return (k + 1.0) * step
    }

    /// 推进一次采样。纯函数：不发声、不读播放器、不碰线程；调用方按返回的 accent 触发采样器。
    ///
    /// - Parameters:
    ///   - state: 上一次状态（含 step/beatsPerBar/sessionID/target）。
    ///   - rawSlot: `currentPlaybackSlot()` 或锁内快照 slot。
    ///   - sessionID: 锁内快照的会话 ID。
    ///   - paused: 锁内快照的暂停位（或合并后的传输相位）。
    static func advance(state input: MetronomeBeatState,
                       slot rawSlot: Double,
                       sessionID: UInt64,
                       paused: Bool) -> MetronomeTickResult {
        var st = input
        var realigned = false

        // 新会话（快速 stop/start、free→synced 重建）：旧相位作废，不补旧会话拍点。
        if st.sessionID != sessionID {
            st = MetronomeBeatState(sessionID: sessionID,
                                    step: st.step,
                                    beatsPerBar: st.beatsPerBar)
            realigned = true
        }

        // 暂停：slot 冻结；保留 targetSlot/拍序号，不推进、不发声。
        if paused {
            return MetronomeTickResult(accent: nil, state: st, didRealign: realigned)
        }

        let s = max(0.0, rawSlot)

        /// 在指定拍边界发声：拍序号由边界计算（不信任可能落后的局部自增计数），
        /// 推进 target 一个 step，返回是否强拍。
        @discardableResult
        func emit(_ boundary: Double) -> Bool {
            let index = Int((boundary / st.step).rounded())
            st.lastEmittedIndex = index
            st.targetSlot = boundary + st.step
            return index % st.beatsPerBar == 0
        }

        // 首次/换会话后对齐：不回溯补历史，仅容忍距当前边界极小晚到的一声。
        guard let target = st.targetSlot else {
            let boundary = alignTarget(slot: s, step: st.step)
            st.targetSlot = boundary
            if s + epsSlots >= boundary && s - boundary <= lateGraceSlots {
                let accent = emit(boundary)
                return MetronomeTickResult(accent: accent, state: st, didRealign: true)
            }
            return MetronomeTickResult(accent: nil, state: st, didRealign: true)
        }

        // 尚未到点。
        if s + epsSlots < target {
            return MetronomeTickResult(accent: nil, state: st, didRealign: false)
        }

        // 正常轻微晚到：补当前这一声（仅一声）。
        if s - target <= lateGraceSlots {
            let accent = emit(target)
            return MetronomeTickResult(accent: accent, state: st, didRealign: false)
        }

        // 一次轮询已跨过较大间隔/多个拍（主线程卡顿、timer 延迟、变速结算跳变）：
        // 不 while 补敲遗漏拍（避免机关枪），重对齐到当前/未来边界；本采样最多评估新边界一声。
        realigned = true
        let boundary = alignTarget(slot: s, step: st.step)
        st.targetSlot = boundary
        if s + epsSlots >= boundary && s - boundary <= lateGraceSlots {
            let accent = emit(boundary)
            return MetronomeTickResult(accent: accent, state: st, didRealign: true)
        }
        return MetronomeTickResult(accent: nil, state: st, didRealign: true)
    }
}
