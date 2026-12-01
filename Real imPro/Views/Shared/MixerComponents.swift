import SwiftUI

struct MixerTrackView: View {
    let title: String
    let icon: String
    @Binding var volume: Float
    @Binding var isMuted: Bool
    
    var body: some View {
        VStack(spacing: 10) {
            HStack(spacing: 4) {
                Image(systemName: icon)
                    .font(.system(size: 10, weight: .medium))
                Text(title)
                    .font(.system(size: 10, weight: .bold, design: .rounded))
                    .kerning(0.8)
            }
            .foregroundColor(isMuted ? .gray.opacity(0.6) : .secondary)
            
            Slider(value: $volume, in: 0...1)
                .tint(isMuted ? .gray.opacity(0.2) : .primary)
                .disabled(isMuted)
                .animation(.easeInOut(duration: 0.2), value: isMuted)
            
            Button(action: {
                let generator = UIImpactFeedbackGenerator(style: .light)
                generator.impactOccurred()
                withAnimation(.spring(response: 0.3, dampingFraction: 0.7)) {
                    isMuted.toggle()
                }
            }) {
                ZStack {
                    Circle()
                        .fill(isMuted ? Color.red.opacity(0.15) : Color.gray.opacity(0.1))
                        .frame(width: 44, height: 44)
                    
                    Image(systemName: isMuted ? "speaker.slash.fill" : "speaker.wave.2.fill")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundColor(isMuted ? .red : .primary.opacity(0.8))
                }
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(PressableButtonStyle())
        }
    }
}

// MARK: - 🎚️ Solo 乐器轨（标题可下拉换 7 种乐器，替换原固定 SAX 轨）
struct SoloInstrumentTrackView: View {
    @Binding var soloInstrument: SoloInstrument
    let isSessionRunning: Bool
    @Binding var volume: Float
    @Binding var isMuted: Bool

    var body: some View {
        VStack(spacing: 10) {
            // 标题：下拉 Menu（7 项 + 选中勾 + 下拉箭头）；会话进行中禁用并置灰。
            Menu {
                ForEach(SoloInstrument.allCases) { inst in
                    Button {
                        let generator = UIImpactFeedbackGenerator(style: .light)
                        generator.impactOccurred()
                        soloInstrument = inst
                    } label: {
                        HStack {
                            Text(inst.displayName)
                            if soloInstrument == inst { Image(systemName: "checkmark") }
                        }
                    }
                }
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: soloInstrument.icon)
                        .font(.system(size: 10, weight: .medium))
                    Text(soloInstrument.shortLabel)
                        .font(.system(size: 10, weight: .bold, design: .rounded))
                        .kerning(0.8)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                    Image(systemName: "chevron.up.chevron.down")
                        .font(.system(size: 7, weight: .bold))
                }
                .foregroundColor((isSessionRunning || isMuted) ? .gray.opacity(0.6) : .secondary)
            }
            .disabled(isSessionRunning)
            .opacity(isSessionRunning ? 0.4 : 1)

            // 音量 / 静音：完全复用原 SAX 轨（track 0）逻辑
            Slider(value: $volume, in: 0...1)
                .tint(isMuted ? .gray.opacity(0.2) : .primary)
                .disabled(isMuted)
                .animation(.easeInOut(duration: 0.2), value: isMuted)

            Button(action: {
                let generator = UIImpactFeedbackGenerator(style: .light)
                generator.impactOccurred()
                withAnimation(.spring(response: 0.3, dampingFraction: 0.7)) {
                    isMuted.toggle()
                }
            }) {
                ZStack {
                    Circle()
                        .fill(isMuted ? Color.red.opacity(0.15) : Color.gray.opacity(0.1))
                        .frame(width: 44, height: 44)
                    Image(systemName: isMuted ? "speaker.slash.fill" : "speaker.wave.2.fill")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundColor(isMuted ? .red : .primary.opacity(0.8))
                }
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(PressableButtonStyle())
        }
    }
}
