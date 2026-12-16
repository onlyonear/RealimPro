import SwiftUI

/// 调音台右上角键盘入口进入后的同尺寸可视化页：KEYS（默认）/ ROLL β。
struct VisualizerSwitcher: View {
    @ObservedObject var rollStore: PianoRollStore
    @ObservedObject var keyStore: LiveKeyStore
    let onClose: () -> Void

    @AppStorage(VisualizerMode.storageKey) private var mode = VisualizerMode.keys.rawValue

    var body: some View {
        switch VisualizerMode(rawValue: mode) ?? .keys {
        case .keys:
            LiveKeysPanel(store: keyStore, onClose: onClose)
        case .roll:
            PianoRollPanel(store: rollStore, onClose: onClose)
        }
    }
}
