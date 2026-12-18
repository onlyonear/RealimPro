import SwiftUI

/// 调音台右上角键盘入口进入后的同尺寸可视化页：KEYS（默认）/ ROLL β。
struct VisualizerSwitcher: View {
    @ObservedObject var rollStore: PianoRollStore
    // [M3-d1] 改 let：Switcher 父层不随按键 counts 刷新；
    // keyStore 仅透传给自行观察的键灯叶子（KEYS 面板 / ROLL 键盘叶子）。
    let keyStore: LiveKeyStore
    let onClose: () -> Void

    @AppStorage(VisualizerMode.storageKey) private var mode = VisualizerMode.keys.rawValue

    var body: some View {
        switch VisualizerMode(rawValue: mode) ?? .keys {
        case .keys:
            LiveKeysPanel(store: keyStore, onClose: onClose)
        case .roll:
            PianoRollPanel(store: rollStore, keyStore: keyStore, onClose: onClose)
        }
    }
}
