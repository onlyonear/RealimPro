import SwiftUI

/// 底部可视化卡片模式。@AppStorage 跨容器/面板共享，KEYS 默认，ROLL 为次级 Beta。
enum VisualizerMode: String, CaseIterable {
    case keys
    case roll

    static let storageKey = "realim.visualizer.mode.v1"
}

struct VisualizerModePicker: View {
    @AppStorage(VisualizerMode.storageKey) private var mode = VisualizerMode.keys.rawValue

    var body: some View {
        Picker("Visualizer mode", selection: $mode) {
            Text("KEYS").tag(VisualizerMode.keys.rawValue)
            Text("ROLL β").tag(VisualizerMode.roll.rawValue)
        }
        .pickerStyle(.segmented)
        .frame(width: 158, height: 28)
        .labelsHidden()
    }
}
