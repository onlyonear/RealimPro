import Foundation

#if DEBUG

/// M3b 内聚的 DEBUG 启动种子；PadRoot 只把启动参数映射成本枚举传给 host，
/// 不直接构造 `LickDuration`/`LickAccidental`、不调 `LickPlaybackAdapter`。
enum LickDebugSeed: String, CaseIterable {
    case blank
    case fill
    case durations
    case chords
    case full
}

/// 种子编排回流的结构化快照；纯数据，不含 UI 与日志。
struct LickDebugSeedReport: Equatable {
    /// 文档小节数。
    var measureCount: Int
    /// `kind == .note` 的音符事件数（不含休止占位事件）。
    var noteEventCount: Int
    /// 逐小节首个和弦标记，无和弦则为空串。
    var chordSymbols: [String]
    /// VM 最近错误码；`nil` 表示无错。
    var lastErrorCode: String?
    /// Adapter 能否把文档转成回放 token 序列。
    var adapterOK: Bool
    /// Adapter 抛出的错误描述（`adapterOK == false` 时填充）。
    var adapterError: String?
}

/// DEBUG 种子编排器：把原 PadRoot `.task` 里 5 个 `-lick*` 钩子的步骤序列、
/// dispatch 与 adapter 校验统一内聚于此。纯同步、不碰 UI；随 VM 在 MainActor 上执行。
@MainActor
enum LickDebugSeeder {

    /// 从启动参数解析调试种子；无匹配返回 nil。
    static func seed(from args: [String]) -> LickDebugSeed? {
        if args.contains("-lick") { return .blank }
        if args.contains("-lick-fill") { return .fill }
        if args.contains("-lick-durations") { return .durations }
        if args.contains("-lick-chords") { return .chords }
        if args.contains("-lick-full") { return .full }
        return nil
    }

    @discardableResult
    static func apply(_ seed: LickDebugSeed, to vm: LickEditorViewModel) -> LickDebugSeedReport {
        switch seed {
        case .blank:
            break
        case .fill:
            applyFill(vm)
        case .durations:
            applyDurations(vm)
        case .chords:
            applyChords(vm)
        case .full:
            applyFull(vm)
        }
        return report(from: vm)
    }

    // MARK: - 各种子编排（步骤序列与原钩子逐值对齐）

    /// `-lick-fill`：空白编辑器步进插 4 个四分音符。
    private static func applyFill(_ vm: LickEditorViewModel) {
        for _ in 1...4 {
            vm.dispatch(.insertNote(midi: 64))
        }
    }

    private struct DurationStep {
        var startTick: Int
        var base: LickDuration.Base
        var dots: Int
        var tuplet: LickDuration.Tuplet
        var midi: Int
        var acc: LickAccidental?
    }

    /// `-lick-durations`：混合时值（q/8/16/附点/三连音）与变音写入显式槽位。
    private static func applyDurations(_ vm: LickEditorViewModel) {
        vm.dispatch(.addMeasure)

        let steps: [DurationStep] = [
            DurationStep(startTick: 0,   base: .quarter,  dots: 0, tuplet: .none,    midi: 64, acc: nil),
            DurationStep(startTick: 120, base: .eighth,   dots: 0, tuplet: .none,    midi: 65, acc: .sharp),
            DurationStep(startTick: 180, base: .sixteenth, dots: 0, tuplet: .none,    midi: 62, acc: .flat),
            DurationStep(startTick: 210, base: .sixteenth, dots: 0, tuplet: .none,  midi: 64, acc: .natural),
            DurationStep(startTick: 240, base: .eighth,   dots: 0, tuplet: .none,    midi: 67, acc: nil),
            DurationStep(startTick: 300, base: .quarter,  dots: 1, tuplet: .none,    midi: 69, acc: nil),
            DurationStep(startTick: 480, base: .eighth,   dots: 0, tuplet: .triplet, midi: 71, acc: nil),
            DurationStep(startTick: 520, base: .eighth,   dots: 0, tuplet: .triplet, midi: 72, acc: nil),
            DurationStep(startTick: 560, base: .eighth,   dots: 0, tuplet: .triplet, midi: 74, acc: nil)
        ]

        for step in steps {
            vm.dispatch(.setCaret(step.startTick))
            vm.dispatch(.selectDuration(LickDuration(base: step.base, dots: step.dots, tuplet: step.tuplet)))
            vm.dispatch(.selectAccidental(step.acc))
            vm.dispatch(.insertNote(midi: step.midi))
        }
    }

    /// `-lick-chords`：每小节起点写四分音符，再挂 Cm7/F7/Bbmaj7/G7。
    private static func applyChords(_ vm: LickEditorViewModel) {
        let symbols = ["Cm7", "F7", "Bbmaj7", "G7"]
        for m in 0..<4 {
            vm.dispatch(.setCaret(m * LickScore.ticksPer44Measure))
            vm.dispatch(.selectDuration(LickDuration(base: .quarter)))
            vm.dispatch(.insertNote(midi: 64))
        }
        for m in 0..<4 {
            let measure = vm.document.score.measures[m]
            if let first = measure.events.first {
                vm.dispatch(.selectEvent(first.id))
                vm.dispatch(.setChordForSelected(symbols[m]))
            }
        }
    }

    private struct FullStep {
        var tick: Int
        var base: LickDuration.Base
        var dots: Int
        var tuplet: LickDuration.Tuplet
        var midi: Int
    }

    /// `-lick-full`：T4 整曲链路，4 小节混合时值走句 + 四和弦挂接。
    private static func applyFull(_ vm: LickEditorViewModel) {
        let steps: [FullStep] = [
            // bar1 Cm7 — 4 十六分 + 6 八分，填满 480
            FullStep(tick: 0,   base: .sixteenth, dots: 0, tuplet: .none,   midi: 60),
            FullStep(tick: 30,  base: .sixteenth, dots: 0, tuplet: .none,   midi: 62),
            FullStep(tick: 60,  base: .sixteenth, dots: 0, tuplet: .none,   midi: 64),
            FullStep(tick: 90,  base: .sixteenth, dots: 0, tuplet: .none,   midi: 65),
            FullStep(tick: 120, base: .eighth,    dots: 0, tuplet: .none,   midi: 67),
            FullStep(tick: 180, base: .eighth,    dots: 0, tuplet: .none,   midi: 69),
            FullStep(tick: 240, base: .eighth,    dots: 0, tuplet: .none,   midi: 71),
            FullStep(tick: 300, base: .eighth,    dots: 0, tuplet: .none,   midi: 72),
            FullStep(tick: 360, base: .eighth,    dots: 0, tuplet: .none,   midi: 74),
            FullStep(tick: 420, base: .eighth,    dots: 0, tuplet: .none,   midi: 76),
            // bar2 F7 — 4 八分 + 3 三连音八分 + 1 四分，填满 480
            FullStep(tick: 480,  base: .eighth,  dots: 0, tuplet: .none,    midi: 74),
            FullStep(tick: 540,  base: .eighth,  dots: 0, tuplet: .none,    midi: 72),
            FullStep(tick: 600,  base: .eighth,  dots: 0, tuplet: .none,    midi: 71),
            FullStep(tick: 660,  base: .eighth,  dots: 0, tuplet: .none,    midi: 69),
            FullStep(tick: 720,  base: .eighth,  dots: 0, tuplet: .triplet, midi: 67),
            FullStep(tick: 760,  base: .eighth,  dots: 0, tuplet: .triplet, midi: 65),
            FullStep(tick: 800,  base: .eighth,  dots: 0, tuplet: .triplet, midi: 64),
            FullStep(tick: 840,  base: .quarter, dots: 0, tuplet: .none,    midi: 62),
            // bar3 Bbmaj7 — 6 十六分 + 5 八分，填满 480
            FullStep(tick: 960,  base: .sixteenth, dots: 0, tuplet: .none, midi: 76),
            FullStep(tick: 990,  base: .sixteenth, dots: 0, tuplet: .none, midi: 74),
            FullStep(tick: 1020, base: .sixteenth, dots: 0, tuplet: .none, midi: 72),
            FullStep(tick: 1050, base: .sixteenth, dots: 0, tuplet: .none, midi: 71),
            FullStep(tick: 1080, base: .sixteenth, dots: 0, tuplet: .none, midi: 69),
            FullStep(tick: 1110, base: .sixteenth, dots: 0, tuplet: .none, midi: 67),
            FullStep(tick: 1140, base: .eighth,    dots: 0, tuplet: .none, midi: 65),
            FullStep(tick: 1200, base: .eighth,    dots: 0, tuplet: .none, midi: 64),
            FullStep(tick: 1260, base: .eighth,    dots: 0, tuplet: .none, midi: 62),
            FullStep(tick: 1320, base: .eighth,    dots: 0, tuplet: .none, midi: 60),
            FullStep(tick: 1380, base: .eighth,    dots: 0, tuplet: .none, midi: 62),
            // bar4 G7 — 4 八分 + 1 二分收束，填满 480
            FullStep(tick: 1440, base: .eighth, dots: 0, tuplet: .none, midi: 64),
            FullStep(tick: 1500, base: .eighth, dots: 0, tuplet: .none, midi: 65),
            FullStep(tick: 1560, base: .eighth, dots: 0, tuplet: .none, midi: 67),
            FullStep(tick: 1620, base: .eighth, dots: 0, tuplet: .none, midi: 69),
            FullStep(tick: 1680, base: .half,  dots: 0, tuplet: .none, midi: 71)
        ]

        for step in steps {
            vm.dispatch(.setCaret(step.tick))
            vm.dispatch(.selectDuration(LickDuration(base: step.base, dots: step.dots, tuplet: step.tuplet)))
            vm.dispatch(.insertNote(midi: step.midi))
        }

        let symbols = ["Cm7", "F7", "Bbmaj7", "G7"]
        for m in 0..<4 {
            if let first = vm.document.score.measures[m].events.first {
                vm.dispatch(.selectEvent(first.id))
                vm.dispatch(.setChordForSelected(symbols[m]))
            }
        }
    }

    // MARK: - 报告汇总

    private static func report(from vm: LickEditorViewModel) -> LickDebugSeedReport {
        let measures = vm.document.score.measures
        let noteEvents = measures.flatMap { $0.events }.filter { $0.kind == .note }
        let chordSymbols = measures.map { $0.chords.first?.symbol ?? "" }

        var adapterOK = true
        var adapterError: String?
        do {
            _ = try LickPlaybackAdapter.measures(for: vm.document)
        } catch {
            adapterOK = false
            adapterError = "\(error)"
        }

        return LickDebugSeedReport(
            measureCount: measures.count,
            noteEventCount: noteEvents.count,
            chordSymbols: chordSymbols,
            lastErrorCode: vm.state.lastError?.code,
            adapterOK: adapterOK,
            adapterError: adapterError
        )
    }
}

#endif
