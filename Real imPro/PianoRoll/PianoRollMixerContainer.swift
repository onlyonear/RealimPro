import SwiftUI

/// 调音台 / 卷帘 同尺寸切换容器。
/// 一期策略（外审 P1-1 选 a）：
/// - 不修改 PadMixerView（把手、背景、问号、Menu 全部保持）；
/// - 仅在 PadRoot 侧叠加右上角 ROLL 入口（与左上问号对称，位于把手行空白区）；
/// - ROLL 为同尺寸替换页，自带同款圆角/底色/阴影；
/// - 用 GeometryReader 记录展开态调音台高度约束 ROLL；折叠态不显示入口、不分页。
/// 整卡跟手滑动 / 把手手势留待 iPad 真机 spike 后另开 PadMixerView 追加 hunk。
struct PianoRollMixerContainer<Mixer: View, Roll: View>: View {
    @Binding var isMixerExpanded: Bool
    @Binding var showRoll: Bool
    @State private var mixerHeight: CGFloat?

    @ViewBuilder let mixer: () -> Mixer
    @ViewBuilder let roll: () -> Roll

    var body: some View {
        Group {
            if showRoll && isMixerExpanded {
                roll()
                    .frame(height: mixerHeight ?? 176)
            } else {
                mixer()
                    .background(heightReader)
                    .overlay(alignment: .topTrailing) {
                        if isMixerExpanded && !showRoll {
                            Button {
                                let gen = UIImpactFeedbackGenerator(style: .light)
                                gen.impactOccurred()
                                withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) {
                                    showRoll = true
                                }
                            } label: {
                                Image(systemName: "pianokeys")
                                    .font(.system(size: 16, weight: .semibold))
                                    .foregroundColor(.secondary)
                                    .frame(width: 44, height: 44)
                                    .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .padding(.top, 4)
                            .padding(.trailing, 10)
                            .accessibilityLabel("Open piano roll")
                        }
                    }
            }
        }
        .animation(.spring(response: 0.35, dampingFraction: 0.8), value: showRoll)
    }

    private var heightReader: some View {
        GeometryReader { proxy in
            Color.clear
                .onAppear { mixerHeight = proxy.size.height }
                .onChange(of: proxy.size.height) { newValue in
                    mixerHeight = newValue
                }
        }
    }
}
