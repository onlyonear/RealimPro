import SwiftUI

/// 主时间网格 Canvas（不含固定键盘）。
/// [M2-a2] 不再按外部传入的滚动偏移做手动视口裁剪：M1 的 contentMinX preference
/// 在真机滚动/跟随下不可靠（曾恒为 0），会导致滚到后续小节时块被错误跳过绘制。
/// 音符量级（单遍/数遍 Repeat）全量提交给 Canvas，由外层 ScrollView 做系统裁剪。
struct PianoRollCanvasView: View {
    let timeline: PianoRollTimeline
    let layout: PianoRollLayout
    let visibleTracks: Set<PianoRollTrack>
    let playheadSlot: Double
    let activeSoloID: String?
    let activeBackingIDs: Set<String>

    private let beatSlot = 120.0

    var body: some View {
        Canvas { context, _ in
            drawGrid(context: &context)
            drawChords(context: &context)
            drawNotes(context: &context)
            drawPlayhead(context: &context)
        }
        .frame(width: layout.contentWidth,
               height: layout.chordHeight + layout.plotHeight)
    }

    // MARK: 网格

    private func drawGrid(context: inout GraphicsContext) {
        let spm = Double(timeline.slotsPerMeasure)
        let totalBars = timeline.measureCount
        let barWidth = CGFloat(spm / beatSlot) * layout.beatWidth

        // 拍线（浅）
        var beat: Double = 0
        let totalBeats = Double(timeline.totalSlots) / beatSlot
        while beat <= totalBeats {
            let x = layout.x(slot: beat * beatSlot)
            var path = Path()
            path.move(to: CGPoint(x: x, y: layout.chordHeight))
            path.addLine(to: CGPoint(x: x, y: layout.chordHeight + layout.plotHeight))
            let isBar = abs(beat.truncatingRemainder(dividingBy: spm / beatSlot)) < 0.001
            context.stroke(path, with: .color(Color.primary.opacity(isBar ? 0.18 : 0.07)), lineWidth: 1)
            beat += 1
        }

        // 小节底色交替 + 小节序号
        for bar in 0..<totalBars {
            let x0 = CGFloat(bar) * barWidth

            if bar % 2 == 1 {
                let rect = CGRect(x: x0, y: layout.chordHeight,
                                  width: barWidth, height: layout.plotHeight)
                context.fill(Path(rect), with: .color(Color.primary.opacity(0.035)))
            }
            // [M2-a F1] 显示全局小节号（含起播 startIndex）。
            // 注意：ScrollView 锚点 id 仍用相对 bar（roll-bar-\(bar)），勿把显示编号当数组下标。
            let label = Text("\(timeline.startIndex + bar + 1)")
                .font(.system(size: 8, weight: .medium, design: .rounded))
                .foregroundColor(.secondary.opacity(0.7))
            context.draw(label, at: CGPoint(x: x0 + 3, y: layout.chordHeight + 7), anchor: .topLeading)
        }

        // 和弦条分隔线
        let sepY = layout.chordHeight
        var sep = Path()
        sep.move(to: CGPoint(x: 0, y: sepY))
        sep.addLine(to: CGPoint(x: layout.contentWidth, y: sepY))
        context.stroke(sep, with: .color(Color.primary.opacity(0.15)), lineWidth: 1)
    }

    private func drawChords(context: inout GraphicsContext) {
        for chord in timeline.chords {
            let x = layout.x(slot: chord.startSlot)

            let text = Text(chord.label)
                .font(.system(size: 9, weight: .bold, design: .rounded))
                .foregroundColor(.secondary)
            context.draw(text, at: CGPoint(x: x + 3, y: layout.chordHeight / 2), anchor: .leading)
        }
    }

    // MARK: 音符块

    private func drawNotes(context: inout GraphicsContext) {
        let blockH = layout.blockHeight()

        for note in timeline.notes {
            guard visibleTracks.contains(note.track) else { continue }

            let x = layout.x(slot: note.startSlot)
            let w = max(2, layout.x(slot: note.startSlot + note.durationSlots) - x)

            let y = layout.y(midi: note.midi)
            let rect = CGRect(x: x, y: y - blockH / 2, width: w, height: blockH)

            let isActive: Bool
            switch note.track {
            case .solo:
                isActive = (note.id == activeSoloID)
            case .piano, .bass:
                isActive = activeBackingIDs.contains(note.id)
            }

            let base = color(for: note.track)
            let fill = isActive ? base : base.opacity(note.track == .solo ? 0.92 : 0.72)
            let radius = min(3, blockH / 2)
            context.fill(Path(roundedRect: rect, cornerRadius: radius), with: .color(fill))

            if isActive {
                context.stroke(
                    Path(roundedRect: rect, cornerRadius: radius),
                    with: .color(Color.white.opacity(0.9)),
                    lineWidth: 1.2
                )
            }
        }
    }

    private func drawPlayhead(context: inout GraphicsContext) {
        let x = layout.x(slot: playheadSlot)
        guard x >= 0, x <= layout.contentWidth else { return }
        var line = Path()
        line.move(to: CGPoint(x: x, y: 0))
        line.addLine(to: CGPoint(x: x, y: layout.chordHeight + layout.plotHeight))
        context.stroke(line, with: .color(Color.red.opacity(0.85)), lineWidth: 1.5)

        let head = CGRect(x: x - 4, y: 0, width: 8, height: 8)
        context.fill(Path(roundedRect: head, cornerRadius: 2), with: .color(.red))
    }

    private func color(for track: PianoRollTrack) -> Color {
        switch track {
        case .solo: return Color.orange
        case .piano: return Color(red: 0.30, green: 0.55, blue: 0.95)
        case .bass: return Color(red: 0.20, green: 0.70, blue: 0.45)
        }
    }
}

/// 左侧固定键盘（与主区共用 y 映射）。
struct PianoRollKeyboardView: View {
    let layout: PianoRollLayout

    var body: some View {
        Canvas { context, _ in
            let blackPC: Set<Int> = [1, 3, 6, 8, 10]
            for midi in stride(from: layout.minMidi, through: layout.maxMidi, by: 1) {
                let y = layout.y(midi: midi)
                let h = layout.blockHeight()
                let isBlack = blackPC.contains(((midi % 12) + 12) % 12)
                let rect = CGRect(x: 0, y: y - h / 2,
                                  width: layout.keyWidth, height: max(1.5, h - 0.5))
                context.fill(
                    Path(rect),
                    with: .color(isBlack ? Color(white: 0.18) : Color(white: 0.92))
                )
                if midi % 12 == 0 {
                    let name = Text("C\(midi / 12 - 1)")
                        .font(.system(size: 7, weight: .medium))
                        .foregroundColor(isBlack ? .white.opacity(0.7) : .secondary)
                    context.draw(name, at: CGPoint(x: 3, y: y), anchor: .leading)
                }
            }
        }
        .frame(width: layout.keyWidth,
               height: layout.chordHeight + layout.plotHeight)
        .overlay(alignment: .trailing) {
            Rectangle().fill(Color.primary.opacity(0.15)).frame(width: 1)
        }
    }
}
