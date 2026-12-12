import Combine
import Foundation

/// 录入交互模式（交互临时态，不进 document、不入 undo 栈）。
///
/// - noteInput: 写音态。只选位置、出音；不选中既有事件、不拖拽改音高。
/// - edit:      编辑态。点选既有事件并改音高/时值/互换 rest；点空白退出选择。
enum LickEntryMode: String, Codable {
    case noteInput
    case edit
}

/// 当前文档来源：草稿/新建，或 Collection 条目回编。
enum LickDocumentSource {
    case draft
    case collection
}

/// 自动保存调度抽象。测试可注入手动调度，不依赖真实时钟。
protocol LickAutosaveScheduling: AnyObject {
    func schedule(delay: TimeInterval, work: @escaping () -> Void)
    func cancel()
}

/// 主线程 debounce 调度；iOS 16 可用，不使用 iOS 17 scheduler API。
final class LickDebouncedAutosaveScheduler: LickAutosaveScheduling {
    private var workItem: DispatchWorkItem?
    private let queue: DispatchQueue

    init(queue: DispatchQueue = .main) {
        self.queue = queue
    }

    func schedule(delay: TimeInterval, work: @escaping () -> Void) {
        cancel()
        let item = DispatchWorkItem(block: work)
        workItem = item
        queue.asyncAfter(deadline: .now() + delay, execute: item)
    }

    func cancel() {
        workItem?.cancel()
        workItem = nil
    }
}

/// 节奏剩余量与休止可分解性的纯函数，供 Keypad/Workbench 提前引导。
enum LickRhythmGuidance {
    static let measureTicks = LickScore.ticksPer44Measure
    /// 4/4 四分拍格 ticks（PPQ=120）；beats 展示换算基准，不改内部 tick 存储。
    static var ticksPerBeat: Int { LickScore.ticksPerQuarter }

    struct Timing: Equatable {
        var measureIndex: Int
        var caretOffset: Int
        var remainingTicks: Int
        var isAtFinalMeasureEnd: Bool
    }

    /// 当前已走到第几拍（floor，0…3）；纯展示派生，不回写 document。
    /// 曲尾哨兵 offset=满小节 480 钳到最后一拍（360），避免拍号显示成第 5 拍（5/4）。
    static func beatIndex(_ timing: Timing) -> Int {
        let maxOffset = measureTicks - ticksPerBeat
        let clamped = max(0, min(timing.caretOffset, maxOffset))
        return clamped / ticksPerBeat
    }

    /// 剩余整拍（ceil）；小节终点 remainingTicks=0 时返回 0。纯展示派生。
    static func beatsLeft(_ timing: Timing) -> Int {
        guard timing.remainingTicks > 0 else { return 0 }
        return Int((Double(timing.remainingTicks) / Double(ticksPerBeat)).rounded(.up))
    }

    /// 与 reducer 的小节归属规则一致：小节终点且存在下一小节时归入下一小节起点。
    static func timing(document: LickEditorDocument, caretTick: Int) -> Timing? {
        let count = document.measureCount
        guard count > 0, caretTick >= 0, caretTick <= count * measureTicks else { return nil }

        if caretTick % measureTicks == 0 {
            let index = caretTick / measureTicks
            if index < count {
                return Timing(
                    measureIndex: index,
                    caretOffset: 0,
                    remainingTicks: measureTicks,
                    isAtFinalMeasureEnd: false
                )
            }
            return Timing(
                measureIndex: count - 1,
                caretOffset: measureTicks,
                remainingTicks: 0,
                isAtFinalMeasureEnd: true
            )
        }

        let index = caretTick / measureTicks
        guard index < count else { return nil }
        let offset = caretTick - index * measureTicks
        return Timing(
            measureIndex: index,
            caretOffset: offset,
            remainingTicks: measureTicks - offset,
            isAtFinalMeasureEnd: false
        )
    }

    /// Writer 当前支持的休止硬币集合；与 LickMusicXMLWriter.decomposeGap 对齐。
    /// L0 Writer 冻结，因此这里只读复制时值表用于 UI 预判；不改变导出行为。
    static func isExactlyFillable(gapTicks: Int) -> Bool {
        guard gapTicks >= 0 else { return false }
        if gapTicks == 0 { return true }
        guard gapTicks <= measureTicks else { return false }

        let coins = [480, 360, 240, 180, 160, 120, 90, 80, 60, 45, 40, 30, 20, 15]
        var reachable = Array(repeating: false, count: gapTicks + 1)
        reachable[0] = true

        for value in 1...gapTicks {
            for coin in coins where coin <= value {
                if reachable[value - coin] {
                    reachable[value] = true
                    break
                }
            }
        }
        return reachable[gapTicks]
    }

    /// 当前小节最后一个事件之后到小节终点的空隙；无事件时从小节起点计算。
    static func trailingGapTicks(document: LickEditorDocument, measureIndex: Int) -> Int? {
        guard document.score.measures.indices.contains(measureIndex) else { return nil }
        let measure = document.score.measures[measureIndex]
        let measureStart = measureIndex * measureTicks
        guard let lastEvent = measure.events.max(by: { $0.startTick < $1.startTick }) else {
            return measureTicks
        }
        guard let endTick = try? lastEvent.endTick() else { return nil }
        return max(0, measureStart + measureTicks - endTick)
    }

    /// 选中已有事件时，状态行跟随该事件所在小节：小节号/位置取事件起点，剩余 tick 取该小节尾空隙。
    /// 未选中（selectedID 为 nil 或事件已不存在）返回 nil，由调用方回退录入光标 timing。
    static func timingForSelectedEvent(document: LickEditorDocument, selectedID: UUID?) -> Timing? {
        guard let selectedID else { return nil }
        let count = document.measureCount
        guard count > 0 else { return nil }
        for (measureIndex, measure) in document.score.measures.enumerated() {
            guard let event = measure.events.first(where: { $0.id == selectedID }) else { continue }
            let measureStart = measureIndex * measureTicks
            let offset = event.startTick - measureStart
            let trailing = trailingGapTicks(document: document, measureIndex: measureIndex) ?? measureTicks
            return Timing(
                measureIndex: measureIndex,
                caretOffset: offset,
                remainingTicks: trailing,
                isAtFinalMeasureEnd: measureIndex == count - 1 && trailing == 0
            )
        }
        return nil
    }
}

@MainActor
final class LickEditorViewModel: ObservableObject {
    @Published var state: LickEditorState
    /// 交互模式临时态：不进 document、不入 undo 栈，仅驱动 Keypad 按钮态与谱面手势分流。
    @Published var entryMode: LickEntryMode = .noteInput
    /// 音名条直输的基准八度（交互临时态）；可选 2…6，落音时再过音域 45–91 校验。
    @Published var entryOctave: Int = 4
    @Published var drafts: [LickEditorDocument] = []
    @Published var draftFailures: [LickDraftLoadFailure] = []
    @Published var draftStoreErrorMessage: String?
    @Published var lastSavedAt: Date?
    @Published var saveErrorMessage: String?

    /// 当前文档来源：草稿/新建为 draft，Collection 回编为 collection。
    /// 清空草稿时据此决定是否保留内存文档（C4 分支）。
    private(set) var editingCollectionEntry: Bool = false

    let store: LickDraftStore
    private let scheduler: LickAutosaveScheduling
    private let autosaveDelay: TimeInterval

    /// B2：由 Workbench 注入，在任何 reducer 动作前停止旧快照回听。
    /// 用闭包而不是直接持有播放器，保持 ViewModel 可在 /tmp 探针中脱离音频单例测试。
    var playbackStopHook: (() -> Void)?

    init(
        store: LickDraftStore? = nil,
        document: LickEditorDocument? = nil,
        scheduler: LickAutosaveScheduling? = nil,
        autosaveDelay: TimeInterval = 0.6
    ) {
        let resolvedStore = store ?? LickDraftStore()
        let resolvedDocument = document ?? LickEditorDocument()
        let resolvedScheduler = scheduler ?? LickDebouncedAutosaveScheduler()
        self.store = resolvedStore
        self.state = LickEditorState(document: resolvedDocument)
        self.scheduler = resolvedScheduler
        self.autosaveDelay = autosaveDelay
    }

    var document: LickEditorDocument { state.document }
    var lastFailure: LickEditorFailure? { state.lastError }

    /// 旁路设置乐器：白名单守卫，直写文档乐器 + 刷 updatedAt + 自动保存。
    /// 不 dispatch Reducer、不进撤销栈（对齐 updateComposer 瞬态口径，C1）。
    func setInstrument(_ raw: String) {
        guard SoloInstrument(rawValue: raw) != nil else { return }
        state.document.instrument = raw
        state.document.updatedAt = LickEditorDocument.roundedDate()
        scheduleAutosave()
    }

    /// 切换录入/选择模式；纯交互态，不写文档、不进撤销栈。
    /// 切回 Write（noteInput）时一并退出选中：Write 态不持有既有事件选中，
    /// 避免残留 selectedEventID 让谱面高亮钉在旧事件上、跳过 caret 标尺分支。
    func setEntryMode(_ mode: LickEntryMode) {
        entryMode = mode
        if mode == .noteInput {
            dispatch(.selectEvent(nil))
        }
    }

    /// 把录入光标定位到指定拍点并退出选中；纯定位、不插音，不进撤销栈（同 selectEvent 口径）。
    func locateCaret(_ tick: Int) {
        dispatch(.locateCaret(tick))
    }

    /// Edit 态 Continue（过渡兼容）：选中全曲时间序的下一个事件并保持选中；不改事件本身，不进撤销栈。
    func continueAfterSelected() {
        dispatch(.continueAfterSelected)
    }

    /// S2.6.7 相邻事件前后双向切换：delta=+1 下一个（原 Continue），delta=-1 上一个；note/rest 均算。
    func moveSelectedEvent(delta: Int) {
        dispatch(.selectAdjacentEvent(delta: delta))
    }

    /// 退出选中（不挪光标）。
    func deselect() {
        dispatch(.selectEvent(nil))
    }

    /// 谱面/调试列表点选既有事件：仅 Edit 态生效；Write 态不选中任何既有事件（第二层兜底守卫）。
    func selectEvent(_ id: UUID?) {
        if entryMode == .noteInput, id != nil { return }
        dispatch(.selectEvent(id))
    }

    /// 拖拽改既有事件音高：仅 Edit 态生效；Write 态不建立改音高链路。
    func applyDragPitch(eventID: UUID, midi: Int) {
        guard entryMode == .edit else { return }
        dispatch(.selectEvent(eventID))
        dispatch(.replaceSelectedPitch(midi: midi))
    }

    /// 当前选中事件（无选中或事件已不存在返回 nil）。
    func selectedEvent() -> LickEvent? {
        guard let id = state.selectedEventID else { return nil }
        return document.score.measures.lazy
            .flatMap { $0.events }
            .first { $0.id == id }
    }

    /// 音名条直输的自然音名。
    static let pitchNames = ["C", "D", "E", "F", "G", "A", "B"]

    // MARK: - 和弦点选临时态（不落盘、不入 undo 栈）

    /// 根音板固定降号等音表（3×4），不随调号动态切升/降拼写。
    static let chordRoots = ["C", "Db", "D", "Eb", "E", "F", "Gb", "G", "Ab", "A", "Bb", "B"]

    /// 性质卡片条目：`id` 为拼到根音后的后缀（Major 为空后缀），`label` 为卡片显示文本。
    struct QualityOption: Identifiable, Equatable {
        let id: String
        let label: String
    }

    /// 常用性质组（置顶）。
    static let commonQualities: [QualityOption] = [
        QualityOption(id: "", label: "Major"),
        QualityOption(id: "m", label: "minor"),
        QualityOption(id: "7", label: "7"),
        QualityOption(id: "maj7", label: "maj7"),
        QualityOption(id: "m7", label: "m7"),
        QualityOption(id: "m7b5", label: "m7b5"),
        QualityOption(id: "dim", label: "dim"),
        QualityOption(id: "dim7", label: "dim7"),
        QualityOption(id: "sus4", label: "sus4"),
        QualityOption(id: "sus2", label: "sus2"),
        QualityOption(id: "6", label: "6"),
        QualityOption(id: "m6", label: "m6"),
        QualityOption(id: "9", label: "9"),
        QualityOption(id: "maj9", label: "maj9"),
        QualityOption(id: "m9", label: "m9")
    ]

    /// 次级扩展/变色组（置下，分区滚动）。
    static let secondaryQualities: [QualityOption] = [
        QualityOption(id: "13", label: "13"),
        QualityOption(id: "7b9", label: "7b9"),
        QualityOption(id: "7#5", label: "7#5"),
        QualityOption(id: "7#9", label: "7#9"),
        QualityOption(id: "7b13", label: "7b13"),
        QualityOption(id: "7#11", label: "7#11"),
        QualityOption(id: "13b9", label: "13b9"),
        QualityOption(id: "m7#5", label: "m7#5"),
        QualityOption(id: "m9b5", label: "m9b5"),
        QualityOption(id: "69", label: "69")
    ]

    /// 当前选中根音（交互临时态）。
    @Published var chordRoot: String?
    /// 当前选中性质后缀（交互临时态；Major 为空后缀）。
    @Published var chordQuality: String?

    /// 根音+性质齐备后拼出的整枚待 Apply 符号；未齐备为 nil。
    var chordPreviewSymbol: String? {
        guard let root = chordRoot, let quality = chordQuality else { return nil }
        return root + quality
    }

    var canApplyChord: Bool { chordPreviewSymbol != nil }

    func selectChordRoot(_ root: String?) {
        chordRoot = root
    }

    func selectChordQuality(_ suffix: String?) {
        chordQuality = suffix
    }

    /// Apply：齐备才上谱，走双轨落点；成功后保留根音/性质临时态便于连续挂同性质和弦。
    func applyChord() {
        guard let symbol = chordPreviewSymbol else { return }
        dispatch(.setChordAtCaret(symbol))
    }

    /// Clear：清当前拍点和弦，并重置根音/性质临时态。
    func clearChord() {
        dispatch(.clearChordAtCaret)
        chordRoot = nil
        chordQuality = nil
    }

    /// Edit 选中事件或光标落点已有和弦时，把整枚符号拆回根音/性质临时态回填窄条。
    func syncChordTemporaryFromSelection() {
        guard let symbol = existingChordSymbolAtTarget() else {
            chordRoot = nil
            chordQuality = nil
            return
        }
        let split = Self.splitChordSymbol(symbol)
        chordRoot = split?.root
        chordQuality = split?.suffix
    }

    /// 当前落点（选中事件优先，否则光标拍点）现有和弦符号；无则 nil。
    private func existingChordSymbolAtTarget() -> String? {
        let tick: Int
        if let event = selectedEvent() {
            tick = event.startTick
        } else {
            tick = state.caretTick
        }
        for measure in document.score.measures {
            if let chord = measure.chords.first(where: { $0.startTick == tick }) {
                return chord.symbol
            }
        }
        return nil
    }

    /// 拆分和弦符号为根音片段与性质后缀；根音为自然音字母，可选 #/b 变音。
    static func splitChordSymbol(_ symbol: String) -> (root: String, suffix: String)? {
        let chars = Array(symbol)
        guard let first = chars.first, "CDEFGAB".contains(first) else { return nil }
        var rootLen = 1
        if chars.count > 1, chars[1] == "#" || chars[1] == "b" { rootLen = 2 }
        let root = String(chars[0..<rootLen])
        let suffix = String(chars[rootLen...])
        return (root, suffix)
    }

    /// 后缀反查卡片显示文本；空后缀为 Major，未入板后缀原样回显。
    static func qualityLabel(for suffix: String) -> String {
        if suffix.isEmpty { return "Major" }
        return (commonQualities + secondaryQualities).first { $0.id == suffix }?.label ?? suffix
    }

    /// 基准八度可选范围 2…6（对齐实用录入域 A2–G6，MIDI 45–91）。八度 3–5 全键合法；
    /// 八度 2 仅 A2=45 / A♯2=46 / B2=47 合法，C2…G♯2 越界；八度 6 合法 C6=84…G6=91，G♯6=92 起越界；
    /// 落音仍走 LickPitch 音域校验，越界键在界面置灰禁用。
    static let entryOctaveChoices = [2, 3, 4, 5, 6]
    private static let allowedEntryOctaves = 2...6

    /// 降号调（F/Bb/Eb）走降号拼写；其余走升号拼写，与 LickPitch/geometry spellMidi 对齐。
    var isFlatKey: Bool {
        (try? document.score.keyFifths()) ?? 0 < 0
    }

    /// 当前调号升降级（Fifths），供键盘标签构造；缺省 0（C 调）。
    var currentFifths: Int {
        (try? document.score.keyFifths()) ?? 0
    }

    /// 黑键定义：以升号 step/alter 存储，双标签随调号切换显示。
    struct BlackKey: Identifiable, Equatable {
        let id: Int
        let sharpLabel: String
        let flatLabel: String
        let step: String
        let alter: Int
    }

    static let blackKeys: [BlackKey] = [
        BlackKey(id: 1, sharpLabel: "C♯", flatLabel: "D♭", step: "C", alter: 1),
        BlackKey(id: 3, sharpLabel: "D♯", flatLabel: "E♭", step: "D", alter: 1),
        BlackKey(id: 6, sharpLabel: "F♯", flatLabel: "G♭", step: "F", alter: 1),
        BlackKey(id: 8, sharpLabel: "G♯", flatLabel: "A♭", step: "G", alter: 1),
        BlackKey(id: 10, sharpLabel: "A♯", flatLabel: "B♭", step: "A", alter: 1)
    ]

    var canDecrementOctave: Bool { Self.allowedEntryOctaves.contains(entryOctave - 1) }
    var canIncrementOctave: Bool { Self.allowedEntryOctaves.contains(entryOctave + 1) }

    /// 自然音名 + 当前预选临时号 + 基准八度 → MIDI；走 LickPitch 构造与音域校验。
    /// 越界或非法拼写返回 nil，由调用方不发动作（reducer 仍兜底拒绝）。
    func midiForPitchName(_ step: String) -> Int? {
        let accidental = state.pendingAccidental
        let alter = accidental?.alter ?? 0
        do {
            let pitch = try LickPitch(
                step: step,
                alter: alter,
                octave: entryOctave,
                accidental: accidental
            )
            return pitch.midi
        } catch {
            return nil
        }
    }

    /// 黑键直输：显式 step + alter，不经 pendingAccidental 叠加；拼写/音域走 LickPitch 校验。
    func midiForBlackKey(step: String, alter: Int) -> Int? {
        do {
            let pitch = try LickPitch(
                step: step,
                alter: alter,
                octave: entryOctave,
                accidental: nil
            )
            return pitch.midi
        } catch {
            return nil
        }
    }

    /// 音名条落音：有选中事件改写（rest 转 note / note 改音高）；无选中按当前光标插入。
    func enterPitchName(_ step: String) {
        guard let midi = midiForPitchName(step) else { return }
        // Write 录入：只派发插入，不碰既有事件。
        if entryMode == .noteInput {
            dispatch(.insertNote(midi: midi))
            return
        }
        // Edit 修改：有选中才改；无选中不动作（不再补录）。
        guard let event = selectedEvent() else { return }
        if event.kind == .rest {
            dispatch(.convertSelectedToNote(midi: midi))
        } else {
            dispatch(.replaceSelectedPitch(midi: midi))
        }
    }

    /// 黑键落音：Write 按光标插入；Edit 有选中转 note，无选中不动作。
    func enterBlackKey(step: String, alter: Int) {
        guard let midi = midiForBlackKey(step: step, alter: alter) else { return }
        if entryMode == .noteInput {
            dispatch(.insertBlackKey(midi: midi))
            return
        }
        guard selectedEvent() != nil else { return }
        dispatch(.convertSelectedToNote(midi: midi))
    }

    /// 横滚条按 midi 落音：复用现有 Reducer 动作，不新增状态机 case。
    /// 分派口径（外审核准）：
    /// - Write：白键 insertNote（叠预选临时号），黑键 insertBlackKey（拼写跟随调号，不叠预选）。
    /// - Edit：无选中不动作；黑键选中即 convertSelectedToNote；白键 rest→convert、note→replace，
    ///   绝不把 rest 送进 replaceSelectedPitch（会抛 restCannotReplacePitch）。
    func enterMidi(_ midi: Int, isBlack: Bool) {
        guard LickPitch.supportedMIDIRange.contains(midi) else { return }
        if entryMode == .noteInput {
            dispatch(isBlack ? .insertBlackKey(midi: midi) : .insertNote(midi: midi))
            return
        }
        guard let event = selectedEvent() else { return }
        if isBlack || event.kind == .rest {
            dispatch(.convertSelectedToNote(midi: midi))
        } else {
            dispatch(.replaceSelectedPitch(midi: midi))
        }
    }

    /// MIDI 音高是否黑键（pitchClass ∈ {1,3,6,8,10}）。
    static func isBlackMidi(_ midi: Int) -> Bool {
        [1, 3, 6, 8, 10].contains(midi % 12)
    }

    /// Rest 入口：Write 按光标物化 rest；Edit 选中 note 转 rest，选中 rest 空操作；无选中不动作。
    func enterRest() {
        if entryMode == .noteInput {
            dispatch(.materializeRest)
            return
        }
        guard let event = selectedEvent() else { return }
        if event.kind == .note {
            dispatch(.convertSelectedToRest)
        }
        // 选中 rest：空操作，不重复物化、不报错。
    }

    /// 八度步进；越出合法基准八度则钳制，不静默升降八度。
    func stepOctave(_ delta: Int) {
        let next = entryOctave + delta
        if Self.allowedEntryOctaves.contains(next) {
            entryOctave = next
        }
    }

    func timing() -> LickRhythmGuidance.Timing? {
        if let selected = LickRhythmGuidance.timingForSelectedEvent(document: document, selectedID: state.selectedEventID) {
            return selected
        }
        return LickRhythmGuidance.timing(document: document, caretTick: state.caretTick)
    }

    func pitchLabel(_ midi: Int) -> String {
        let fifths = (try? document.score.keyFifths()) ?? 0
        guard let pitch = try? LickPitch(
            midi: midi,
            keyFifths: fifths,
            accidental: state.pendingAccidental
        ) else {
            return "\(midi)"
        }
        let accidental = pitch.accidental?.symbol ?? ""
        return "\(pitch.step)\(accidental)\(pitch.octave)"
    }

    func dispatch(_ action: LickEditorAction) {
        // 第一版不做播放中热更新：任何编辑/选择动作都先停止旧快照，暂停态也不允许续播旧内容。
        playbackStopHook?()

        let before = state.document
        state = LickEditorReducer.reduce(state, action)

        if state.document != before {
            scheduleAutosave()
        }
    }

    func scheduleAutosave() {
        scheduler.schedule(delay: autosaveDelay) { [weak self] in
            Task { @MainActor in
                self?.saveNow()
            }
        }
    }

    /// 进入后台或测试需要立即落盘时调用。
    func flush() {
        scheduler.cancel()
        saveNow()
    }

    @discardableResult
    func saveNow() -> Bool {
        do {
            try store.save(state.document)
            lastSavedAt = LickEditorDocument.roundedDate()
            saveErrorMessage = nil
            loadDrafts()
            return true
        } catch {
            saveErrorMessage = "Draft could not be saved."
            return false
        }
    }

    func loadDrafts() {
        do {
            let library = try store.loadAll()
            drafts = library.documents
            draftFailures = library.failures
            draftStoreErrorMessage = nil
        } catch {
            draftStoreErrorMessage = "The draft folder could not be read."
        }
    }

    func open(_ document: LickEditorDocument, source: LickDocumentSource = .draft) {
        scheduler.cancel()
        state = LickEditorState(document: document)
        entryMode = .noteInput
        entryOctave = 4
        chordRoot = nil
        chordQuality = nil
        saveErrorMessage = nil
        editingCollectionEntry = (source == .collection)
    }

    /// 向导创建空白草稿：重置编辑/撤销状态，并立即落盘一次。
    /// 与仅重置内存状态的 `newDraft()` 不同，即使用户未输入任何音符，
    /// 草稿身份和创建时间也已经稳定，可从草稿列表恢复或删除。
    @discardableResult
    func createBlank(spec: LickBlankLickSpec) throws -> Bool {
        scheduler.cancel()
        let document = try spec.makeDocument()
        state = LickEditorState(document: document)
        entryMode = .noteInput
        entryOctave = 4
        chordRoot = nil
        chordQuality = nil
        saveErrorMessage = nil
        lastSavedAt = nil
        editingCollectionEntry = false
        return saveNow()
    }

    func newDraft() {
        scheduler.cancel()
        state = LickEditorState()
        entryMode = .noteInput
        entryOctave = 4
        chordRoot = nil
        chordQuality = nil
        saveErrorMessage = nil
        editingCollectionEntry = false
    }

    func deleteDraft(id: UUID) {
        do {
            try store.delete(id: id)
            loadDrafts()
        } catch {
            draftStoreErrorMessage = "The draft could not be deleted."
        }
    }

    /// 清空全部草稿。Collection 回编条目保留内存文档；草稿/新建来源重置空白（C4）。
    func clearDrafts() {
        let fromCollection = editingCollectionEntry
        do {
            try store.deleteAll()
            loadDrafts()
            draftStoreErrorMessage = nil
        } catch {
            draftStoreErrorMessage = "The drafts could not be cleared."
            return
        }
        if !fromCollection {
            newDraft()
        }
    }
}

private extension LickAccidental {
    var symbol: String {
        switch self {
        case .doubleFlat: return "𝄫"
        case .flat: return "♭"
        case .natural: return "♮"
        case .sharp: return "♯"
        case .doubleSharp: return "𝄪"
        }
    }
}
