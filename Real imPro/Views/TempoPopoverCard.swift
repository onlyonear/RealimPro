import SwiftUI

// MARK: - BPM 速度选择卡片（参考 iRealPro）
/// 大数字 + -/+ 按钮 + 滑块，步进 ±1
///
/// MET-1a：`metronomeOn == nil` 时中间保持静态图标（Phone 两个调用点与 Preview 零变化）；
/// 非 nil（iPad Pad / Lick）时为可点开关。视觉完全绑定外部 `isOn`，卡片内不保存本地
/// 开关 State——外部 guard 拒绝开启时，图标才能可靠回弹（二轮外审细节 4）。
struct TempoPopoverCard: View {
    @Binding var tempo: Int
    var metronomeOn: Binding<Bool>? = nil

    var body: some View {
        VStack(spacing: 16) {
            // 标题 + 大数字
            VStack(spacing: 4) {
                Text("Tempo")
                    .font(.subheadline)
                    .foregroundColor(.secondary)
                Text("\(tempo)")
                    .font(.system(size: 48, weight: .light))
            }

            // - 按钮 / 节拍器图标 / + 按钮
            HStack(spacing: 24) {
                Button {
                    if tempo > 40 { tempo -= 1 }
                } label: {
                    Image(systemName: "minus.circle.fill")
                        .font(.system(size: 32))
                        .foregroundColor(.accentColor)
                }

                metronomeControl

                Button {
                    if tempo < 240 { tempo += 1 }
                } label: {
                    Image(systemName: "plus.circle.fill")
                        .font(.system(size: 32))
                        .foregroundColor(.accentColor)
                }
            }

            // 滑块
            Slider(value: Binding(
                get: { Double(tempo) },
                set: { tempo = Int($0) }
            ), in: 40...240, step: 1)
            .tint(.accentColor)
        }
        .padding(24)
    }

    /// 中间节拍器控件。视觉占位始终是 28pt 图标；44×44 热区通过 overlay 扩展，
    /// 不参与 HStack 布局，避免撑高固定 280×200 弹层（外审 P2-3/P2-5）。
    @ViewBuilder
    private var metronomeControl: some View {
        if let metronomeOn {
            Image(systemName: "metronome")
                .font(.system(size: 28))
                .foregroundColor(metronomeOn.wrappedValue ? Color.accentColor : .secondary)
                .accessibilityHidden(true)
                .overlay(alignment: .center) {
                    Button {
                        metronomeOn.wrappedValue.toggle()
                    } label: {
                        Color.clear
                            .frame(width: 44, height: 44)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Metronome")
                    .accessibilityAddTraits(.isButton)
                }
        } else {
            Image(systemName: "metronome")
                .font(.system(size: 28))
                .foregroundColor(.secondary)
        }
    }
}
