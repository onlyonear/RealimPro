import SwiftUI

/// [M3-d1] 卷帘左侧键盘的实时按键高亮叶子。
///
/// 与 KEYS 页共享同一个 `LiveKeyStore`（同一通道映射、引用计数、tie 重叠与复位），
/// 由本叶子自行 `@ObservedObject` 观察：按键事件只重绘本层，不唤醒
/// `PianoRollPanel` 主体、静态键盘底图或右侧时间轴（延续 M3-b1a/b1b 的刷新隔离）。
///
/// 仅做视觉镜像，不参与发声、量化、评分或播放头。
struct PianoRollKeyboardLiveLayer: View {
    @ObservedObject var keyStore: LiveKeyStore
    let layout: PianoRollLayout

    var body: some View {
        Canvas { context, _ in
            let blockH = layout.blockHeight()

            // 只遍历当前谱面可见音域。范围外的按下音直接跳过：
            // PianoRollLayout.y 会把越界 midi clamp 到最高/最低键，
            // 若对全部按下音绘制会造成边界键“假亮”（M3-d1 外审修订点）。
            for midi in stride(from: layout.minMidi, through: layout.maxMidi, by: 1) {
                // tracksDown 已按 SOLO > PIANO > BASS 优先级排序；首项为主色。
                guard let primary = keyStore.tracksDown(midi).first else { continue }

                let y = layout.y(midi: midi)
                let rect = CGRect(
                    x: 1,
                    y: y - blockH / 2,
                    width: layout.keyWidth - 2,
                    height: blockH
                )
                let radius = min(3, blockH / 2)
                let path = Path(roundedRect: rect, cornerRadius: radius)
                context.fill(path, with: .color(primary.color.opacity(0.95)))
                context.stroke(path, with: .color(Color.white.opacity(0.9)), lineWidth: 1)
            }
        }
        .frame(width: layout.keyWidth,
               height: layout.chordHeight + layout.plotHeight)
        .allowsHitTesting(false)
    }
}
