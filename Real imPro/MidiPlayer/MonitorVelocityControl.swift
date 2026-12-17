import SwiftUI

/// [MIDI-VELCOMP] 键盘面板上的实时弹奏力度菜单。
///
/// 正式功能（Debug/Release 均可见）：展开屏幕键盘即可在 Natural/Light/Medium/Strong 间切换，
/// 下一个真人输入 note-on 立即生效，无需重启。仅影响外接键盘/用户轮的监听力度，
/// 不影响电脑回应、自动伴奏、录音、评分与导出。
struct MonitorVelocityDebugMenu: View {
    @AppStorage(MonitorVelocitySetting.defaultsKey)
    private var modeRaw: String = MonitorVelocitySetting.defaultMode.rawValue

    private var mode: MonitorVelocityMode {
        MonitorVelocityMode(rawValue: modeRaw) ?? MonitorVelocitySetting.defaultMode
    }

    var body: some View {
        Menu {
            Picker("Monitor Velocity", selection: $modeRaw) {
                ForEach(MonitorVelocityMode.allCases) { m in
                    Text(m.label).tag(m.rawValue)
                }
            }
        } label: {
            HStack(spacing: 2) {
                Image(systemName: mode == .original ? "speaker.wave.1" : "speaker.wave.2.fill")
                Text(mode.shortLabel)
            }
            .font(.system(size: 9, weight: .bold, design: .rounded))
            .foregroundColor(mode == .original ? .secondary : .orange)
            .frame(height: 30)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Keyboard touch response")
    }
}
