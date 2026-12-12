import SwiftUI

/// Lick 编辑器单一面门（方案 a：VM 与 transport 均由外部注入）。
///
/// Host 承载"向导 sheet → 编辑器 cover"两级路由，不新建 ViewModel、
/// 不独占其生命周期；文档状态、undo 栈、选中态、`lastSavedAt` 都由外部
/// 长生命周期持有的 `viewModel` 保存。
///
/// M3b：DEBUG 种子枚举与编排内聚到 `LickDebugSeeder`；本门面只接收启动枚举，
/// 在 DEBUG 下直开编辑器并套用种子。生产向导路径时序不变。
struct LickEditorHost: View {
    /// 外部长生命周期持有的 ViewModel（PadRoot `@StateObject`）。
    let viewModel: LickEditorViewModel

    /// 外部注入的回放传输；装配点传 `JazzMidiPlayer.shared`，
    /// host 内不兜底单例、不出现第二处 `.shared` 直引。
    let transport: LickPlaybackTransport

    /// 编辑器 cover 关闭后回调 PadRoot 做路由复位。
    /// VM `flush()` 在 host dismiss 路径完成（时序不晚于路由复位）。
    let onDismiss: () -> Void

    /// 当前伴奏 rawValue（`sty:xxx`）；缺省回退 swing。onChange 跟随热刷新。
    var styleRawValue: String = "sty:swing"

    /// 向导完成、进入编辑器前回调 PadRoot 停主曲并复位主曲传输 UI。
    /// 主曲 @State（isPlaying/isPaused/playingNoteId/activeMidiNotes/
    /// startMeasureIndex）的清留在 PadRoot，host 不越界读写。
    let onWillEnterEditor: () -> Void

    /// 进入编辑器前的全局乐器快照；detach 恢复，避免污染主曲/其他 Lick。
    let initialInstrument: SoloInstrument

    /// Workbench Save → 提交进 Lick Collection（PadRoot 注入）。
    var onSaveToCollection: ((LickEditorDocument) -> Void)? = nil

    // MARK: 路由态（不含文档/undo 状态）
    /// 向导呈现态由 PadRoot 持有、以 binding 注入；Sidebar 闭包翻转它。
    @Binding var showWizard: Bool

    /// 外部请求回编的文档；非 nil 时载入 VM 并弹出编辑器 cover。
    @Binding var pendingEditDocument: LickEditorDocument?

    /// 编辑器 cover 呈现态；M3b 起收回 host 私有，不再外露兼容 binding。
    @State private var showEditor = false

    /// 生产 sheet 回调暂存的空白草稿规格。
    @State private var pendingSpec: LickBlankLickSpec?

    var body: some View {
        // 真实零尺寸占位节点：EmptyView / 空 Group 不产生视图节点，子树为空时
        // onAppear 不触发、sheet/fullScreenCover 也解析不到 presentation 锚点，
        // 会静默不弹。Color.clear 0×0 进层级但不占布局、不拦截触摸。
        ZStack {
            Color.clear
        }
        .frame(width: 0, height: 0)
        .allowsHitTesting(false)
        .sheet(isPresented: $showWizard, onDismiss: wizardDismissed) {
            LickBlankLickSheet { spec in
                pendingSpec = spec
                showWizard = false
            }
        }
        .fullScreenCover(isPresented: $showEditor, onDismiss: editorDismissed) {
            LickEditorWorkbench(
                viewModel: viewModel,
                transport: transport,
                styleRawValue: styleRawValue,
                onSaveToCollection: onSaveToCollection,
                onDone: { showEditor = false },
                initialInstrument: initialInstrument
            )
        }
        .onChange(of: pendingEditDocument) { doc in
            guard let doc = doc else { return }
            onWillEnterEditor()              // 复用既有：停主曲 / 复位主曲传输 UI
            viewModel.open(doc, source: .collection)
            showEditor = true
            pendingEditDocument = nil        // 消费完毕，避免重复触发
        }
        #if DEBUG
        .task { await debugSeedBootstrap() }
        #endif
    }

    /// sheet 关闭时机：复用 VM 新建空白草稿；失败不开 cover；成功后经
    /// `onWillEnterEditor` 停主曲/复位主曲 UI，再同步呈现编辑器 cover。
    private func wizardDismissed() {
        guard let spec = pendingSpec else { return }
        pendingSpec = nil

        do {
            _ = try viewModel.createBlank(spec: spec)
        } catch {
            // 向导按钮已做同样校验；若仍失败则不打开编辑器，避免创建非法草稿。
            return
        }

        onWillEnterEditor()
        showEditor = true
    }

    /// cover 关闭路径：先 flush 落盘，再回调 PadRoot 做路由复位。
    private func editorDismissed() {
        viewModel.flush()
        onDismiss()
    }

    #if DEBUG
    /// DEBUG 引导：按启动种子新建空白草稿 → 停主曲/复位 UI → 开 cover →
    /// 等首帧后套用种子编排。Release 整段剥离，不触生产路径。
    private func debugSeedBootstrap() async {
        guard let seed = LickDebugSeeder.seed(from: ProcessInfo.processInfo.arguments) else { return }

        do {
            _ = try viewModel.createBlank(spec: LickBlankLickSpec())
        } catch {
            return
        }

        onWillEnterEditor()
        showEditor = true

        // 等 Workbench 首帧（等价原钩子 20×50ms 轮询）。
        for _ in 0..<20 {
            try? await Task.sleep(nanoseconds: 50_000_000)
        }

        let report = LickDebugSeeder.apply(seed, to: viewModel)
        NSLog(
            "🌐 [Lick DIAG] seed=\(seed.rawValue) measures=\(report.measureCount) " +
            "notes=\(report.noteEventCount) chords=\(report.chordSymbols.joined(separator: "/")) " +
            "err=\(report.lastErrorCode ?? "none") adapter=\(report.adapterOK ? "OK" : "ERR")"
        )
    }
    #endif
}
