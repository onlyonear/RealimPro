import SwiftUI
import Combine

/// 卷帘页：顶部工具条 + 固定键盘 + 水平滚动时间轴。高度由 Container 约束（与调音台一致）。
struct PianoRollPanel: View {
    @ObservedObject var store: PianoRollStore
    // [M3-d1] 用 let 持有共享键灯 Store：Panel 主体不随按键刷新，
    // 仅下传给 PianoRollKeyboardLiveLayer 叶子自行观察。
    let keyStore: LiveKeyStore
    let onClose: () -> Void

    @State private var beatWidth: CGFloat = 26
    @State private var followPulse: Int = 0

    var body: some View {
        VStack(spacing: 0) {
            toolbar
            if let tl = store.timeline, tl.totalSlots > 0 {
                rollBody(timeline: tl)
            } else {
                emptyState
            }
        }
        .background(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .fill(Color(UIColor.secondarySystemGroupedBackground))
                .shadow(color: Color.black.opacity(0.06), radius: 15, x: 0, y: 8)
        )
        .clipped()
    }

    // MARK: 工具条

    private var toolbar: some View {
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

            // [M2-b] KEYS/ROLL 统一分段；模式与 LiveKeys 页共享 @AppStorage。
            VisualizerModePicker()

            ForEach(PianoRollTrack.allCases) { track in
                chip(track)
            }

            Spacer()

            Button {
                let newValue = !store.followPlayhead
                store.setFollow(newValue)
                if newValue { followPulse += 1 }
            } label: {
                Image(systemName: store.followPlayhead ? "location.fill" : "location")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundColor(store.followPlayhead ? .accentColor : .secondary)
                    .frame(width: 30, height: 30)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Follow playhead")

            // 水平缩放
            Button {
                beatWidth = max(14, beatWidth - 6)
            } label: {
                Image(systemName: "minus.magnifyingglass")
                    .font(.system(size: 12)).foregroundColor(.secondary)
                    .frame(width: 28, height: 30)
            }
            .buttonStyle(.plain)

            Button {
                beatWidth = min(64, beatWidth + 6)
            } label: {
                Image(systemName: "plus.magnifyingglass")
                    .font(.system(size: 12)).foregroundColor(.secondary)
                    .frame(width: 28, height: 30)
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 14)
        .padding(.top, 6)
        .padding(.bottom, 4)
    }

    private func chip(_ track: PianoRollTrack) -> some View {
        let on = store.visibleTracks.contains(track)
        return Button {
            store.toggle(track)
        } label: {
            Text(track.title)
                .font(.system(size: 9, weight: .bold, design: .rounded))
                .padding(.horizontal, 8)
                .frame(height: 22)
                .background(
                    Capsule().fill(on ? trackColor(track).opacity(0.22)
                                      : Color.primary.opacity(0.06))
                )
                .foregroundColor(on ? trackColor(track) : .secondary)
        }
        .buttonStyle(.plain)
    }

    private var emptyState: some View {
        VStack(spacing: 8) {
            Image(systemName: "pianokeys")
                .font(.system(size: 22)).foregroundColor(.secondary.opacity(0.6))
            Text("Press play to see notes")
                .font(.system(size: 11, weight: .medium, design: .rounded))
                .foregroundColor(.secondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: 主体

    private func rollBody(timeline tl: PianoRollTimeline) -> some View {
        GeometryReader { geo in
            let plotH = max(60, geo.size.height)
            let keyW: CGFloat = 46   // 与 PianoRollLayout.keyWidth 默认值保持一致
            let realLayout = PianoRollLayout.make(
                totalSlots: tl.totalSlots,
                notes: tl.notes,
                plotWidth: geo.size.width - keyW,
                plotHeight: plotH - 10,
                beatWidth: beatWidth
            )

            HStack(spacing: 0) {
                // [M3-d1] 静态键盘底图 + 实时按键高亮叶子（共享 LiveKeyStore）。
                ZStack {
                    PianoRollKeyboardView(layout: realLayout)
                    PianoRollKeyboardLiveLayer(keyStore: keyStore, layout: realLayout)
                }

                ScrollViewReader { proxy in
                    ScrollView(.horizontal, showsIndicators: true) {
                        ZStack(alignment: .topLeading) {
                            // [M3-b1b] 静态层仅依赖 timeline/layout/可见轨，Equatable 跳过播放期重绘。
                            PianoRollStaticCanvas(
                                timeline: tl,
                                layout: realLayout,
                                visibleTracks: store.visibleTracks
                            )
                            .equatable()

                            // 动态层：播放头 + 活动高亮，TimelineView 按显示帧拉取，不逐帧发布 Store。
                            PianoRollPlayheadLayer(
                                store: store,
                                timeline: tl,
                                layout: realLayout,
                                visibleTracks: store.visibleTracks,
                                onBarEdge: { bar, liveHead in
                                    handleBarEdge(bar, liveHead: liveHead, proxy: proxy)
                                }
                            )
                            .allowsHitTesting(false)

                            // 小节锚点（自动跟随），透明且不拦截点击。
                            HStack(spacing: 0) {
                                ForEach(0..<tl.measureCount, id: \.self) { bar in
                                    Color.clear
                                        .frame(width: CGFloat(tl.slotsPerMeasure) / 120.0 * beatWidth)
                                        .id("roll-bar-\(bar)")
                                }
                            }
                            .frame(width: realLayout.contentWidth,
                                   height: realLayout.chordHeight + realLayout.plotHeight,
                                   alignment: .topLeading)
                            .allowsHitTesting(false)
                        }
                    }
                    .onChange(of: followPulse) { _ in
                        // [PianoRoll M1-r1] FOLLOW 重新打开时主动定位一次。
                        // [M3-b1b] 播放中 playheadSlot 不再逐帧提交，必须走同一实时采样口，
                        // 否则会滚回起播/上一提交位（外审 §3.3）。0.15s 动画保持不变。
                        let head = store.currentTransportHead() ?? store.playheadSlot
                        let bar = max(0, PianoRollHeadResolver.bar(
                            slot: head, slotsPerMeasure: tl.slotsPerMeasure))
                        withAnimation(.linear(duration: 0.15)) {
                            proxy.scrollTo("roll-bar-\(bar)", anchor: .leading)
                        }
                    }
                }
            }
        }
        .padding(.horizontal, 8)
        .padding(.bottom, 8)
    }

    /// [M3-b1b] 动态层 bar 变化事件入口：保留原小节跟随门控与 0.12s 线性动画。
    /// bar 由显示帧实时 head 换算；Trading fold 回绕（末小节→0）也是变化，正常触发。
    private func handleBarEdge(_ bar: Int, liveHead: Double, proxy: ScrollViewProxy) {
        #if DEBUG
        // [M3-b1b] head 取动态层当帧实时值；播放中 store.playheadSlot 是 committed 位、不逐帧更新。
        print("[RollDiag] ui bar=\(bar) head=\(String(format: "%.1f", liveHead)) committed=\(String(format: "%.1f", store.playheadSlot)) follow=\(store.followPlayhead) playing=\(store.isPlaying) paused=\(store.isPaused)")
        #endif
        guard store.followPlayhead, store.isPlaying, !store.isPaused else { return }
        withAnimation(.linear(duration: 0.12)) {
            proxy.scrollTo("roll-bar-\(max(0, bar))", anchor: .leading)
        }
    }

    private func trackColor(_ track: PianoRollTrack) -> Color {
        switch track {
        case .solo: return .orange
        case .piano: return Color(red: 0.30, green: 0.55, blue: 0.95)
        case .bass: return Color(red: 0.20, green: 0.70, blue: 0.45)
        }
    }
}
