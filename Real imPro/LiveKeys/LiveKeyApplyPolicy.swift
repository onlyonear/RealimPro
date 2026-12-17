import Foundation

/// [C2c-3b-S1.4] 实时键灯写入门控（纯逻辑，便于离线 harness）。
///
/// 伴奏（bass/piano）音符在音频调度线程逐音到达 `onKeyVisual`，再 hop 到主线程
/// 写入 `LiveKeyStore.counts`。`LiveKeyStore` 是 Pad 根视图的 `@StateObject`，
/// 即使键盘可视化面板当前未挂载，写入仍会让持有它的 Pad 根视图失效重算。
/// 键盘不可见时这些计数没有任何消费者，因此可在主线程入口直接丢弃。
enum LiveKeyApplyPolicy {
    /// - Parameters:
    ///   - visualActive: 键盘可视化面板（KEYS 页）当前是否挂载可见。
    ///   - gateEnabled: 降载开关；false 时始终允许写入，复现旧行为（DEBUG A/B 对照）。
    /// - Returns: 是否允许把本次键灯事件写入 store。
    static func allows(visualActive: Bool, gateEnabled: Bool) -> Bool {
        !gateEnabled || visualActive
    }

    #if DEBUG
    /// DEBUG A/B 开关持久化 key，与 ChordChartView 的 C2c3b 面板共用。
    static let debugGateDefaultsKey = "c2c3b.spike.keyGate"

    /// DEBUG 实验默认开启；Release 不读取该开关，也不执行门控（见 PadRootView 调用处）。
    static var debugGateEnabled: Bool {
        let defaults = UserDefaults.standard
        return defaults.object(forKey: debugGateDefaultsKey) as? Bool ?? true
    }
    #endif
}
