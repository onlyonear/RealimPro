import SwiftUI

/// KEYS 页：与 PianoRollPanel 同尺寸卡片；header 同高（MIXER + 分段 + 图例），不新增行高。
struct LiveKeysPanel: View {
    @ObservedObject var store: LiveKeyStore
    let onClose: () -> Void

    var body: some View {
        VStack(spacing: 6) {
            header
            LiveKeyboardView(store: store)
                .padding(.horizontal, 10)
                .padding(.bottom, 8)
        }
        .background(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .fill(Color(UIColor.secondarySystemGroupedBackground))
                .shadow(color: Color.black.opacity(0.06), radius: 15, x: 0, y: 8)
        )
        .clipped()
        // [C2c-3b-S1.4] 仅 KEYS 页挂载期间视为可见；切到 ROLL、收起调音台或关闭面板都会
        // 触发 onDisappear，从而允许 PadRootView 在不可见时跳过键灯写入。
        .onAppear { store.setVisualActive(true) }
        .onDisappear { store.setVisualActive(false) }
    }

    private var header: some View {
        HStack(spacing: 10) {
            Button(action: onClose) {
                HStack(spacing: 3) {
                    Image(systemName: "chevron.down")
                    Text("MIXER")
                }
                .font(.system(size: 10, weight: .bold, design: .rounded))
                .foregroundColor(.secondary)
                .frame(height: 30)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            VisualizerModePicker()

            // [MIDI-VELCOMP] 真人输入监听力度档位（正式功能，Debug/Release 均可见）。
            MonitorVelocityDebugMenu()

            Spacer()

            legend
        }
        .padding(.horizontal, 14)
        .padding(.top, 6)
        .padding(.bottom, 2)
    }

    private var legend: some View {
        HStack(spacing: 8) {
            ForEach(LiveKeyTrack.priority) { track in
                HStack(spacing: 3) {
                    Circle().fill(track.color).frame(width: 7, height: 7)
                    Text(track.title)
                        .font(.system(size: 8, weight: .bold, design: .rounded))
                        .foregroundColor(.secondary)
                }
            }
        }
    }
}
