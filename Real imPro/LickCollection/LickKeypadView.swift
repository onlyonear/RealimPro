import SwiftUI

/// Step-time keypad. All gestures are translated into reducer actions;
/// this view never owns score state.
struct LickKeypadView<Content: View>: View {
    @ObservedObject var viewModel: LickEditorViewModel

    /// 和弦录入行（根音 / 性质 / Apply / Clear）由外层注入，排在 Rest 操作行之下、时值网格之上。
    @ViewBuilder var chordSection: Content

    /// 白键总高；音名贴底显示，黑键悬浮上半部分。
    private let whiteKeyHeight: CGFloat = 64

    private let basicDurations: [LickDuration] = [
        LickDuration(base: .whole),
        LickDuration(base: .half),
        LickDuration(base: .quarter),
        LickDuration(base: .eighth),
        LickDuration(base: .sixteenth),
        LickDuration(base: .thirtySecond)
    ]

    private let dottedDurations: [LickDuration] = [
        LickDuration(base: .half, dots: 1),
        LickDuration(base: .quarter, dots: 1),
        LickDuration(base: .eighth, dots: 1),
        LickDuration(base: .sixteenth, dots: 1)
    ]

    private let tripletDurations: [LickDuration] = [
        LickDuration(base: .quarter, tuplet: .triplet),
        LickDuration(base: .eighth, tuplet: .triplet),
        LickDuration(base: .sixteenth, tuplet: .triplet)
    ]

    private let quintupletDurations: [LickDuration] = [
        LickDuration(base: .quarter, tuplet: .quintuplet),
        LickDuration(base: .eighth, tuplet: .quintuplet),
        LickDuration(base: .sixteenth, tuplet: .quintuplet)
    ]

    private let accidentals: [(label: String, value: LickAccidental?)] = [
        ("♯", .sharp),
        ("♭", .flat),
        ("♮", .natural),
        ("Off", nil)
    ]

    var body: some View {
        ScrollViewReader { proxy in
            VStack(alignment: .leading, spacing: 12) {
                octavePicker(proxy: proxy)
                pianoStrip()
                actionRow
                chordSection
                durationSection
                // accidentalSection（♯/♭/♮/Off）本版不暴露给用户；后台 accidentals 数组与 accidentalButton 保留，恢复入口只需把 accidentalSection 挂回本行。
            }
            .padding(14)
            .background(Color(uiColor: .secondarySystemBackground))
            .clipShape(RoundedRectangle(cornerRadius: 14))
            .onAppear { scrollToOctave(viewModel.entryOctave, proxy: proxy) }
        }
    }

    // MARK: - Octave

    /// 全键盘栏按钮统一高度，对齐八度档位键。
    private let buttonHeight: CGFloat = 32

    private func octavePicker(proxy: ScrollViewProxy) -> some View {
        HStack(spacing: 8) {
            ForEach(LickEditorViewModel.entryOctaveChoices, id: \.self) { oct in
                Button("C\(oct)") {
                    viewModel.entryOctave = oct
                    scrollToOctave(oct, proxy: proxy)
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .font(.caption)
                .frame(height: buttonHeight)
                .tint(viewModel.entryOctave == oct ? .accentColor : .secondary)
                .accessibilityLabel("Octave \(oct)")
            }
            Spacer()
        }
    }

    /// 档位八度锚点 midi：C 键在域内则取 C；越界（C2=36 低于 A2=45）钳到域内最近端。
    private func anchorMidi(forOctave oct: Int) -> Int {
        let cMidi = 12 * (oct + 1)   // C4 = 60
        let lo = LickPitch.supportedMIDIRange.lowerBound
        let hi = LickPitch.supportedMIDIRange.upperBound
        return min(max(cMidi, lo), hi)
    }

    private func scrollToOctave(_ oct: Int, proxy: ScrollViewProxy) {
        proxy.scrollTo(anchorMidi(forOctave: oct), anchor: .leading)
    }

    /// 音域内白键 midi 序列（A2–G6，去黑键）。
    private var whiteMidis: [Int] {
        LickPitch.supportedMIDIRange.filter { !LickEditorViewModel.isBlackMidi($0) }
    }

    /// 白键右侧悬浮黑键 midi；无上邻黑键（E/B）返回 nil。
    private func blackAbove(whiteMidi: Int) -> Int? {
        let upper = whiteMidi + 1
        guard LickPitch.supportedMIDIRange.contains(upper),
              LickEditorViewModel.isBlackMidi(upper) else { return nil }
        return upper
    }

    // MARK: - Piano-key strip (single-octave viewport, continuous multi-octave scroll)

    private func pianoStrip() -> some View {
        GeometryReader { geo in
            let whiteW = max(26, geo.size.width / 7)
            let blackW = whiteW * 0.62
            ScrollView(.horizontal, showsIndicators: false) {
                ZStack(alignment: .top) {
                    HStack(spacing: 0) {
                        ForEach(whiteMidis, id: \.self) { midi in
                            whiteKey(midi: midi, width: whiteW)
                        }
                    }
                    HStack(spacing: 0) {
                        ForEach(whiteMidis, id: \.self) { wm in
                            if let bm = blackAbove(whiteMidi: wm) {
                                blackSlot(midi: bm, whiteWidth: whiteW, blackWidth: blackW)
                            } else {
                                emptySlot(width: whiteW)
                            }
                        }
                    }
                }
            }
        }
        .frame(height: whiteKeyHeight)
    }

    private func whiteKey(midi: Int, width: CGFloat) -> some View {
        let pitch = try? LickPitch(midi: midi, keyFifths: viewModel.currentFifths, accidental: nil)
        let step = pitch?.step ?? "?"
        let octave = pitch?.octave ?? 0
        let label = step == "C" ? "C\(octave)" : step
        let highlighted = matchesMidi(midi)
        return Button {
            viewModel.enterMidi(midi, isBlack: false)
        } label: {
            Text(label)
                .font(.caption.monospacedDigit())
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
                .padding(.bottom, 6)
                .frame(width: width, height: whiteKeyHeight)
                .background(Color(uiColor: .systemBackground))
                .overlay(RoundedRectangle(cornerRadius: 6).stroke(Color.secondary.opacity(0.35), lineWidth: 1))
        }
        .tint(highlighted ? .accentColor : .secondary)
        .accessibilityLabel("Pitch \(label)")
    }

    private func blackSlot(midi: Int, whiteWidth: CGFloat, blackWidth: CGFloat) -> some View {
        let highlighted = matchesMidi(midi)
        return HStack {
            Spacer(minLength: 0)
            Button {
                viewModel.enterMidi(midi, isBlack: true)
            } label: {
                Color(white: 0.18)
                    .frame(width: blackWidth, height: 34)
                    .clipShape(RoundedRectangle(cornerRadius: 5))
            }
            .tint(highlighted ? .accentColor : .secondary)
            .accessibilityLabel("Black key \(midi)")
        }
        .frame(width: whiteWidth)
    }

    private func emptySlot(width: CGFloat) -> some View {
        Spacer(minLength: 0).frame(width: width)
    }

    // MARK: - Selection helpers

    private var selectedNote: LickEvent? {
        guard let event = viewModel.selectedEvent(), event.kind == .note else { return nil }
        return event
    }

    /// 等音互换是否可用：选中一枚 abs(alter)==1 的黑键音符。自然音 / rest / ±2 置灰。
    private var enharmonicEnabled: Bool {
        guard let pitch = selectedNote?.pitch else { return false }
        return abs(pitch.alter) == 1
    }

    /// 段落双竖线键状态：光标在小节 n 起点（n>0、非曲尾哨兵）→ 目标 n−1 小节末；active 表示该小节末已标记。
    private var doubleBarState: (enabled: Bool, active: Bool) {
        let doc = viewModel.state.document
        let ticks = LickScore.ticksPer44Measure
        let caret = viewModel.state.caretTick
        guard caret >= 0, caret % ticks == 0 else { return (false, false) }
        let n = caret / ticks
        guard n > 0, n < doc.score.measures.count else { return (false, false) }
        let target = doc.score.measures[n - 1]
        return (true, target.endBarType == LickMeasure.barTypeDouble)
    }

    /// 跨八度逐键按 midi 比对：同奏名不同八度不误亮（外审口径2）。
    private func matchesMidi(_ midi: Int) -> Bool {
        guard let pitch = selectedNote?.pitch else { return false }
        return pitch.midi == midi
    }

    private func matchesRest() -> Bool {
        viewModel.selectedEvent()?.kind == .rest
    }

    // MARK: - Duration

    private var durationSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Duration")
                .font(.caption)
                .foregroundStyle(.secondary)
            durationCluster(title: "Basic", durations: basicDurations)
            durationCluster(title: "Dotted", durations: dottedDurations)
            durationCluster(title: "Triplet", durations: tripletDurations)
            durationCluster(title: "Quint", durations: quintupletDurations)
        }
    }

    private func durationCluster(title: String, durations: [LickDuration]) -> some View {
        HStack(alignment: .center, spacing: 5) {
            Text(title)
                .font(.caption2)
                .foregroundStyle(.secondary)
                .frame(width: 48, alignment: .leading)
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 44), spacing: 6)], alignment: .leading, spacing: 6) {
                ForEach(durations.indices, id: \.self) { index in
                    durationButton(durations[index])
                }
            }
        }
    }

    private func durationButton(_ duration: LickDuration) -> some View {
        Button {
            // 仅 Edit 模式且有选中事件才改选中时值；Write 模式残留选中只设录入时值，
            // 与音名直输口径对称（S2.2 §C）。
            if viewModel.entryMode == .edit, viewModel.state.selectedEventID != nil {
                viewModel.dispatch(.setSelectedDuration(duration))
            } else {
                viewModel.dispatch(.selectDuration(duration))
            }
        } label: {
            Text(durationLabel(duration))
                .font(.caption.monospacedDigit())
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .frame(maxWidth: .infinity)
        }
        .buttonStyle(.bordered)
        .controlSize(.small)
        .frame(height: buttonHeight)
        .tint(matchesSelectedDuration(duration) ? .accentColor : .secondary)
        .accessibilityLabel("Duration \(durationLabel(duration))")
    }

    private func selectedEvent(with id: UUID) -> LickEvent? {
        viewModel.state.document.score.measures.lazy
            .flatMap { $0.events }
            .first { $0.id == id }
    }

    /// Edit 模式有选中事件时比对事件自身时长；其余（Write 录入态）比对录入时长 selectedDuration。
    private func matchesSelectedDuration(_ duration: LickDuration) -> Bool {
        if viewModel.entryMode == .edit,
           let selectedID = viewModel.state.selectedEventID,
           let event = selectedEvent(with: selectedID) {
            return event.duration == duration
        }
        return viewModel.state.selectedDuration == duration
    }

    // MARK: - Accidental

    private var accidentalSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Accidental")
                .font(.caption)
                .foregroundStyle(.secondary)
            HStack(spacing: 6) {
                ForEach(accidentals.indices, id: \.self) { index in
                    let item = accidentals[index]
                    accidentalButton(value: item.value, label: item.label)
                }
                Spacer()
            }
        }
    }

    private func accidentalButton(value: LickAccidental?, label: String) -> some View {
        let isPreselected = viewModel.state.pendingAccidental == value
        let echoed = selectedNote?.pitch?.accidental == value
        return Button {
            viewModel.dispatch(.selectAccidental(value))
        } label: {
            Text(label)
                .font(.subheadline.monospacedDigit())
                .frame(maxWidth: .infinity)
        }
        .buttonStyle(.bordered)
        .controlSize(.small)
        .frame(height: buttonHeight)
        .tint(isPreselected ? .accentColor : .secondary)
        .overlay(
            echoed && !isPreselected
            ? RoundedRectangle(cornerRadius: 8)
                .stroke(Color.accentColor, lineWidth: 1.5)
            : nil
        )
        .accessibilityLabel("Accidental \(label)")
    }

    // MARK: - Actions

    private var actionRow: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 56), spacing: 6)], alignment: .leading, spacing: 6) {
            actionButtons
        }
    }

    @ViewBuilder
    private var actionButtons: some View {
        Button {
            viewModel.enterRest()
        } label: {
            Text("Rest").font(.caption.monospacedDigit())
                .frame(maxWidth: .infinity)
        }
        .buttonStyle(.bordered)
        .controlSize(.small)
        .frame(height: buttonHeight)
        .tint(matchesRest() ? .accentColor : .secondary)
        .accessibilityLabel("Rest")

        Button {
            viewModel.dispatch(.toggleTieOnSelected)
        } label: {
            Text("Tie").font(.caption.monospacedDigit())
                .frame(maxWidth: .infinity)
        }
        .buttonStyle(.bordered)
        .controlSize(.small)
        .frame(height: buttonHeight)
        .disabled(selectedNote == nil)
        .tint(selectedNote?.tieForward == true ? .accentColor : .secondary)
        .accessibilityLabel("Tie to next note")

        Button {
            viewModel.dispatch(.toggleEnharmonicOnSelected)
        } label: {
            Text("♯/♭").font(.caption.monospacedDigit())
                .frame(maxWidth: .infinity)
        }
        .buttonStyle(.bordered)
        .controlSize(.small)
        .frame(height: buttonHeight)
        .disabled(!enharmonicEnabled)
        .accessibilityLabel("Enharmonic spelling")

        Button {
            viewModel.dispatch(.toggleDoubleBarAtCaret)
        } label: {
            Text("‖").font(.caption.monospacedDigit())
                .frame(maxWidth: .infinity)
        }
        .buttonStyle(.bordered)
        .controlSize(.small)
        .frame(height: buttonHeight)
        .disabled(!doubleBarState.enabled)
        .tint(doubleBarState.active ? .accentColor : .secondary)
        .accessibilityLabel("Double barline")

        Button {
            viewModel.dispatch(.deleteSelected)
        } label: {
            Text("Del").font(.caption.monospacedDigit())
                .frame(maxWidth: .infinity)
        }
        .buttonStyle(.bordered)
        .controlSize(.small)
        .frame(height: buttonHeight)
        .disabled(viewModel.state.selectedEventID == nil)
        .accessibilityLabel("Delete selected")

        Button {
            viewModel.dispatch(.undo)
        } label: {
            Text("Undo").font(.caption.monospacedDigit())
                .frame(maxWidth: .infinity)
        }
        .buttonStyle(.bordered)
        .controlSize(.small)
        .frame(height: buttonHeight)
        .disabled(!viewModel.state.canUndo)

        Button {
            viewModel.dispatch(.redo)
        } label: {
            Text("Redo").font(.caption.monospacedDigit())
                .frame(maxWidth: .infinity)
        }
        .buttonStyle(.bordered)
        .controlSize(.small)
        .frame(height: buttonHeight)
        .disabled(!viewModel.state.canRedo)

        Button {
            viewModel.dispatch(.addMeasure)
        } label: {
            Text("+ Bar").font(.caption.monospacedDigit())
                .frame(maxWidth: .infinity)
        }
        .buttonStyle(.bordered)
        .controlSize(.small)
        .frame(height: buttonHeight)
        .accessibilityLabel("Add bar")

        Button {
            viewModel.dispatch(.removeLastMeasure)
        } label: {
            Text("- Bar").font(.caption.monospacedDigit())
                .frame(maxWidth: .infinity)
        }
        .buttonStyle(.bordered)
        .controlSize(.small)
        .frame(height: buttonHeight)
        .disabled(viewModel.state.document.measureCount <= 1)
        .accessibilityLabel("Remove bar")
    }

    private func durationLabel(_ duration: LickDuration) -> String {
        let base: String
        switch duration.base {
        case .whole: base = "1"
        case .half: base = "1/2"
        case .quarter: base = "1/4"
        case .eighth: base = "1/8"
        case .sixteenth: base = "1/16"
        case .thirtySecond: base = "1/32"
        }
        // 附点与连音均作后缀，避免连音前缀贴到分母上拼成歧义串。
        let dot = duration.dots == 1 ? "." : ""
        let tuplet: String
        switch duration.tuplet {
        case .none: tuplet = ""
        case .triplet: tuplet = "³"
        case .quintuplet: tuplet = "⁵"
        }
        return "\(base)\(dot)\(tuplet)"
    }
}
