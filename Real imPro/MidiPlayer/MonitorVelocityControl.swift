#if DEBUG
import SwiftUI

/// [MIDI-VELCOMP] 键盘面板上的实时监听力度 A/B 菜单（仅 DEBUG）。
/// 展开屏幕键盘即可在 Original/Light/Medium/Strong 间切换，下一个 note-on 立即生效，
/// 无需重启；Release 不编译，正式包固定原声。
struct MonitorVelocityDebugMenu: View {
    @AppStorage(MonitorVelocitySetting.defaultsKey)
    private var modeRaw: String = MonitorVelocityMode.original.rawValue

    private var mode: MonitorVelocityMode {
        MonitorVelocityMode(rawValue: modeRaw) ?? .original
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
                Image(systemName: "speaker.wave.2")
                Text(mode.shortLabel.replacingOccurrences(of: "VEL ", with: ""))
            }
            .font(.system(size: 9, weight: .bold, design: .rounded))
            .foregroundColor(mode == .original ? .secondary : .orange)
            .frame(height: 30)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Monitor velocity compensation")
    }
}
#endif
