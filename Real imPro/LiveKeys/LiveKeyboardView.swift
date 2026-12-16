import SwiftUI

/// 真实 88 键（A0–C8）只读键盘：SOLO/PIANO/BASS 实时亮灯。
/// iPad 横屏主场景整宽等比；窄分屏/竖屏低于最小白键宽时允许横向滑动。
/// 几何口径参考旧 SettingsViews.PianoKeyboardView，已移除设音域拖拽与绑定。
struct LiveKeyboardView: View {
    @ObservedObject var store: LiveKeyStore

    private let startMidi = 21   // A0
    private let endMidi = 108    // C8
    private let minWhiteWidth: CGFloat = 13

    private var whiteMidis: [Int] { (startMidi...endMidi).filter(Self.isWhite) }
    private var blackMidis: [Int] { (startMidi...endMidi).filter { !Self.isWhite($0) } }

    var body: some View {
        GeometryReader { geo in
            let whiteCount = CGFloat(whiteMidis.count)
            let contentWidth = max(geo.size.width, whiteCount * minWhiteWidth)
            let whiteW = contentWidth / whiteCount
            let blackW = whiteW * 0.62
            let blackH = geo.size.height * 0.62

            ScrollView(.horizontal, showsIndicators: true) {
                ZStack(alignment: .topLeading) {
                    HStack(spacing: 0) {
                        ForEach(whiteMidis, id: \.self) { midi in
                            whiteKey(midi, width: whiteW, height: geo.size.height)
                        }
                    }

                    ForEach(blackMidis, id: \.self) { midi in
                        let before = numberOfWhiteKeys(from: startMidi, to: midi - 1)
                        let x = CGFloat(before) * whiteW - blackW / 2
                        blackKey(midi, width: blackW, height: blackH)
                            .offset(x: x)
                    }
                }
                .frame(width: contentWidth, height: geo.size.height)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
        .background(Color(UIColor.systemGray5).cornerRadius(6))
    }

    // MARK: - Keys

    private func whiteKey(_ midi: Int, width: CGFloat, height: CGFloat) -> some View {
        let downs = store.tracksDown(midi)
        let primary = downs.first
        return ZStack(alignment: .bottom) {
            RoundedRectangle(cornerRadius: 3)
                .fill(primary?.color ?? Color.white)
                .overlay(
                    RoundedRectangle(cornerRadius: 3)
                        .stroke(Color.gray.opacity(0.4), lineWidth: 0.5)
                )
            VStack(spacing: 3) {
                if downs.count > 1 { dots(downs.dropFirst(), diameter: 3.2) }
                if midi % 12 == 0 {
                    Text(noteName(midi))
                        .font(.system(size: 8, weight: .medium, design: .rounded))
                        .foregroundColor(primary == nil ? .secondary : .white.opacity(0.92))
                }
            }
            .padding(.bottom, 4)
        }
        .frame(width: width, height: height)
    }

    private func blackKey(_ midi: Int, width: CGFloat, height: CGFloat) -> some View {
        let downs = store.tracksDown(midi)
        let primary = downs.first
        return ZStack(alignment: .bottom) {
            RoundedRectangle(cornerRadius: 2.5)
                .fill(primary?.color ?? Color(white: 0.12))
                .overlay(
                    RoundedRectangle(cornerRadius: 2.5)
                        .stroke(Color.black.opacity(0.5), lineWidth: 0.5)
                )
            if downs.count > 1 {
                dots(downs.dropFirst(), diameter: 2.6)
                    .padding(.bottom, 4)
            }
        }
        .frame(width: width, height: height)
    }

    /// 同键其余轨色点。
    private func dots(_ tracks: ArraySlice<LiveKeyTrack>, diameter: CGFloat) -> some View {
        HStack(spacing: 2) {
            ForEach(Array(tracks), id: \.id) { track in
                Circle()
                    .fill(track.color)
                    .frame(width: diameter, height: diameter)
                    .overlay(Circle().stroke(Color.white.opacity(0.85), lineWidth: 0.5))
            }
        }
    }

    private func noteName(_ midi: Int) -> String {
        let names = ["C", "C#", "D", "D#", "E", "F", "F#", "G", "G#", "A", "A#", "B"]
        let pc = ((midi % 12) + 12) % 12
        return "\(names[pc])\(midi / 12 - 1)"
    }

    private static func isWhite(_ midi: Int) -> Bool {
        [0, 2, 4, 5, 7, 9, 11].contains(((midi % 12) + 12) % 12)
    }

    private func numberOfWhiteKeys(from lo: Int, to hi: Int) -> Int {
        guard lo <= hi else { return 0 }
        return (lo...hi).reduce(into: 0) { $0 += Self.isWhite($1) ? 1 : 0 }
    }
}
