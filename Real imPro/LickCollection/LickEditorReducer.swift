import Foundation

/// Lick 编辑器动作。L1a 不包含触摸坐标换算；L1b 的 WKWebView 只负责把点按/拖动翻译成这些动作。
enum LickEditorAction: Equatable {
    case updateTitle(String)
    case updateComposer(String)
    case setTempo(Int)
    case setKey(String)

    case selectDuration(LickDuration)
    case selectAccidental(LickAccidental?)

    case setCaret(Int)
    case locateCaret(Int)
    case continueAfterSelected
    // S2.6.7 相邻事件前后双向切换：delta=+1 原 Continue（下一个），delta=-1 上一个。
    case selectAdjacentEvent(delta: Int)
    case moveCaret(deltaTicks: Int)
    case advanceRest
    // 物化一个真实 rest（时长取 selectedDuration，落点取 caretTick）；与纯跳光标的 advanceRest 拆分。
    case materializeRest

    case insertNote(midi: Int)
    case insertBlackKey(midi: Int)
    case selectEvent(UUID?)
    case deleteSelected
    case replaceSelectedPitch(midi: Int)
    case setSelectedDuration(LickDuration)
    // 选中事件类型互换：rest ↔ note。保留 id/startTick/duration，仅切 kind 与 pitch。
    case convertSelectedToNote(midi: Int)
    case convertSelectedToRest

    case setChordForSelected(String)
    case clearChordForSelected
    // S2.5 锚点双轨：有选中跟选中事件，无选中跟光标 caret 拍点；空拍可挂和弦。
    case setChordAtCaret(String)
    case clearChordAtCaret

    case addMeasure
    case removeLastMeasure
    case toggleTieOnSelected
    case toggleEnharmonicOnSelected
    case toggleDoubleBarAtCaret
    case undo
    case redo
    case clearError
}

/// 编辑器运行时状态。Swift reducer 是唯一数据源；JS/Preview 都不保存最终乐谱状态。
struct LickEditorState: Equatable {
    var document: LickEditorDocument
    var selectedDuration: LickDuration
    var pendingAccidental: LickAccidental?
    var past: [LickEditorDocument]
    var future: [LickEditorDocument]
    var lastError: LickEditorFailure?

    init(document: LickEditorDocument = LickEditorDocument(),
         selectedDuration: LickDuration = LickDuration(base: .quarter),
         pendingAccidental: LickAccidental? = nil,
         past: [LickEditorDocument] = [],
         future: [LickEditorDocument] = [],
         lastError: LickEditorFailure? = nil) {
        self.document = document
        self.selectedDuration = selectedDuration
        self.pendingAccidental = pendingAccidental
        self.past = past
        self.future = future
        self.lastError = lastError
    }

    var canUndo: Bool { !past.isEmpty }
    var canRedo: Bool { !future.isEmpty }
    var selectedEventID: UUID? { document.selectedEventID }
    var caretTick: Int { document.caretTick }
}

enum LickEditorError: Error, Equatable {
    case noSelection
    case measureFull(index: Int)
    case caretOutside(tick: Int)
    case intervalOverlap(measure: Int, tick: Int)
    case keyChangeWithNotesUnsupported
    case chordRequiresSelectedNote
    case unresolvedChord(String)
    case cannotMoveCaretBeforeStart
    case restCannotReplacePitch
    case restCannotTie

    var code: String {
        switch self {
        case .noSelection:
            return "editor.no_selection"
        case .measureFull:
            return "editor.measure_full"
        case .caretOutside:
            return "editor.caret_outside"
        case .intervalOverlap:
            return "editor.interval_overlap"
        case .keyChangeWithNotesUnsupported:
            return "editor.key_change_with_notes_unsupported"
        case .chordRequiresSelectedNote:
            return "editor.chord_requires_selection"
        case .unresolvedChord:
            return "editor.unresolved_chord"
        case .cannotMoveCaretBeforeStart:
            return "editor.caret_before_start"
        case .restCannotReplacePitch:
            return "editor.rest_cannot_replace_pitch"
        case .restCannotTie:
            return "editor.rest_cannot_tie"
        }
    }

    /// English developer fallback. UI should localize `code`, not display this directly.
    var debugMessage: String {
        switch self {
        case .noSelection:
            return "Select a note first."
        case .measureFull(let index):
            return "Measure \(index + 1) is full. Add a measure or choose a shorter duration."
        case .caretOutside(let tick):
            return "Caret tick \(tick) is outside the score."
        case .intervalOverlap(let measure, let tick):
            return "Duration overlaps an existing note in measure \(measure + 1) at tick \(tick)."
        case .keyChangeWithNotesUnsupported:
            return "Changing key with existing notes is not supported until respelling/transposition is implemented."
        case .chordRequiresSelectedNote:
            return "Select a note before setting a chord."
        case .unresolvedChord(let symbol):
            return "Chord could not be resolved by the built-in chord library: \(symbol)"
        case .cannotMoveCaretBeforeStart:
            return "Caret cannot move before the start of the score."
        case .restCannotReplacePitch:
            return "A rest cannot take a pitch."
        case .restCannotTie:
            return "A rest cannot be tied."
        }
    }
}

enum LickEditorReducer {
    static let maxHistoryCount = 100

    static func reduce(_ state: LickEditorState, _ action: LickEditorAction) -> LickEditorState {
        var next = state

        switch action {
        case .updateTitle(let title):
            next.document.title = title
            next.document.updatedAt = LickEditorDocument.roundedDate()

        case .updateComposer(let composer):
            // 纯元信息视图层写，对齐 updateTitle：不进撤销栈、不在 live binding 实时规范化。
            // 空串/纯空白的回退默认在提交事务（saveDocument/mapper 前）一次性处理，
            // 避免 TextField 删到空被默认值弹回、无法清空重输。
            next.document.composer = composer
            next.document.updatedAt = LickEditorDocument.roundedDate()

        case .setTempo(let tempo):
            commit(&next) { doc in
                doc.tempo = tempo
            }

        case .setKey(let key):
            commit(&next) { doc in
                let hasNotes = doc.score.measures.contains { measure in
                    measure.events.contains { $0.kind == .note }
                }
                guard !hasNotes else { throw LickEditorError.keyChangeWithNotesUnsupported }
                guard LickScore.supportedKeyFifths[key] != nil else {
                    throw LickContractError.unsupportedKey(key)
                }
                doc.keyName = key
            }

        case .selectDuration(let duration):
            next.selectedDuration = duration
            next.lastError = nil

        case .selectAccidental(let accidental):
            next.pendingAccidental = accidental
            next.lastError = nil

        case .setCaret(let tick):
            setCaret(&next, tick: tick)

        case .locateCaret(let tick):
            locateCaret(&next, tick: tick)

        case .continueAfterSelected:
            selectAdjacentEvent(&next, delta: 1)

        case .selectAdjacentEvent(let delta):
            selectAdjacentEvent(&next, delta: delta)

        case .moveCaret(let delta):
            // ±beat 导航先把光标对齐到最近的四分拍格（120 ticks），再上下一拍；
            // 保证标尺/占位块永远卡在 beat 节点，不会停在两拍中间。
            let beat = LickScore.ticksPerQuarter
            let snapped = Int(round(Double(next.document.caretTick) / Double(beat))) * beat
            let target = snapped + delta
            if target < 0 {
                next.lastError = LickEditorFailure.from(LickEditorError.cannotMoveCaretBeforeStart)
            } else {
                setCaret(&next, tick: target)
            }

        case .advanceRest:
            let duration = next.selectedDuration
            commit(&next) { doc in
                try advanceCaret(&doc, duration: duration, allowOverlap: false)
            }

        case .materializeRest:
            let duration = next.selectedDuration
            commit(&next) { doc in
                try materializeRest(&doc, duration: duration)
            }

        case .insertNote(let midi):
            let duration = next.selectedDuration
            let accidental = next.pendingAccidental
            commit(&next) { doc in
                let fifths = try doc.score.keyFifths()
                let pitch = try LickPitch(
                    midi: midi,
                    keyFifths: fifths,
                    accidental: accidental
                )
                try insertNote(&doc, pitch: pitch, duration: duration)
            }

        case .insertBlackKey(let midi):
            let duration = next.selectedDuration
            commit(&next) { doc in
                let fifths = try doc.score.keyFifths()
                // 黑键拼写跟随调号，不叠加录入预选临时号。
                let pitch = try LickPitch(midi: midi, keyFifths: fifths, accidental: nil)
                try insertNote(&doc, pitch: pitch, duration: duration)
            }

        case .selectEvent(let eventID):
            next.document.selectedEventID = eventID
            next.lastError = nil

        case .deleteSelected:
            commit(&next) { doc in
                try deleteSelected(&doc)
            }

        case .replaceSelectedPitch(let midi):
            let accidental = next.pendingAccidental
            commit(&next) { doc in
                let fifths = try doc.score.keyFifths()
                let pitch = try LickPitch(
                    midi: midi,
                    keyFifths: fifths,
                    accidental: accidental
                )
                try replaceSelectedPitch(&doc, pitch: pitch)
            }

        case .setSelectedDuration(let duration):
            commit(&next) { doc in
                try setSelectedDuration(&doc, duration: duration)
            }

        case .convertSelectedToNote(let midi):
            commit(&next) { doc in
                let fifths = try doc.score.keyFifths()
                // 互换路径拼写跟随调号，不叠加录入预选临时号，避免 midi 定拼写后被二次翻转。
                let pitch = try LickPitch(midi: midi, keyFifths: fifths, accidental: nil)
                try convertSelectedToNote(&doc, pitch: pitch)
            }

        case .convertSelectedToRest:
            commit(&next) { doc in
                try convertSelectedToRest(&doc)
            }

        case .setChordForSelected(let symbol):
            commit(&next) { doc in
                try setChordForSelected(&doc, symbol: symbol)
            }

        case .clearChordForSelected:
            commit(&next) { doc in
                try clearChordForSelected(&doc)
            }

        case .setChordAtCaret(let symbol):
            commit(&next) { doc in
                try setChordAtCaret(&doc, symbol: symbol)
            }

        case .clearChordAtCaret:
            commit(&next) { doc in
                try clearChordAtCaret(&doc)
            }

        case .addMeasure:
            commit(&next) { doc in
                let startTick = doc.measureCount * LickScore.ticksPer44Measure
                doc.score.measures.append(LickMeasure(startTick: startTick))
                doc.caretTick = startTick
                doc.selectedEventID = nil
            }

        case .removeLastMeasure:
            // P3/N2：守卫在 commit 前，仅剩 1 小节不动作、不压空撤销步；与 KeypadView disabled 双保险。
            guard next.document.measureCount > 1 else { break }
            commit(&next) { doc in
                removeLastMeasure(in: &doc)
            }

        case .toggleTieOnSelected:
            commit(&next) { doc in
                try toggleTieOnSelected(&doc)
            }

        case .toggleEnharmonicOnSelected:
            // 不适用情形（无选中 / rest / 自然音 / ±2）在 commit 前静默跳过，避免空撤销步（D6），不抛红错。
            if let located = locatedSelected(next.document),
               let pitch = located.event.pitch,
               located.event.kind == .note,
               abs(pitch.alter) == 1 {
                commit(&next) { doc in
                    try toggleEnharmonicOnSelected(&doc)
                }
            }

        case .toggleDoubleBarAtCaret:
            // 曲首 / 小节内偏移 / 曲尾哨兵不动作；仅小节起点（n>0）可画线，目标小节 = n−1（D3）。
            let caret = next.document.caretTick
            guard caret % LickScore.ticksPer44Measure == 0,
                  let n = measureIndex(for: caret, document: next.document), n > 0 else { break }
            commit(&next) { doc in
                try toggleDoubleBarAtCaret(&doc, target: n - 1)
            }

        case .undo:
            undo(&next)

        case .redo:
            redo(&next)

        case .clearError:
            next.lastError = nil
        }

        return next
    }

    // MARK: - History

    private static func commit(
        _ state: inout LickEditorState,
        mutate: (inout LickEditorDocument) throws -> Void
    ) {
        var candidate = state.document
        do {
            try mutate(&candidate)
            // 结构性编辑后静默清除失效的延音线端点；显式非法 toggle 走 throw，不在此处理。
            sanitizeTieForward(in: &candidate)
            try candidate.score.validate()
            candidate.updatedAt = LickEditorDocument.roundedDate()

            state.past.append(state.document)
            if state.past.count > maxHistoryCount {
                state.past.removeFirst(state.past.count - maxHistoryCount)
            }
            state.future.removeAll()
            state.document = candidate
            state.lastError = nil
        } catch {
            state.lastError = LickEditorFailure.from(error)
        }
    }

    private static func undo(_ state: inout LickEditorState) {
        // 恢复历史快照时保留快照自身的 updatedAt，避免仅 undo 就改变草稿列表排序。
        guard let previous = state.past.popLast() else { return }
        state.future.append(state.document)
        state.document = previous
        state.lastError = nil
    }

    private static func redo(_ state: inout LickEditorState) {
        guard let nextDocument = state.future.popLast() else { return }
        state.past.append(state.document)
        state.document = nextDocument
        state.lastError = nil
    }

    // MARK: - Caret / measures

    private static func setCaret(_ state: inout LickEditorState, tick: Int) {
        let total = state.document.totalTicks
        guard tick >= 0, tick <= total else {
            state.lastError = LickEditorFailure.from(LickEditorError.caretOutside(tick: tick))
            return
        }
        state.document.caretTick = tick
        state.lastError = nil
    }

    /// 只定位录入光标 + 退出选中；不改乐谱事件集合，不压撤销栈（同 selectEvent 口径）。
    /// D 类自愈：tick 落在事件严格开区间内部时吸附到较近起点/终点边界（等距取起点），
    /// 不再弹 overlap；仅越界保留 caretOutside。
    private static func locateCaret(_ state: inout LickEditorState, tick: Int) {
        let doc = state.document
        guard tick >= 0, tick <= doc.totalTicks,
              let index = measureIndex(for: tick, document: doc) else {
            state.lastError = LickEditorFailure.from(LickEditorError.caretOutside(tick: tick))
            return
        }
        var target = tick
        let measure = doc.score.measures[index]
        for event in measure.events {
            guard let end = try? event.endTick() else { continue }
            if event.startTick < target && target < end {
                target = (end - target < target - event.startTick) ? end : event.startTick
                break
            }
        }
        state.document.caretTick = target
        state.document.selectedEventID = nil
        state.lastError = nil
    }

    /// Edit 态相邻事件切换：delta=+1 跳到下一个事件（原 Continue），delta=-1 跳到上一个事件；
    /// note/rest 均算。首事件按 -1、末事件按 +1 停留原位、保持选中，不报错。不改事件本身，不压撤销栈。
    private static func selectAdjacentEvent(_ state: inout LickEditorState, delta: Int) {
        do {
            let located = try selectedEventIndex(state.document)

            // 全曲时间序扁平列表：小节顺序 + 每小节 startTick 升序。
            var flat: [(mi: Int, ei: Int, id: UUID, startTick: Int)] = []
            for (mi, measure) in state.document.score.measures.enumerated() {
                for (ei, event) in measure.events.enumerated() {
                    flat.append((mi, ei, event.id, event.startTick))
                }
            }

            guard let curIdx = flat.firstIndex(where: {
                $0.mi == located.measureIndex && $0.ei == located.eventIndex
            }) else {
                throw LickEditorError.noSelection
            }

            let targetIdx: Int
            if delta > 0 {
                let nextIdx = curIdx + 1
                guard nextIdx < flat.endIndex else {
                    state.lastError = nil
                    return
                }
                targetIdx = nextIdx
            } else {
                let prevIdx = curIdx - 1
                guard prevIdx >= flat.startIndex else {
                    state.lastError = nil
                    return
                }
                targetIdx = prevIdx
            }

            let next = flat[targetIdx]
            state.document.selectedEventID = next.id
            state.document.caretTick = next.startTick
            state.lastError = nil
        } catch {
            state.lastError = LickEditorFailure.from(error)
        }
    }

    private static func measureIndex(for tick: Int, document: LickEditorDocument) -> Int? {
        let measureTicks = LickScore.ticksPer44Measure
        let count = document.measureCount

        guard tick >= 0 else { return nil }

        // 小节终点同时是下一小节起点；若还有下一小节，光标归入下一小节。
        if tick % measureTicks == 0 {
            let index = tick / measureTicks
            if index < count { return index }
            return nil
        }

        let index = tick / measureTicks
        guard index < count else { return nil }
        let measureStart = index * measureTicks
        guard tick < measureStart + measureTicks else { return nil }
        return index
    }

    private static func advanceCaret(
        _ document: inout LickEditorDocument,
        duration: LickDuration,
        allowOverlap: Bool
    ) throws {
        let ticks = try duration.ticks()
        let index = try requireMeasure(for: document.caretTick, document: document)
        let start = index * LickScore.ticksPer44Measure
        let end = start + LickScore.ticksPer44Measure
        let newCaret = document.caretTick + ticks

        guard newCaret <= end else {
            throw LickContractError.eventOutsideMeasure(
                measure: index,
                startTick: document.caretTick,
                endTick: newCaret,
                measureStart: start,
                measureEnd: end
            )
        }

        if !allowOverlap {
            let interval = document.caretTick..<newCaret
            let overlaps = document.score.measures[index].events.contains { event in
                let eventEnd = (try? event.endTick()) ?? event.startTick
                return event.startTick < interval.upperBound && eventEnd > interval.lowerBound
            }
            guard !overlaps else {
                throw LickEditorError.intervalOverlap(measure: index, tick: document.caretTick)
            }
        }

        document.caretTick = newCaret
    }

    private static func requireMeasure(for tick: Int, document: LickEditorDocument) throws -> Int {
        if let index = measureIndex(for: tick, document: document) {
            return index
        }
        let index = tick / LickScore.ticksPer44Measure
        if index >= document.measureCount {
            throw LickEditorError.measureFull(index: max(0, document.measureCount - 1))
        }
        throw LickEditorError.caretOutside(tick: tick)
    }

    // MARK: - Note operations

    /// R1 边界吸附：光标落在某枚 note 严格开区间内部时，归到较近的起点/终点边界（等距取起点）。
    /// P2：rest 内部属于可写空位，不吸附，交由写入区间裁剪处理；单声部互不重叠，至多命中一枚 note。
    private static func snappedCaretTick(_ document: LickEditorDocument) -> Int {
        let caret = document.caretTick
        for measure in document.score.measures {
            for event in measure.events {
                guard event.kind == .note else { continue }
                guard let end = try? event.endTick() else { continue }
                if event.startTick < caret && caret < end {
                    let toStart = caret - event.startTick
                    let toEnd = end - caret
                    return toEnd < toStart ? end : event.startTick
                }
            }
        }
        return caret
    }

    /// 按 caretTick 落点插入：先把光标吸附到最近事件边界（R1），再走显式落点内核。
    private static func insertNote(
        _ document: inout LickEditorDocument,
        pitch: LickPitch,
        duration: LickDuration
    ) throws {
        document.caretTick = snappedCaretTick(document)
        try insertNote(&document, at: document.caretTick, pitch: pitch, duration: duration)
    }

    /// 显式落点插入核心（P2 步进录入语义）。
    /// 新区间 [S,E) 覆盖既有事件：完全落入者删除，左伸/右伸者保留合法单枚残段；note/rest 同规则。
    /// 尾不足（E1）保守不落位、光标不前移；落音后 caret 前进、不保留选中。
    private static func insertNote(
        _ document: inout LickEditorDocument,
        at startTick: Int,
        pitch: LickPitch,
        duration: LickDuration
    ) throws {
        let ticks = try duration.ticks()
        let index = try requireMeasure(for: startTick, document: document)
        let measureStart = index * LickScore.ticksPer44Measure
        let measureEnd = measureStart + LickScore.ticksPer44Measure
        let endTick = startTick + ticks

        // E1 尾不足：小节内放不下所选时值，不落位（候选由 commit 丢弃），光标停在 S 不前移。
        guard endTick <= measureEnd else {
            throw LickEditorError.measureFull(index: index)
        }

        var measure = document.score.measures[index]
        let writtenEvent = try applyWriteRegion(
            measure: &measure,
            measureIndex: index,
            at: startTick,
            endTick: endTick,
            pitch: pitch,
            duration: duration
        )

        measure.events.append(writtenEvent)
        measure.events.sort { $0.startTick < $1.startTick }
        document.score.measures[index] = measure
        document.caretTick = endTick
        // S2.4：Write 落音后不保留新事件选中，仅前进光标；选中态归 Edit 模式管理。
        document.selectedEventID = nil
    }

    /// P2 写入区间裁剪：新区间 [S,E) 内的既有事件被覆盖；完全落入者删除，
    /// 左伸/右伸者保留合法单枚残段；note/rest 同规则。残段选不出合法单枚时值时抛 unsupportedGap。
    /// 同起点 note 的旧 UUID 保留，以维持音头和弦锚点与选中链路稳定。
    private static func applyWriteRegion(
        measure: inout LickMeasure,
        measureIndex: Int,
        at startTick: Int,
        endTick: Int,
        pitch: LickPitch,
        duration: LickDuration
    ) throws -> LickEvent {
        var survivors: [LickEvent] = []
        var coverID: UUID? = nil

        for event in measure.events {
            let eventEnd = try event.endTick()
            let intersects = startTick < eventEnd && endTick > event.startTick
            guard intersects else {
                survivors.append(event)
                continue
            }

            let fullyInside = event.startTick >= startTick && eventEnd <= endTick
            if fullyInside {
                if event.kind == .note && event.startTick == startTick {
                    coverID = event.id
                }
                continue
            }

            let leftProtrude = event.startTick < startTick
            let rightProtrude = eventEnd > endTick

            if leftProtrude {
                // 左残 [event.startTick, S)，保留旧 id 与 kind/pitch。
                let head = startTick - event.startTick
                guard let headDuration = singleDuration(forTicks: head) else {
                    throw LickContractError.unsupportedGap(measure: measureIndex, ticks: head)
                }
                survivors.append(LickEvent(
                    id: event.id,
                    kind: event.kind,
                    startTick: event.startTick,
                    duration: headDuration,
                    pitch: event.pitch,
                    tieForward: event.tieForward
                ))
            }
            if rightProtrude {
                // 右残 [E, eventEnd)，新 id；不继承延音线。
                let tail = eventEnd - endTick
                guard let tailDuration = singleDuration(forTicks: tail) else {
                    throw LickContractError.unsupportedGap(measure: measureIndex, ticks: tail)
                }
                survivors.append(LickEvent(
                    id: UUID(),
                    kind: event.kind,
                    startTick: endTick,
                    duration: tailDuration,
                    pitch: event.pitch,
                    tieForward: nil
                ))
            }
        }

        // 复核：新区间 [S,E) 不与留存事件冲突。
        for survivor in survivors {
            let survivorEnd = try survivor.endTick()
            if startTick < survivorEnd && endTick > survivor.startTick {
                throw LickEditorError.intervalOverlap(measure: measureIndex, tick: startTick)
            }
        }

        measure.events = survivors
        return LickEvent(
            id: coverID ?? UUID(),
            kind: .note,
            startTick: startTick,
            duration: duration,
            pitch: pitch,
            tieForward: nil
        )
    }

    /// 按 caretTick 物化 rest：先把光标吸附到最近事件边界（R1），再走显式落点内核。
    private static func materializeRest(
        _ document: inout LickEditorDocument,
        duration: LickDuration
    ) throws {
        document.caretTick = snappedCaretTick(document)
        try materializeRest(&document, at: document.caretTick, duration: duration)
    }

    /// 显式落点物化 rest 核心：同起点/重叠一律拦截（只加不盖）；落音后 caret 前进、不保留选中。
    private static func materializeRest(
        _ document: inout LickEditorDocument,
        at startTick: Int,
        duration: LickDuration
    ) throws {
        let ticks = try duration.ticks()
        let index = try requireMeasure(for: startTick, document: document)
        let measureStart = index * LickScore.ticksPer44Measure
        let measureEnd = measureStart + LickScore.ticksPer44Measure
        let endTick = startTick + ticks

        guard endTick <= measureEnd else {
            throw LickContractError.eventOutsideMeasure(
                measure: index,
                startTick: startTick,
                endTick: endTick,
                measureStart: measureStart,
                measureEnd: measureEnd
            )
        }

        var measure = document.score.measures[index]
        let newEvent = LickEvent.rest(startTick: startTick, duration: duration)

        // 只加不盖：同起点或重叠已有事件一律拦截，不替换既有事件；守卫通过才追加。
        let hasOverlap = measure.events.contains { event in
            let eventEnd = (try? event.endTick()) ?? event.startTick
            return startTick < eventEnd && endTick > event.startTick
        }
        guard !hasOverlap else {
            throw LickEditorError.intervalOverlap(measure: index, tick: startTick)
        }
        measure.events.append(newEvent)

        measure.events.sort { $0.startTick < $1.startTick }
        document.score.measures[index] = measure
        document.caretTick = endTick
        // S2.4：物化 rest 后同样不保留选中。
        document.selectedEventID = nil
    }

    private static func selectedEventIndex(
        _ document: LickEditorDocument
    ) throws -> (measureIndex: Int, eventIndex: Int) {
        guard let selectedID = document.selectedEventID else {
            throw LickEditorError.noSelection
        }

        for (mIndex, measure) in document.score.measures.enumerated() {
            if let eIndex = measure.events.firstIndex(where: { $0.id == selectedID }) {
                return (mIndex, eIndex)
            }
        }
        throw LickEditorError.noSelection
    }

    /// 只读定位当前选中事件（不抛错，供顶层 no-op 判定复用）。
    private static func locatedSelected(
        _ document: LickEditorDocument
    ) -> (measureIndex: Int, eventIndex: Int, event: LickEvent)? {
        guard let selectedID = document.selectedEventID else { return nil }
        for (mIndex, measure) in document.score.measures.enumerated() {
            if let eIndex = measure.events.firstIndex(where: { $0.id == selectedID }) {
                return (mIndex, eIndex, measure.events[eIndex])
            }
        }
        return nil
    }

    /// 选中黑键音符翻对手色系拼写；MIDI / 八度 / 时长 / id 保留。
    private static func toggleEnharmonicOnSelected(_ document: inout LickEditorDocument) throws {
        let located = try selectedEventIndex(document)
        var event = document.score.measures[located.measureIndex].events[located.eventIndex]
        guard event.kind == .note, let pitch = event.pitch else {
            throw LickEditorError.restCannotReplacePitch
        }
        event.pitch = try pitch.enharmonic()
        document.score.measures[located.measureIndex].events[located.eventIndex] = event
    }

    /// 切换目标小节末段落双竖线：当前 "double" → nil，否则 → "double"。
    private static func toggleDoubleBarAtCaret(
        _ document: inout LickEditorDocument,
        target: Int
    ) throws {
        guard document.score.measures.indices.contains(target) else {
            throw LickEditorError.caretOutside(tick: document.caretTick)
        }
        let measure = document.score.measures[target]
        document.score.measures[target].endBarType =
            (measure.endBarType == LickMeasure.barTypeDouble) ? nil : LickMeasure.barTypeDouble
    }

    /// 全曲时间序扁平事件列表（小节顺序 + startTick 升序），供 Tie 配对/清理使用。
    private static func flatEvents(_ document: LickEditorDocument) -> [(mi: Int, ei: Int, event: LickEvent)] {
        var flat: [(mi: Int, ei: Int, event: LickEvent)] = []
        for (mi, measure) in document.score.measures.enumerated() {
            for (ei, event) in measure.events.enumerated() {
                flat.append((mi, ei, event))
            }
        }
        flat.sort { $0.event.startTick < $1.event.startTick }
        return flat
    }

    /// 判断两音是否构成合法延音配对：均为带音高的 note、同音高 MIDI、首尾相接。
    private static func isTiePair(_ start: LickEvent, _ next: LickEvent) -> Bool {
        guard start.kind == .note, start.pitch != nil,
              next.kind == .note, let nextPitch = next.pitch else { return false }
        guard nextPitch.midi == start.pitch?.midi else { return false }
        guard let startEnd = try? start.endTick() else { return false }
        return startEnd == next.startTick
    }

    /// 结构性编辑后静默清除失效的延音线端点；幂等，合法 tie 保留。
    /// 显式按 Tie 键选非法目标走 `toggleTieOnSelected` 的 throw，不在此处理。
    private static func sanitizeTieForward(in document: inout LickEditorDocument) {
        let flat = flatEvents(document)
        for (index, entry) in flat.enumerated() {
            guard entry.event.tieForward == true else { continue }
            let valid: Bool
            if index + 1 < flat.count {
                valid = isTiePair(entry.event, flat[index + 1].event)
            } else {
                valid = false
            }
            if !valid {
                document.score.measures[entry.mi].events[entry.ei].tieForward = nil
            }
        }
    }

    /// 显式切换选中音的延音线：已连则取消；未连则校验后继同音高相接 note，合法置位，非法 throw。
    private static func toggleTieOnSelected(_ document: inout LickEditorDocument) throws {
        let located = try selectedEventIndex(document)
        let event = document.score.measures[located.measureIndex].events[located.eventIndex]
        guard event.kind == .note, event.pitch != nil else {
            throw LickEditorError.restCannotTie
        }

        if event.tieForward == true {
            document.score.measures[located.measureIndex].events[located.eventIndex].tieForward = nil
            return
        }

        let flat = flatEvents(document)
        guard let curIdx = flat.firstIndex(where: {
            $0.mi == located.measureIndex && $0.ei == located.eventIndex
        }), curIdx + 1 < flat.count else {
            throw LickContractError.invalidTie(
                measure: located.measureIndex, tick: event.startTick,
                reason: "no following note to tie"
            )
        }
        let next = flat[curIdx + 1].event
        guard isTiePair(event, next) else {
            throw LickContractError.invalidTie(
                measure: located.measureIndex, tick: event.startTick,
                reason: "tie target is not an adjacent same-pitch note"
            )
        }

        document.score.measures[located.measureIndex].events[located.eventIndex].tieForward = true
    }

    private static func deleteSelected(_ document: inout LickEditorDocument) throws {
        let located = try selectedEventIndex(document)
        let event = document.score.measures[located.measureIndex].events[located.eventIndex]

        // S2.5 解耦：删 note/rest 均保留同拍和弦，不再连带清除，也不做失支撑预检。
        document.score.measures[located.measureIndex].events.remove(at: located.eventIndex)

        document.caretTick = event.startTick
        document.selectedEventID = nil
    }

    /// 删除曲尾最后一小节（方案 A 尾删，不做中间小节 tick 平移）。
    /// 被删小节内选中清空；光标归位新曲尾哨兵；前面小节事件/和弦 tick 一律不动。
    private static func removeLastMeasure(in document: inout LickEditorDocument) {
        guard let last = document.score.measures.last else { return }
        // N1：按 id 判定选中是否落在末小节；和弦不绑定选中态。
        let selectedInLast = last.events.contains { $0.id == document.selectedEventID }

        document.score.measures.removeLast()

        // N2：钳制在 removeLast() 之后读新 totalTicks（删后 totalTicks 已减小）。
        if document.caretTick >= document.totalTicks {
            document.caretTick = document.totalTicks
        }
        if selectedInLast {
            document.selectedEventID = nil
        }
        // N1 补强：删后复核悬空 id，定位不到现存事件则置 nil（防御性）。
        if let id = document.selectedEventID,
           !document.score.measures.contains(where: { $0.events.contains { $0.id == id } }) {
            document.selectedEventID = nil
        }
    }

    private static func replaceSelectedPitch(
        _ document: inout LickEditorDocument,
        pitch: LickPitch
    ) throws {
        let located = try selectedEventIndex(document)
        var event = document.score.measures[located.measureIndex].events[located.eventIndex]
        guard event.kind == .note else { throw LickEditorError.restCannotReplacePitch }
        event.pitch = pitch
        document.score.measures[located.measureIndex].events[located.eventIndex] = event
    }

    /// rest → note：切 kind、补音高；id/startTick/duration 保留。和弦原位保留，由 validate 兜底。
    private static func convertSelectedToNote(
        _ document: inout LickEditorDocument,
        pitch: LickPitch
    ) throws {
        let located = try selectedEventIndex(document)
        var event = document.score.measures[located.measureIndex].events[located.eventIndex]
        event.kind = .note
        event.pitch = pitch
        document.score.measures[located.measureIndex].events[located.eventIndex] = event
    }

    /// note → rest：切 kind、清空音高；id/startTick/duration 保留。
    private static func convertSelectedToRest(
        _ document: inout LickEditorDocument
    ) throws {
        let located = try selectedEventIndex(document)
        var event = document.score.measures[located.measureIndex].events[located.eventIndex]
        event.kind = .rest
        event.pitch = nil
        document.score.measures[located.measureIndex].events[located.eventIndex] = event
    }

    /// P1 开放的单枚合法时长 ticks（与 Writer coins / 槽位表对齐）。
    /// 本批补出/割出的时长必须为单枚合法时值；多枚硬币分解留技术债阶段。
    private static let supportedSingleTicks: [(ticks: Int, duration: LickDuration)] = [
        (480, LickDuration(base: .whole)),
        (360, LickDuration(base: .half, dots: 1)),
        (240, LickDuration(base: .half)),
        (180, LickDuration(base: .quarter, dots: 1)),
        (160, LickDuration(base: .half, tuplet: .triplet)),
        (120, LickDuration(base: .quarter)),
        (96, LickDuration(base: .quarter, tuplet: .quintuplet)),
        (90, LickDuration(base: .eighth, dots: 1)),
        (80, LickDuration(base: .quarter, tuplet: .triplet)),
        (60, LickDuration(base: .eighth)),
        (48, LickDuration(base: .eighth, tuplet: .quintuplet)),
        (45, LickDuration(base: .sixteenth, dots: 1)),
        (40, LickDuration(base: .eighth, tuplet: .triplet)),
        (30, LickDuration(base: .sixteenth)),
        (24, LickDuration(base: .sixteenth, tuplet: .quintuplet)),
        (20, LickDuration(base: .sixteenth, tuplet: .triplet)),
        (15, LickDuration(base: .thirtySecond))
    ]

    private static func singleDuration(forTicks ticks: Int) -> LickDuration? {
        supportedSingleTicks.first { $0.ticks == ticks }?.duration
    }

    /// 把空档 ticks 分解成尽可能少的合法休止时值组合（多枚休止符顺序填满）；
    /// 分解不出抛 unsupportedGap。硬币表与 supportedSingleTicks 同源（含附点 / 三连音变体）。
    private static func decomposeGapDurations(forTicks ticks: Int, measureIndex: Int) throws -> [LickDuration] {
        guard ticks > 0 else { return [] }
        let coins = supportedSingleTicks
        var bestCount = Array(repeating: Int.max, count: ticks + 1)
        var bestCoin = Array(repeating: -1, count: ticks + 1)
        bestCount[0] = 0

        for value in 1...ticks {
            for (coinIndex, coin) in coins.enumerated() where coin.ticks <= value {
                let previous = value - coin.ticks
                if bestCount[previous] != Int.max, bestCount[previous] + 1 < bestCount[value] {
                    bestCount[value] = bestCount[previous] + 1
                    bestCoin[value] = coinIndex
                }
            }
        }

        guard bestCount[ticks] != Int.max else {
            throw LickContractError.unsupportedGap(measure: measureIndex, ticks: ticks)
        }

        var result: [LickDuration] = []
        var remaining = ticks
        while remaining > 0 {
            let coinIndex = bestCoin[remaining]
            guard coinIndex >= 0 else {
                throw LickContractError.unsupportedGap(measure: measureIndex, ticks: remaining)
            }
            result.append(coins[coinIndex].duration)
            remaining -= coins[coinIndex].ticks
        }
        return result
    }

    private static func setSelectedDuration(
        _ document: inout LickEditorDocument,
        duration: LickDuration
    ) throws {
        let located = try selectedEventIndex(document)
        let mi = located.measureIndex
        let ei = located.eventIndex
        let event = document.score.measures[mi].events[ei]

        let ticks = try duration.ticks()
        let startTick = event.startTick
        let oldEndTick = try event.endTick()
        let oldTicks = oldEndTick - startTick
        let newEndTick = startTick + ticks

        let measureStart = mi * LickScore.ticksPer44Measure
        let measureEnd = measureStart + LickScore.ticksPer44Measure

        guard newEndTick <= measureEnd else {
            throw LickContractError.eventOutsideMeasure(
                measure: mi,
                startTick: startTick,
                endTick: newEndTick,
                measureStart: measureStart,
                measureEnd: measureEnd
            )
        }

        var measure = document.score.measures[mi]

        // 等长：仅回写时长，不补休止、不侵蚀。
        if ticks == oldTicks {
            measure.events[ei].duration = duration
            document.score.measures[mi] = measure
            document.caretTick = newEndTick
            return
        }

        if ticks < oldTicks {
            // 缩短：尾部空档按合法时值组合补一枚或多枚 rest；后续事件一律不动。
            let gap = oldTicks - ticks
            if gap > 0 {
                let fillers = try decomposeGapDurations(forTicks: gap, measureIndex: mi)
                var cursor = newEndTick
                for fillerDuration in fillers {
                    let fillerTicks = try fillerDuration.ticks()
                    measure.events.append(LickEvent.rest(startTick: cursor, duration: fillerDuration))
                    cursor += fillerTicks
                }
                measure.events[ei].duration = duration
                measure.events.sort { $0.startTick < $1.startTick }
            } else {
                measure.events[ei].duration = duration
            }
            document.score.measures[mi] = measure
            document.caretTick = newEndTick
            return
        }

        // 拉长：起点不动，小节内向后侵占后续事件（分割 / 吃光）。
        // 拒绝判据是"存在未割让事件与侵占区间冲突 / rem 非法 / 越界"；
        // 侵占剩余落在尾部隐式空档（不撞现存事件）时允许完成，仅受围栏约束。
        // 前置与同起点事件原样保留；仅对选中事件之后的事件做侵蚀割让。
        var survivors: [LickEvent] = []
        var followers: [LickEvent] = []
        for f in measure.events {
            guard f.id != event.id else { continue }
            if f.startTick <= startTick {
                survivors.append(f)
            } else {
                followers.append(f)
            }
        }
        followers.sort { $0.startTick < $1.startTick }

        for var f in followers {
            let fEnd = try f.endTick()
            if fEnd <= newEndTick {
                // 完全被侵：删除。挂在 f.startTick 的和弦留原位，由 validate 兜底失支撑。
                continue
            }
            if f.startTick < newEndTick {
                // 部分被割：起点后移到 newEndTick，剩余时长须为合法单值。
                let rem = fEnd - newEndTick
                guard let remDuration = singleDuration(forTicks: rem) else {
                    throw LickContractError.unsupportedGap(measure: mi, ticks: rem)
                }
                f.startTick = newEndTick
                f.duration = remDuration
            }
            survivors.append(f)
        }

        // 重排后复核：选中事件 [startTick,newEndTick) 不得与留存后续事件冲突。
        for f in survivors {
            let fEnd = try f.endTick()
            if startTick < fEnd && newEndTick > f.startTick {
                throw LickEditorError.intervalOverlap(measure: mi, tick: startTick)
            }
        }

        let updated = LickEvent(
            id: event.id,
            kind: event.kind,
            startTick: startTick,
            duration: duration,
            pitch: event.pitch
        )
        survivors.append(updated)
        measure.events = survivors
        measure.events.sort { $0.startTick < $1.startTick }

        document.score.measures[mi] = measure
        document.caretTick = newEndTick
    }

    // MARK: - Chords

    /// 和弦落点：优先选中事件 startTick；无选中或选中 id 失效时回退 caretTick（过小节围栏）。
    private static func chordTargetTick(_ document: LickEditorDocument) throws -> Int {
        if let located = try? selectedEventIndex(document) {
            return document.score.measures[located.measureIndex].events[located.eventIndex].startTick
        }
        _ = try requireMeasure(for: document.caretTick, document: document)
        return document.caretTick
    }

    private static func setChordAtCaret(
        _ document: inout LickEditorDocument,
        symbol: String
    ) throws {
        guard MusicXMLChordMapper.resolvable(symbol) else {
            throw LickEditorError.unresolvedChord(symbol)
        }

        let tick = try chordTargetTick(document)
        let index = try requireMeasure(for: tick, document: document)
        let chord = try LickChord(startTick: tick, symbol: symbol)

        document.score.measures[index].chords.removeAll { $0.startTick == tick }
        document.score.measures[index].chords.append(chord)
        document.score.measures[index].chords.sort { $0.startTick < $1.startTick }
    }

    private static func clearChordAtCaret(_ document: inout LickEditorDocument) throws {
        let tick = try chordTargetTick(document)
        let index = try requireMeasure(for: tick, document: document)
        document.score.measures[index].chords.removeAll { $0.startTick == tick }
    }

    // 旧动作名保留薄转发，兼容既有 Seeder/调用方；语义与新双轨实现等价。
    private static func setChordForSelected(
        _ document: inout LickEditorDocument,
        symbol: String
    ) throws {
        try setChordAtCaret(&document, symbol: symbol)
    }

    private static func clearChordForSelected(_ document: inout LickEditorDocument) throws {
        try clearChordAtCaret(&document)
    }
}
