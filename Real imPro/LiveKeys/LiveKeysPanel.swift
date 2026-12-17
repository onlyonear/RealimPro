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

            #if DEBUG
            // [MIDI-VELCOMP] 实时监听力度补偿 A/B（仅 DEBUG；Release 不显示、固定原声）。
            MonitorVelocityDebugMenu()
            #endif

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
