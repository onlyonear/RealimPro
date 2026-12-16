import SwiftUI

/// L1b.1 isolated SwiftUI workbench.
///
/// It is intentionally reachable only through SwiftUI Previews in this batch.
/// Do not add buttons to PadRootView/PhoneRootView until L1b.3.
struct LickEditorWorkbench: View {
    @ObservedObject var viewModel: LickEditorViewModel
    /// 外部注入的回放传输；装配点（PadRoot）传入实现，本视图链路不直引单例。
    let transport: LickPlaybackTransport
    @StateObject private var playback: LickPlaybackController
    /// 由宿主提供时显示 Done，用于关闭 iPad full-screen 编辑器；SwiftUI Preview 为 nil。
    var onDone: (() -> Void)? = nil
    /// 外部注入：Save 校验通过后提交进 Lick Collection。
    var onSaveToCollection: ((LickEditorDocument) -> Void)? = nil
    /// 注入的伴奏风格 rawValue；onChange 跟随热刷新 Controller 持有值。
    let styleRawValue: String
    /// 提交校验失败提示（独立 alert；不复用草稿 IO 的 saveErrorMessage）。
    @State private var submitError: SubmitError? = nil

    private struct SubmitError: Identifiable {
        let id = UUID()
        let message: String
    }


    init(viewModel: LickEditorViewModel,
         transport: LickPlaybackTransport,
         styleRawValue: String = "sty:swing",
         onSaveToCollection: ((LickEditorDocument) -> Void)? = nil,
         onDone: (() -> Void)? = nil,
         initialInstrument: SoloInstrument = .piano) {
        self.viewModel = viewModel
        self.transport = transport
        self.onSaveToCollection = onSaveToCollection
        self.onDone = onDone
        self.styleRawValue = styleRawValue.isEmpty ? "sty:swing" : styleRawValue
        _playback = StateObject(wrappedValue: LickPlaybackController(
            transport: transport,
            styleRawValue: styleRawValue,
            originalInstrument: initialInstrument
        ))
    }
    @Environment(\.scenePhase) private var scenePhase
    @State private var showDrafts = false
    /// 两张呼出卡片互斥开闭。
    @State private var showRootCard = false
    @State private var showQualityCard = false
    /// 调号 Major / Minor 两张呼出卡片互斥开闭。
    @State private var showMajorCard = false
    @State private var showMinorCard = false
    /// 3.3 回前台重发脉冲：scenePhase 回 `.active` 时递增，驱动 WebView 重推一次快照促图层重合成。
    @State private var resendPulse = 0
    /// Composer 点按弹出编辑框；非常驻 TextField，避免模式切换误触。
    @State private var showComposerEditor = false
    /// Title 点按弹出编辑框；同 Composer 口径，非常驻 TextField。
    @State private var showTitleEditor = false
    /// Tempo 点按弹出卡片；浮层内先改本地暂存，关闭一次性提交（R1-A，不刷撤销栈）。
    @State private var showTempoCard = false
    /// 浮层内 BPM 暂存值；瞬态视图值，不回写文档、不进草稿/导出/撤销栈。
    @State private var draftTempo: Int = 120
    /// [MET-1a] 与 Pad 共用同一节拍器单例；Lick 拍号固定 4/4。
    @ObservedObject private var metronome = MetronomeEngine.shared
    /// Save 二选一动作表：存草稿 / 入 Lick Collection。
    @State private var showSaveDialog = false
    /// 乐器选择呼出卡片。
    @State private var showInstrumentCard = false
    /// 待分享的导出 JSON 临时文件 URL；nil 表示未导出。
    @State private var exportDocumentURL: URL? = nil
    /// 系统分享面板开关。
    @State private var showExportSheet = false

    /// 打开期间切风格时由 Host 透传热刷新 Controller 持有值。
    func updateStyle(_ raw: String) {
        playback.updateStyle(raw)
    }

    /// 调号双网格：大调 / 小调各 4×3，数据源对齐 `LickBlankLickSpec` 选择集。
    private var majorKeys: [String] { LickBlankLickSpec.majorChoices }
    private var minorKeys: [String] { LickBlankLickSpec.minorChoices }

    var body: some View {
        #if DEBUG
        let _ = { NSLog("🌐 [Lick DIAG] workbench body enter") }()
        #endif
        NavigationStack {
            GeometryReader { geometry in
                #if DEBUG
                let _ = { NSLog("🌐 [Lick DIAG] viewport size=%.0fx%.0f", geometry.size.width, geometry.size.height) }()
                #endif
                // 方案 A：仅窄屏（嵌套在外层垂直 ScrollView 内）挂掩码；宽屏 HStack 零掩码。
                let narrow = geometry.size.width < 900
                if geometry.size.width >= 900 {
                    HStack(alignment: .top, spacing: 16) {
                        staffPanel(isNested: false)
                        inputPanel
                            .frame(width: 320)
                    }
                    .padding(16)
                } else {
                    ScrollView {
                        VStack(alignment: .leading, spacing: 16) {
                            staffPanel(isNested: narrow)
                            inputPanel
                        }
                        .padding(16)
                    }
                }
            }
            .navigationTitle("Lick Workbench")
            .toolbar {
                if let onDone {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Done", action: onDone)
                    }
                }
                ToolbarItemGroup(placement: .primaryAction) {
                    Button("Drafts") { showDrafts = true }
                    Button("Save") { showSaveDialog = true }
                }
            }
            .sheet(isPresented: $showDrafts) {
                LickDraftListView(viewModel: viewModel)
            }
            .sheet(isPresented: $showExportSheet) {
                if let url = exportDocumentURL {
                    ActivityView(url: url)
                }
            }
            .alert(item: $submitError) { error in
                Alert(title: Text(NSLocalizedString("无法保存", comment: "")),
                      message: Text(error.message),
                      dismissButton: .default(Text("OK")))
            }
            .confirmationDialog("Save Lick", isPresented: $showSaveDialog) {
                Button("Save draft") {
                    viewModel.flush()
                }
                Button("Add to Lick Collection") {
                    guard LickScoreToPlaylistMapper.hasAnyChord(viewModel.document.score) else {
                        submitError = SubmitError(
                            message: NSLocalizedString("请先录入和弦之后再保存", comment: ""))
                        return
                    }
                    viewModel.flush()
                    onSaveToCollection?(viewModel.document)
                }
                Button("Export JSON") {
                    if let url = exportLickDocument(viewModel.document) {
                        exportDocumentURL = url
                        showExportSheet = true
                    }
                }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("Choose how to save this Lick.")
            }
            .onAppear {
                #if DEBUG
                NSLog("🌐 [Lick DIAG] workbench onAppear")
                #endif
                playback.documentProvider = { [weak viewModel] in
                    viewModel?.document
                }
                viewModel.playbackStopHook = { [weak playback] in
                    playback?.stopForEditing()
                }
                playback.attach()
                viewModel.loadDrafts()
                viewModel.syncChordTemporaryFromSelection()
            }
            .onChange(of: styleRawValue) { newValue in
                playback.updateStyle(newValue)
            }
            .onChange(of: showTempoCard) { presented in
                guard !presented else { return }
                // P3：值未变不发空 commit；越界先钳到 40–240，reducer validate 二次兜底。
                if let next = Self.resolveTempoCommit(
                    current: viewModel.document.tempo,
                    draft: draftTempo
                ) {
                    viewModel.dispatch(.setTempo(next))
                }
            }
            .onChange(of: draftTempo) { newValue in
                // [MET-1a] 未播放 free 试听跟随弹层草稿 BPM；播放同步属 MET-1b。
                metronome.update(bpm: newValue)
            }
            .onChange(of: playback.isPlaying) { playing in
                // [MET-1a P1-4] 进入播放即停 free（覆盖所有播放入口/外部回调）。
                if playing { metronome.stop() }
            }
            .onDisappear {
                // [MET-1a P1-5] 显式停拍：只开 free、未启动回听时 playback.stop() 会 guard return，
                // detach() 不保证停节拍器，不能依赖它兜底。
                metronome.stop()
                viewModel.playbackStopHook = nil
                playback.detach()
            }
            .onChange(of: viewModel.state.selectedEventID) { _ in
                viewModel.syncChordTemporaryFromSelection()
            }
            .onChange(of: scenePhase) { phase in
                if phase == .background || phase == .inactive {
                    metronome.stop()
                    viewModel.flush()
                } else if phase == .active {
                    resendPulse += 1
                }
            }
            .lickEditorAlert(
                failure: Binding(
                    get: { viewModel.state.lastError },
                    set: { newValue in
                        if newValue == nil {
                            viewModel.dispatch(.clearError)
                        }
                    }
                )
            )
        }
    }

    private func staffPanel(isNested: Bool) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            metadataForm
            staffView(isNested: isNested)
            NoteColorLegendView()
            guidanceBar
        }
        .padding(14)
        .background(Color(uiColor: .secondarySystemBackground))
        .clipShape(RoundedRectangle(cornerRadius: 14))
    }

    private func staffView(isNested: Bool) -> some View {
        LickNotationWebView(viewModel: viewModel, resendPulse: resendPulse,
                            playingEventID: playback.playingEventID,
                            isNestedInVerticalScroll: isNested)
            .frame(minHeight: 184, maxHeight: .infinity)
            .clipShape(RoundedRectangle(cornerRadius: 12))
    }

    private var metadataForm: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 16) {
                titleButton
                Spacer()
                modePicker
            }

            // 第二行：Composer 留左；调号 + Tempo + 播放/终止合成一组，间距 6 贴右。
            HStack(spacing: 12) {
                composerButton
                Spacer()
                HStack(spacing: 6) {
                    instrumentPickerButton
                    keyPickerButtons
                    tempoButton
                    playbackControls
                }
            }
        }
    }

    /// Title 常态只读展示 + 铅笔入口，点按才弹编辑框；与 Composer 同口径。
    private var titleButton: some View {
        let title = viewModel.document.title
        return Button {
            showTitleEditor = true
        } label: {
            HStack(spacing: 4) {
                Text(title.isEmpty ? "Title" : title)
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(title.isEmpty ? .secondary : .primary)
                Image(systemName: "pencil").font(.caption2).foregroundStyle(.secondary)
            }
        }
        .buttonStyle(.plain)
        .popover(isPresented: $showTitleEditor) {
            VStack(spacing: 12) {
                TextField("Title", text: titleBinding)
                HStack {
                    Spacer()
                    Button("Done") { showTitleEditor = false }
                }
            }
            .padding(16)
            .frame(width: 260)
        }
        .accessibilityLabel("Edit title")
    }

    /// Composer 常态只读展示 + 铅笔入口，点按才弹编辑框；不常驻 TextField 命中区，避免误触。
    private var composerButton: some View {
        let isEmpty = viewModel.document.composer.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        return Button {
            showComposerEditor = true
        } label: {
            HStack(spacing: 4) {
                Text(isEmpty ? "Composer" : viewModel.document.composer)
                    .font(.subheadline)
                    .foregroundStyle(isEmpty ? .secondary : .primary)
                Image(systemName: "pencil").font(.caption2).foregroundStyle(.secondary)
            }
        }
        .buttonStyle(.plain)
        .popover(isPresented: $showComposerEditor) {
            VStack(spacing: 12) {
                TextField("Composer", text: composerBinding)
                    .textInputAutocapitalization(.words)
                    .autocorrectionDisabled(false)
                HStack {
                    Spacer()
                    Button("Done") { showComposerEditor = false }
                }
            }
            .padding(16)
            .frame(width: 260)
        }
        .accessibilityLabel("Edit composer")
    }

    /// Tempo 数字入口：点按弹出现成 Tempo 卡片；浮层内改本地暂存，关闭一次性提交（R1-A）。
    private var tempoButton: some View {
        Button {
            // N2：先同步当前文档值，再开浮层，避免旧初值闪现。
            draftTempo = viewModel.document.tempo
            showTempoCard = true
        } label: {
            Text("\(viewModel.document.tempo)")
                .monospacedDigit()
                .frame(minWidth: 28)
                .overlay(
                    Color.clear.frame(width: 44, height: 44).contentShape(Rectangle())
                )
        }
        .buttonStyle(.plain)
        .popover(isPresented: $showTempoCard) {
            TempoPopoverCard(
                tempo: draftTempoBinding,
                metronomeOn: Binding(
                    get: { metronome.isOn },
                    set: { on in
                        guard on else {
                            metronome.stop()
                            return
                        }
                        // [MET-1a P1-1] 播放/暂停态不允许 free ON，图标靠绑定回弹。
                        guard !playback.isPlaying, !playback.isPaused else { return }
                        metronome.start(bpm: draftTempo, meter: .fourFour)
                    }
                )
            )
            .frame(width: 280, height: 200)
        }
        .accessibilityLabel("Edit tempo")
    }

    /// 浮层内本地暂存 Binding：只写 draftTempo，不直连文档 / 撤销栈（R1-A）。
    private var draftTempoBinding: Binding<Int> {
        Binding(
            get: { draftTempo },
            set: { draftTempo = $0 }
        )
    }

    /// R1-A 提交决策：当前值与暂存值相等返回 nil（不发空 commit）；越界钳到 40–240；
    /// 钳后与当前值仍相等返回 nil；否则返回待提交值。
    static func resolveTempoCommit(current: Int, draft: Int) -> Int? {
        guard draft != current else { return nil }
        let clamped = min(240, max(40, draft))
        guard clamped != current else { return nil }
        return clamped
    }

    /// Write/Edit 分段控件，置于顶部标题行；键盘侧不再重复 Mode 段。
    private var modePicker: some View {
        HStack(spacing: 6) {
            modeButton("Write", .noteInput)
            modeButton("Edit", .edit)
        }
    }

    private func modeButton(_ label: String, _ mode: LickEntryMode) -> some View {
        Button(label) {
            viewModel.setEntryMode(mode)
        }
        .buttonStyle(.bordered)
        .controlSize(.small)
        .font(.caption)
        .tint(viewModel.entryMode == mode ? .accentColor : .secondary)
        .accessibilityLabel("Entry mode \(label)")
    }

    private var guidanceBar: some View {
        let timing = viewModel.timing()
        // beat/bar 步进仅 Write 回看定位可用；note 相邻切换仅 Edit 且有选中事件可用。
        let beatDisabled = viewModel.entryMode == .edit
        let noteDisabled = viewModel.entryMode == .noteInput || viewModel.selectedEvent() == nil
        let measureTicks = LickScore.ticksPer44Measure
        return HStack(spacing: 6) {
            if let timing {
                Text("Bar \(timing.measureIndex + 1)")
                    .font(.headline)
                // 拍号展示 1 起算（第 1 拍 1/4 … 第 4 拍 4/4）；内部 beatIndex 仍 0 起换算。
                Text("\(LickRhythmGuidance.beatIndex(timing) + 1)/4")
                    .font(.subheadline.monospacedDigit())
                    .foregroundStyle(.secondary)
            } else {
                Text("Caret outside score")
                    .foregroundStyle(.red)
            }
            if let errorMessage = viewModel.saveErrorMessage ?? playback.playbackErrorMessage {
                Text(errorMessage)
                    .font(.caption)
                    .foregroundStyle(.red)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
            }
            Spacer()
            Button("-1 bar") {
                viewModel.dispatch(.moveCaret(deltaTicks: -measureTicks))
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
            .font(.caption)
            .disabled(beatDisabled)
            Button("+1 bar") {
                viewModel.dispatch(.moveCaret(deltaTicks: measureTicks))
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
            .font(.caption)
            .disabled(beatDisabled)
            Button("-1 beat") {
                viewModel.dispatch(.moveCaret(deltaTicks: -120))
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
            .font(.caption)
            .disabled(beatDisabled)
            Button("+1 beat") {
                viewModel.dispatch(.moveCaret(deltaTicks: 120))
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
            .font(.caption)
            .disabled(beatDisabled)
            Button("-1 note") {
                viewModel.moveSelectedEvent(delta: -1)
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
            .font(.caption)
            .disabled(noteDisabled)
            Button("+1 note") {
                viewModel.moveSelectedEvent(delta: 1)
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
            .font(.caption)
            .disabled(noteDisabled)
        }
    }

    private var playbackControls: some View {
        HStack(spacing: 6) {
            Button {
                playback.togglePlayPause()
            } label: {
                Image(systemName: playback.isPlaying ? "pause.fill" : "play.fill")
                    .frame(width: 22)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.small)
            .accessibilityLabel(playback.isPlaying ? "Pause Lick" : "Play Lick")

            Button {
                playback.stop()
            } label: {
                Image(systemName: "stop.fill")
                    .frame(width: 22)
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
            .disabled(!playback.isPlaying && !playback.isPaused)
            .accessibilityLabel("Stop Lick Preview")
        }
    }

    /// 和弦录入行：标题 "Chord" + 根音 / 性质 / Apply / Clear，注入键盘栏 Rest 操作行之下。
    /// 四键走 LazyVGrid flexible 四列等分，与 Rest 行、调号弹卡同构，不依赖 HStack 协商。
    private var chordSection: some View {
        HStack(spacing: 6) {
            Text("Chord")
                .font(.caption2)
                .foregroundStyle(.secondary)
                .frame(width: 48, alignment: .leading)
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 56), spacing: 6)], alignment: .leading, spacing: 6) {
                Button {
                    showQualityCard = false
                    showRootCard.toggle()
                } label: {
                    Text(viewModel.chordRoot ?? "Root")
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .font(.caption)
                .frame(height: 32)
                .popover(isPresented: $showRootCard) { rootCard }

                Button {
                    showRootCard = false
                    showQualityCard.toggle()
                } label: {
                    Text(qualityButtonLabel)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .font(.caption)
                .frame(height: 32)
                .popover(isPresented: $showQualityCard) { qualityCard }

                Button { viewModel.applyChord() } label: {
                    Text("Apply")
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.small)
                .font(.caption)
                .frame(height: 32)
                .disabled(!viewModel.canApplyChord)

                Button { viewModel.clearChord() } label: {
                    Text("Clear")
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .font(.caption)
                .frame(height: 32)
            }
        }
    }

    private var qualityButtonLabel: String {
        guard let quality = viewModel.chordQuality else { return "Quality" }
        return LickEditorViewModel.qualityLabel(for: quality)
    }

    private var rootCard: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 56), spacing: 8)], spacing: 8) {
            ForEach(LickEditorViewModel.chordRoots, id: \.self) { root in
                Button {
                    viewModel.selectChordRoot(root)
                    showRootCard = false
                } label: {
                    Text(root)
                        .frame(width: 56, height: 36)
                        .background(viewModel.chordRoot == root ? Color.blue : Color.clear)
                        .foregroundStyle(viewModel.chordRoot == root ? .white : .primary)
                        .clipShape(RoundedRectangle(cornerRadius: 8))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(12)
        .frame(width: 260)
    }

    private var qualityCard: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                qualitySection(title: "Common", options: LickEditorViewModel.commonQualities)
                qualitySection(title: "Extensions", options: LickEditorViewModel.secondaryQualities)
            }
            .padding(12)
        }
        .frame(width: 280, height: 300)
    }

    private func qualitySection(title: String,
                                options: [LickEditorViewModel.QualityOption]) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 64), spacing: 8)], spacing: 8) {
                ForEach(options) { opt in
                    Button {
                        viewModel.selectChordQuality(opt.id)
                        showQualityCard = false
                    } label: {
                        Text(opt.label)
                            .frame(minWidth: 64, minHeight: 34)
                            .background(viewModel.chordQuality == opt.id ? Color.blue : Color.clear)
                            .foregroundStyle(viewModel.chordQuality == opt.id ? .white : .primary)
                            .clipShape(RoundedRectangle(cornerRadius: 8))
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private var inputPanel: some View {
        LickKeypadView(viewModel: viewModel) {
            chordSection
        }
    }

    private var titleBinding: Binding<String> {
        Binding(
            get: { viewModel.document.title },
            set: { viewModel.dispatch(.updateTitle($0)) }
        )
    }

    private var composerBinding: Binding<String> {
        Binding(
            get: { viewModel.document.composer },
            set: { viewModel.dispatch(.updateComposer($0)) }
        )
    }

    private var keyBinding: Binding<String> {
        Binding(
            get: { viewModel.document.keyName },
            set: { viewModel.dispatch(.setKey($0)) }
        )
    }

    /// 当前调号是否落在小调集合内。
    private var isMinorKey: Bool { minorKeys.contains(keyBinding.wrappedValue) }

    /// 乐器选择按钮：当前乐器 icon + 显示名 + 下拉，呼出 7 种乐器网格。
    private var instrumentPickerButton: some View {
        let current = viewModel.document.score.resolvedInstrument
        return Button {
            showInstrumentCard.toggle()
        } label: {
            HStack(spacing: 4) {
                Image(systemName: current.icon)
                Text(current.displayName)
                Image(systemName: "chevron.down").font(.caption)
            }
        }
        .buttonStyle(.bordered)
        .controlSize(.small)
        .font(.caption)
        .popover(isPresented: $showInstrumentCard) { instrumentCard }
        .accessibilityLabel("Instrument \(current.displayName)")
    }

    /// 7 种乐器选择网格（内联重写，对齐向导 Sheet 样式；2 列、280 宽）。
    private var instrumentCard: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 2), spacing: 6) {
            ForEach(SoloInstrument.allCases) { inst in
                Button {
                    viewModel.setInstrument(inst.rawValue)
                    playback.switchToInstrument(inst)
                    showInstrumentCard = false
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: inst.icon)
                        Text(inst.displayName)
                        Spacer()
                        if viewModel.document.score.resolvedInstrument == inst {
                            Image(systemName: "checkmark")
                        }
                    }
                    .frame(minHeight: 34)
                    .padding(.horizontal, 8)
                    .background(viewModel.document.score.resolvedInstrument == inst ? Color.blue : Color.clear)
                    .foregroundStyle(viewModel.document.score.resolvedInstrument == inst ? .white : .primary)
                    .clipShape(RoundedRectangle(cornerRadius: 8))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Instrument \(inst.displayName)")
            }
        }
        .padding(12)
        .frame(width: 280)
    }

    /// Major / Minor 双按钮，互斥呼出 4×3 调号卡片；当前组高亮并带当前键名，别组仅显组名。
    private var keyPickerButtons: some View {
        HStack(spacing: 6) {
            Button {
                showMinorCard = false
                showMajorCard.toggle()
            } label: {
                Text(isMinorKey ? "Major" : "Major · \(keyBinding.wrappedValue)")
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
            .font(.caption)
            .tint(!isMinorKey ? .accentColor : .secondary)
            .popover(isPresented: $showMajorCard) { majorKeyCard }

            Button {
                showMajorCard = false
                showMinorCard.toggle()
            } label: {
                Text(isMinorKey ? "Minor · \(keyBinding.wrappedValue)" : "Minor")
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
            .font(.caption)
            .tint(isMinorKey ? .accentColor : .secondary)
            .popover(isPresented: $showMinorCard) { minorKeyCard }
        }
    }

    private var majorKeyCard: some View {
        keyCard(keys: majorKeys) { key in
            keyBinding.wrappedValue = key
            showMajorCard = false
        }
    }

    private var minorKeyCard: some View {
        keyCard(keys: minorKeys) { key in
            keyBinding.wrappedValue = key
            showMinorCard = false
        }
    }

    private func keyCard(keys: [String], select: @escaping (String) -> Void) -> some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 4), spacing: 6) {
            ForEach(keys, id: \.self) { key in
                Button {
                    select(key)
                } label: {
                    Text(key)
                        .frame(minWidth: 56, minHeight: 34)
                        .background(keyBinding.wrappedValue == key ? Color.blue : Color.clear)
                        .foregroundStyle(keyBinding.wrappedValue == key ? .white : .primary)
                        .clipShape(RoundedRectangle(cornerRadius: 8))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Key \(key)")
            }
        }
        .padding(12)
        .frame(width: 260)
    }
}

struct LickEditorWorkbench_Previews: PreviewProvider {
    static var previews: some View {
        let store = LickDraftStore(
            directory: FileManager.default.temporaryDirectory.appendingPathComponent(
                "lick-preview-drafts-\(UUID().uuidString)",
                isDirectory: true
            )
        )
        return LickEditorWorkbench(
            viewModel: LickEditorViewModel(store: store),
            transport: PreviewTransport()
        )
        .previewInterfaceOrientation(.landscapeLeft)
        .previewDevice("iPad Pro (13-inch)")
    }
}

/// 仅 SwiftUI 画布预览使用的空传输桩；空实现不触发真实音频与回调。
/// 生产装配由 PadRoot 注入 `JazzMidiPlayer.shared`，不经由此桩。
private final class PreviewTransport: LickPlaybackTransport {
    var onNotePlay: ((String) -> Void)?
    var onExternalPlaybackChange: ((Bool, Bool) -> Void)?

    func playWithAccompaniment(solo: [GeneratedMeasure],
                               bpm: Double,
                               style: String,
                               startMeasure: Int,
                               externalAnchorNs: UInt64?) {}
    func pause() {}
    func resume() {}
    func stop() {}
    func switchInstrument(_ instrument: SoloInstrument) {}
}

/// 把 LickEditorDocument 编码为临时目录下的 JSON 文件（导出迁移用，不进持久化目录）。
private func exportLickDocument(_ document: LickEditorDocument) -> URL? {
    guard let data = try? JSONEncoder().encode(document) else { return nil }
    let safe = document.title
        .replacingOccurrences(of: "/", with: "_")
        .replacingOccurrences(of: ":", with: "_")
        .trimmingCharacters(in: .whitespacesAndNewlines)
    let name = safe.isEmpty ? "lick" : safe
    let url = FileManager.default.temporaryDirectory.appendingPathComponent("\(name)-lick.json")
    do {
        try data.write(to: url, options: .atomic)
        return url
    } catch {
        return nil
    }
}

/// 系统分享面板桥接（仅承载文件分享，不做业务逻辑）。
private struct ActivityView: UIViewControllerRepresentable {
    let url: URL

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: [url], applicationActivities: nil)
    }

    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}
