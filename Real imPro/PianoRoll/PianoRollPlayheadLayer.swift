import SwiftUI

/// [M3-b1b] 卷帘动态层：播放头 + 活动音符高亮。
///
/// 只承载“播放期每显示帧变化”的内容，按屏幕刷新率从无状态采样口拉取 slot 直接绘制，
/// 不把播放头逐帧写回 Store（committed 位仍由暂停/结束/停止/reset 等边沿写入）。
/// 静态网格/和弦/音符底图见 `PianoRollStaticCanvas`。
///
/// 小节跟随：显示帧内算出的 bar 通过 `.onChange(of:)` 在 SwiftUI 更新事件中回调，
/// **不在 Canvas 绘制闭包内执行滚动副作用**；是否真正滚动由 Panel 按
/// follow/isPlaying/!isPaused 门控并套用既有 0.12s 动画。
struct PianoRollPlayheadLayer: View {
    @ObservedObject var store: PianoRollStore

    let timeline: PianoRollTimeline
    let layout: PianoRollLayout
    let visibleTracks: Set<PianoRollTrack>
    /// bar 变化事件；第二参数为该帧实时 head（仅 DEBUG 诊断用，避免回读陈旧 committed 位）。
    let onBarEdge: (Int, Double) -> Void

    var body: some View {
        // 暂停/停止时挂起周期调度，避免空闲高刷；暂停冻结位由 store.playheadSlot 提供，
        // 暂停 commit 写入会经 @ObservedObject 触发一次本层重绘。
        let paused = !store.isPlaying || store.isPaused

        TimelineView(AnimationTimelineSchedule(minimumInterval: nil, paused: paused)) { _ in
            let head = displayHead
            let bar = PianoRollHeadResolver.bar(
                slot: head, slotsPerMeasure: timeline.slotsPerMeasure)

            Canvas { context, _ in
                drawActiveNotes(context: &context, head: head)
                drawPlayhead(context: &context, head: head)
            }
            .frame(width: layout.contentWidth,
                   height: layout.chordHeight + layout.plotHeight)
            .onChange(of: bar) { newBar in
                onBarEdge(newBar, head)
            }
        }
    }

    /// 播放运行态读实时时钟（不入库）；暂停/自然结束/停止/初始显示已提交的权威位。
    private var displayHead: Double {
        if store.isPlaying, !store.isPaused,
           let live = store.currentTransportHead() {
            return live
        }
        return store.playheadSlot
    }

    // MARK: 活动高亮（数量少：当前发声的伴奏块 + 至多一个 SOLO 块）

    private func drawActiveNotes(context: inout GraphicsContext, head: Double) {
        let blockH = layout.blockHeight()
        let backing = PianoRollActiveNotes.backingIDs(
            head: head, notes: timeline.notes, visibleTracks: visibleTracks)

        for note in timeline.notes {
            let isActive: Bool
            switch note.track {
            case .solo:
                isActive = (note.id == store.activeSoloID)
            case .piano, .bass:
                isActive = backing.contains(note.id)
            }
            guard isActive else { continue }

            let x = layout.x(slot: note.startSlot)
            let w = max(2, layout.x(slot: note.startSlot + note.durationSlots) - x)
            let y = layout.y(midi: note.midi)
            let rect = CGRect(x: x, y: y - blockH / 2, width: w, height: blockH)
            let radius = min(3, blockH / 2)
            let base = trackColor(note.track)

            context.fill(Path(roundedRect: rect, cornerRadius: radius), with: .color(base))
            context.stroke(
                Path(roundedRect: rect, cornerRadius: radius),
                with: .color(Color.white.opacity(0.9)),
                lineWidth: 1.2
            )
        }
    }

    private func drawPlayhead(context: inout GraphicsContext, head: Double) {
        let x = layout.x(slot: head)
        guard x >= 0, x <= layout.contentWidth else { return }
        var line = Path()
        line.move(to: CGPoint(x: x, y: 0))
        line.addLine(to: CGPoint(x: x, y: layout.chordHeight + layout.plotHeight))
        context.stroke(line, with: .color(Color.red.opacity(0.85)), lineWidth: 1.5)

        let headRect = CGRect(x: x - 4, y: 0, width: 8, height: 8)
        context.fill(Path(roundedRect: headRect, cornerRadius: 2), with: .color(.red))
    }

    private func trackColor(_ track: PianoRollTrack) -> Color {
        switch track {
        case .solo: return Color.orange
        case .piano: return Color(red: 0.30, green: 0.55, blue: 0.95)
        case .bass: return Color(red: 0.20, green: 0.70, blue: 0.45)
        }
    }
}
