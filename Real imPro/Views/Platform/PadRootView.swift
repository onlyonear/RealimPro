import SwiftUI
import os

struct PadRootView: View {
    // MARK: 算法分组枚举
    // 组名为工具栏直接显示的英文短名（与 Basic/Master 同性质，不走本地化；mini 竖屏 72pt 不截断）

    // MARK: - 状态管理
    // 当前选中的歌单（根据选中的索引动态获取）
    private var currentPlaylist: JazzPlaylist {
        playlists[selectedPlaylistIndex]
    }
    @State private var selectedSong: JazzSong? = nil
    @State private var generatedSolo: [GeneratedMeasure] = []
    // [Repeat] 普通三链路重复播放状态；@State 不持久化，每次重启 App 回归 1X
    @State private var repeatCount: Int = 1
    // [PianoRoll M1] iPad 卷帘（独立模块；不参与生成/播放决策）
    // [M3-b1a] 对齐 keyStoreBox：用非 Observable 的 PianoRollStoreBox 持有，卷帘播放期
    // 播放头/活动高亮发布只刷新卷帘叶子，不再经 @StateObject 唤醒庞大 Pad body。
    // 事件闭包/onChange/按钮/视图传参统一使用下方同名计算属性，调用点不改名。
    @State private var pianoRollBox = PianoRollStoreBox()
    /// 仅在事件闭包、onChange、按钮动作、视图传参中读取；不要在 Pad body 直接读其 @Published 字段。
    private var pianoRollStore: PianoRollStore { pianoRollBox.store }
    // [M2-b LiveKeys] 真实 88 键三轨亮灯；页面级常开，切 Keys/Roll 不丢长音计数。
    // [C2c-3b-S1.5a] 用“非 ObservableObject”的 box 持有键灯 store：PadRootView 不再以
    // @StateObject 订阅高频 counts，键灯发布只刷新键盘叶子；事件/onChange 仍用 liveKeyStore。
    @State private var keyStoreBox = LiveKeyStoreBox()
    /// 仅在事件闭包、onChange、按钮动作中读取；不要在 body 里读取它的 @Published 字段。
    private var liveKeyStore: LiveKeyStore { keyStoreBox.store }
    // [C2a 和弦谱跟随] 播放高亮/自动跟随协调层；仅 chord 谱可见时轮询，不参与播放调度。
    @StateObject private var chordFollow = ChordChartFollowModel()
    @State private var showPianoRoll: Bool = false
    @State private var showRepeatCard = false   // [UI] 顶栏重复次数卡片显隐（原调音台左上角入口已移此）
    @State private var generatedSoloRepeats: [[GeneratedMeasure]] = []
    @State private var playbackMeasures: [GeneratedMeasure] = []
    @State private var currentRepeatIndex: Int = 0
    @State private var measuresPerRepeat: Int = 0
    @State private var showAnalysis: Bool = false        // 级数分析开关
    @State private var currentAnalysis: AnalysisResult? = nil  // 当前歌曲的调性分析结果 (PostProcessorFull 方案)
    @State private var currentKeySections: JavaRoadmapResult? = nil   // [J3] 独立 Java 对齐 Key Sections
    // [Key Section 术语] 解释卡片 / 词典 / 定位高亮
    @State private var selectedTermEntry: TermEntry? = nil
    @State private var showTermCard: Bool = false
    @State private var showGlossary: Bool = false
    @State private var glossaryHighlight: String? = nil
    @AppStorage("analysisDisplayMode") private var analysisModeRaw: String = AnalysisDisplayMode.chordDegrees.rawValue // [J3] 呈现模式（默认逐和弦）
    private var analysisMode: AnalysisDisplayMode { AnalysisDisplayMode(rawValue: analysisModeRaw) ?? .chordDegrees }
    @State private var keySectionsToken: UUID = UUID()                // [J3] 防快速切歌/转调的陈旧结果
    // [P1修复] Solo 生成代次令牌：切歌/转调/重新生成时换发，旧任务完成回调令牌不符即丢弃（STA-001/002/003/005）
    @State private var generationToken: UUID = UUID()
    
    @Environment(\.horizontalSizeClass) var horizontalSizeClass
    // [MET-1a] 进后台/系统中断（inactive）时停节拍器；Pad 原先无 scenePhase 监听。
    @Environment(\.scenePhase) private var metronomeScenePhase
    @EnvironmentObject var iapManager: IAPManager
    
    // 侧边栏显示状态
    @State private var showSidebar = UIScreen.main.bounds.width >= 950
    // [P2.3] 语义变更：本状态现驱动「五线谱界面屏幕右边缘向左滑」呼出的【致谢与开源许可页】（原和弦音/色彩音字典已移至设置卡问号帮助）
    @State private var showChordDictionary = false
    // [专题35-百科] 左缘右滑呼出「大师百科」
    @State private var showEncyclopedia = false
    @State private var showPaywall = false
    @State private var pendingMasterAlgorithm: ImproAlgorithmType? = nil
    private var sidebarAsOverlay: Bool { toolbarSize.width < 950 }

    // [P2.3] 右缘左滑页内容：致谢与开源许可整页（LicensesView 包导航栈 + 右上完成 + 左缘右滑关闭；竖全屏/横 780 抽屉由调用处套 frame）
    @ViewBuilder private var licensesDrawerContent: some View {
        NavigationStack {
            LicensesView()
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) {
                        Button(NSLocalizedString("完成", comment: "")) {
                            withAnimation(.easeInOut(duration: 0.22)) { showChordDictionary = false }
                        }
                        .fontWeight(.semibold)
                    }
                }
        }
        .overlay(alignment: .leading) {
            // 左边缘向右滑 → 关闭（与原色彩音页对称；22pt 为透明手势热区，Form 自带分组内边距，不压许可文字）
            EdgePanProxy(edge: .left) {
                withAnimation(.easeInOut(duration: 0.22)) { showChordDictionary = false }
            }
            .frame(width: 22)
            .allowsHitTesting(true)
        }
    }

    // [专题35-百科] 左缘右滑「大师百科」抽屉内容：导航栈 + 右上完成 + 右缘左滑关闭
    @ViewBuilder private var encyclopediaDrawerContent: some View {
        NavigationStack {
            PadEncyclopediaView()
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) {
                        Button(NSLocalizedString("完成", comment: "")) {
                            withAnimation(.easeInOut(duration: 0.22)) { showEncyclopedia = false }
                        }
                        .fontWeight(.semibold)
                    }
                }
        }
        .overlay(alignment: .trailing) {
            // 抽屉右缘向左滑 → 关闭
            EdgePanProxy(edge: .right) {
                withAnimation(.easeInOut(duration: 0.22)) { showEncyclopedia = false }
            }
            .frame(width: 22)
            .allowsHitTesting(true)
        }
    }

    /// 内容区统一水平边距：乐谱与调音台共用，确保左右对齐
    private var contentHorizontalMargin: CGFloat {
        sidebarAsOverlay ? max(12, (toolbarSize.width - 780) / 2) : 12
    }
    
    private var isVerySmallScreen: Bool {
        UIScreen.main.bounds.width < 800   // mini 竖屏 744pt
    }
    
    // MARK: - 工具栏尺寸感知（横竖屏自适应字号）
    private struct ToolbarSizeKey: PreferenceKey {
        static let defaultValue: CGSize = .zero
        static func reduce(value: inout CGSize, nextValue: () -> CGSize) {
            value = nextValue()
        }
    }
    
    @State private var toolbarSize: CGSize = .zero
    
    private var labelFontSize: CGFloat {
        let w = toolbarSize.width
        let h = toolbarSize.height
        if h > w {
            if w < 800 { return 11 }      // mini 竖屏
            if w < 950 { return 12 }      // 11" 竖屏
            return 15                      // 13" 竖屏
        } else {
            if h < 900 { return 13 }      // mini / 11" 横屏
            return 15                      // 13" 横屏
        }
    }
    
    private var showCompactLabels: Bool {
        toolbarSize.height > toolbarSize.width && toolbarSize.width < 800
    }

    // [P2.2 20261009] 竖屏紧凑宽度档：工具栏宽 <950 的竖屏（mini 744 / Air11 820 / Pro11 834）。
    //   这些档位顶部空间临界，用于菜单收窄、播放键间距回收、分隔线留白分档。
    private var isCompactPortrait: Bool {
        toolbarSize.height > toolbarSize.width && toolbarSize.width < 950
    }

    /// 算法组 Menu 宽度（容纳最长 Grammar/Learning + chevron 不截断）
    private var segmentedControlMaxWidth: CGFloat {
        // [P2.2 R2 20261009] mini 竖屏固定 86（CoreText 实测 Grammar@11pt medium 文字宽 49.58，
        //   +HStack spacing4 + chevron.down(.caption≈9~12) + 左右 padding20 ≈ 82.6~85.6，取 86 留余量；
        //   Learning@11=46.64 更窄）。旧值 72 会把 Grammar 截成 "Gra…"。
        // [旧码封存 P2.2a 20261009] mini 竖原 86（Grammar 时代宽度；改 GuideTone 后最长词 GuideTone@11 内容≈90.2>86，且方案B要三词等宽）：
        // if showCompactLabels { return 86 }            // mini 竖屏 744
        if showCompactLabels { return 92 }            // [P2.2a] mini 竖 744：GuideTone@11 内容≈90.2，92 兜底→三词灰底恒定 95.5（配合算法组 spacing0 + 生成键 trailing14 回收 6pt，弹性余约 2）
        if isCompactPortrait { return 92 }            // [P2.2] Air11/Pro11 竖屏 820/834：Grammar@12=53.6，最坏需 89.6，92 有余量（P2.2a 实测胶囊被弹性容器拉到 105.5/119.5、内留白 20/30pt，GuideTone 被留白吸收，此档宽度/间距不动）
        return labelFontSize >= 15 ? 140 : 124        // 13″竖/横屏维持
    }
    // [旧码封存 P2.2] 原宽度函数无 11″竖屏中间档（820/834 落 124，Settings 图标化后该档弹性余量为负会截断），且 mini 档 72 装不下 Grammar：
    // private var segmentedControlMaxWidth: CGFloat {
    //     if showCompactLabels { return 72 }
    //     return labelFontSize >= 15 ? 140 : 124
    // }

    /// 语法标签宽度（容纳最长的 CharlieParker，不截断）
    private var algorithmLabelWidth: CGFloat {
        if isVerySmallScreen { return 95 }
        if toolbarSize.width < 950 { return 105 }
        return 115
    }
    
    // MARK: - 持久化
    private static var saveURL: URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("playlists.json")
    }
    
    private static func loadPlaylists() -> [JazzPlaylist] {
        guard let data = try? Data(contentsOf: saveURL),
              let loadedSongs = try? JSONDecoder().decode([JazzSong].self, from: data),
              !loadedSongs.isEmpty else {
            return [.demoPlaylist]
        }
        return [JazzPlaylist(name: NSLocalizedString("My Songs", comment: ""), songs: [JazzPlaylist.demoSong] + loadedSongs)]
    }
    
    private func savePlaylists() {
        let userSongs = Array(playlists[0].songs.dropFirst())
        guard let data = try? JSONEncoder().encode(userSongs) else { return }
        try? data.write(to: PadRootView.saveURL)
    }

    // MARK: - 用户导入的命名歌单（独立持久化：不碰 My Songs 存档，也不碰内置 Classic Jazz）
    private static let importedStoreKey = "importedPlaylists_v1"

    /// 从 UserDefaults 读取用户导入的命名分组（启动一次性载入）
    private static func loadImportedPlaylists() -> [JazzPlaylist] {
        guard let data = UserDefaults.standard.data(forKey: importedStoreKey),
              let list = try? JSONDecoder().decode([JazzPlaylist].self, from: data) else { return [] }
        return list
    }

    /// 把用户导入分组写回 UserDefaults
    private func saveImportedPlaylists() {
        guard let data = try? JSONEncoder().encode(importedPlaylists) else { return }
        UserDefaults.standard.set(data, forKey: Self.importedStoreKey)
    }

    // MARK: - 废纸篓（仅 My Songs / 导入组的“单曲删除”进入；内置 Classic Jazz 不进；整组删除不进）
    private static let trashStoreKey = "trashSongs_v1"

    private static func loadTrash() -> [TrashItem] {
        guard let data = UserDefaults.standard.data(forKey: trashStoreKey),
              let list = try? JSONDecoder().decode([TrashItem].self, from: data) else { return [] }
        return list
    }

    private func saveTrash() {
        guard let data = try? JSONEncoder().encode(trashItems) else { return }
        UserDefaults.standard.set(data, forKey: Self.trashStoreKey)
    }

    /// My Songs 组显示名（playlists[0] 固定为 My Songs）
    private var mySongsPlaylistName: String { NSLocalizedString("My Songs", comment: "") }

    // MARK: - 内置 Classic Jazz 曲库接线（只增不改：不影响 My Songs 的持久化与导入）
    /// 从 Bundle 解码内置库（失败返回 nil，不影响现有任何功能）
    private static func loadBuiltinLibrary() -> BuiltinClassicLibrary? {
        try? BuiltinMelodyLibrary.load()
    }

    /// [Practice] 加载内置练习曲集（硬编码数据，无 Bundle 依赖）
    private static func loadPracticeLibrary() -> BuiltinPracticeLibrary? {
        BuiltinPracticeLibrary()
    }

    /// [For Soloist] 加载内置大师适配曲集（硬编码数据，无 Bundle 依赖）
    private static func loadForSoloistLibrary() -> BuiltinForSoloistLibrary? {
        BuiltinForSoloistLibrary()
    }

    /// [Jazz Standards] 加载内置标准曲纯和弦骨架库（随包 JSON）
    private static func loadStandardsLibrary() -> BuiltinStandardsLibrary? {
        try? BuiltinStandardsLoader.load()
    }

    /// 内置单曲稳定键（与去重口径一致：标题|作曲家，忽略大小写与首尾空格）
    private func builtinSongKey(_ song: JazzSong) -> String {
        "\(song.title.trimmingCharacters(in: .whitespaces).lowercased())|\(song.composer.trimmingCharacters(in: .whitespaces).lowercased())"
    }

    /// 按“已删除单曲”过滤后构建内置播放列表（每次用当前隐藏集合现算，保证可恢复）
    private func makeBuiltinPlaylist() -> JazzPlaylist? {
        guard let lib = builtinLibrary?.regionFiltered(), !hiddenBuiltinPlaylistNames.contains(lib.name) else { return nil }
        let visible = lib.playlist.songs.filter { !hiddenBuiltinSongKeys.contains(builtinSongKey($0)) }
        guard !visible.isEmpty else { return nil }
        return JazzPlaylist(name: lib.name, songs: visible)
    }

    /// 启动/恢复时把内置组放到 My Songs 之后（永远在 index≥1，避开 savePlaylists 的 playlists[0] 假设）
    private func installBuiltinPlaylistIfNeeded() {
        guard let builtin = makeBuiltinPlaylist() else { return }
        if let idx = playlists.firstIndex(where: { $0.name == builtin.name }) {
            playlists[idx] = builtin   // 单曲隐藏后刷新该组
        } else {
            playlists.append(builtin)  // My Songs 永远保持在 0
        }
    }

    /// [Practice] 启动/恢复时把 Practice 组插到 My Songs 后面、Classic Jazz 前面（固定不可隐藏）
    private func installPracticePlaylistIfNeeded() {
        guard let lib = practiceLibrary else { return }
        let playlist = lib.playlist
        
        if let idx = playlists.firstIndex(where: { $0.name == playlist.name }) {
            playlists[idx] = playlist   // 已存在则刷新
        } else {
            // 找 Classic Jazz 的位置，插到它前面
            if let classicIdx = playlists.firstIndex(where: { $0.name == builtinLibrary?.name }) {
                playlists.insert(playlist, at: classicIdx)
            } else {
                // Classic 不存在（被隐藏了），插到 My Songs 后面
                playlists.insert(playlist, at: 1)
            }
        }
    }

    /// [For Soloist] 启动/恢复时把该组固定插到 Practice 之后、Classic Jazz 之前（固定不可隐藏）
    private func installForSoloistPlaylistIfNeeded() {
        guard let lib = forSoloistLibrary else { return }
        let playlist = lib.playlist

        if let idx = playlists.firstIndex(where: { $0.name == playlist.name }) {
            playlists[idx] = playlist   // 已存在则刷新
        } else {
            // 优先插到 Practice 之后；Practice 不存在则插到 Classic Jazz 前面；都没有则 My Songs 之后
            if let practiceIdx = playlists.firstIndex(where: { $0.name == practiceLibrary?.name }) {
                playlists.insert(playlist, at: practiceIdx + 1)
            } else if let classicIdx = playlists.firstIndex(where: { $0.name == builtinLibrary?.name }) {
                playlists.insert(playlist, at: classicIdx)
            } else {
                playlists.insert(playlist, at: 1)
            }
        }
    }

    /// [Jazz Standards] 固定插到 Practice(Exercises) 之后、Classic Melodies 之前（固定不可隐藏）
    private func installStandardsPlaylistIfNeeded() {
        guard let lib = standardsLibrary else { return }
        let playlist = lib.playlist

        if let idx = playlists.firstIndex(where: { $0.name == playlist.name }) {
            playlists[idx] = playlist   // 已存在则刷新
        } else {
            // 优先插到 Practice(Exercises) 之后；Practice 不存在则插到 Classic Melodies 前面；都没有则 My Songs 之后
            if let practiceIdx = playlists.firstIndex(where: { $0.name == practiceLibrary?.name }) {
                playlists.insert(playlist, at: practiceIdx + 1)
            } else if let classicIdx = playlists.firstIndex(where: { $0.name == builtinLibrary?.name }) {
                playlists.insert(playlist, at: classicIdx)
            } else {
                playlists.insert(playlist, at: 1)
            }
        }
    }

    /// 按固定顺序校正内置组位置：My Songs → Exercises → Jazz Standards → Classic Melodies →（导入组/Lick 保持原相对顺序）。
    /// install 命中已存在组仅原位刷新，老用户顺序不会自动纠正，故启动安装后统一重排兜底。
    private func reorderBuiltinPlaylists() {
        guard let mySongs = playlists.first else { return }
        let order = [practiceLibrary?.name, standardsLibrary?.name, builtinLibrary?.name].compactMap { $0 }
        var builtin: [JazzPlaylist] = []
        var rest: [JazzPlaylist] = []
        for pl in playlists where pl.id != mySongs.id {
            if order.contains(pl.name) {
                builtin.append(pl)
            } else {
                rest.append(pl)
            }
        }
        builtin.sort { a, b in
            (order.firstIndex(of: a.name) ?? 0) < (order.firstIndex(of: b.name) ?? 0)
        }
        playlists = [mySongs] + builtin + rest
    }

    /// 隐藏内置整组（UserDefaults 持久化 + 从内存移除，可经底部菜单恢复）
    private func hideBuiltinPlaylist(named name: String) {
        hiddenBuiltinPlaylistNames.insert(name)
        UserDefaults.standard.set(Array(hiddenBuiltinPlaylistNames), forKey: "hiddenBuiltinPlaylistNames")
        playlists.removeAll { $0.name == name }
        if let sel = selectedSong, playlists.allSatisfy({ !$0.songs.contains(where: { $0.id == sel.id }) }) {
            selectedSong = playlists[0].songs.first
        }
    }

    /// 删除/隐藏内置单曲（持久化稳定键 + 重建该组；不写 My Songs 存档）
    private func hideBuiltinSong(_ song: JazzSong) {
        hiddenBuiltinSongKeys.insert(builtinSongKey(song))
        UserDefaults.standard.set(Array(hiddenBuiltinSongKeys), forKey: "hiddenBuiltinSongKeys")
        installBuiltinPlaylistIfNeeded()
        if selectedSong?.id == song.id {
            selectedSong = playlists[0].songs.first
        }
    }

    /// 恢复内置组（同时清空该组单曲隐藏记录，整组完整回来）
    private func restoreBuiltinPlaylist() {
        guard let lib = builtinLibrary else { return }
        hiddenBuiltinPlaylistNames.remove(lib.name)
        UserDefaults.standard.set(Array(hiddenBuiltinPlaylistNames), forKey: "hiddenBuiltinPlaylistNames")
        hiddenBuiltinSongKeys.removeAll()
        UserDefaults.standard.set(Array(hiddenBuiltinSongKeys), forKey: "hiddenBuiltinSongKeys")
        installBuiltinPlaylistIfNeeded()
    }


    /// 统一稳定 key（标题+作曲家，不区分大小写，去空格）；歌单去重与外部旋律绑定共用同一口径
    private static func normalizedSongKey(title: String, composer: String) -> String {
        SongDedupKey.normalized(title: title, composer: composer)
    }

    /// 统一去重 key（标题+作曲家，不区分大小写，去空格）
    private func dedupKey(for song: JazzSong) -> String {
        SongDedupKey.normalized(title: song.title, composer: song.composer)
    }

    // MARK: 导入即命名分组（排在 My Songs / 内置 Practice / Classic Jazz 之后）
    /// 导入组应插入的位置：找最后一个内置组（Practice / Classic Jazz）之后
    private func importedInsertionIndex() -> Int {
        let builtinNames: [String] = [
            practiceLibrary?.name,   // [Practice] 内置组
            forSoloistLibrary?.name, // [For Soloist] 内置组
            standardsLibrary?.name,  // [Jazz Standards] 内置组
            builtinLibrary?.name     // Classic Jazz
        ].compactMap { $0 }
        
        var lastBuiltinIdx = 0  // 兜底：My Songs 后面
        for name in builtinNames {
            if let idx = playlists.firstIndex(where: { $0.name == name }) {
                lastBuiltinIdx = max(lastBuiltinIdx, idx)
            }
        }
        return lastBuiltinIdx + 1
    }

    /// 启动时把已存的用户导入组注入到内置组之后；同名刷新、不重复插入，保持导入先后顺序
    private func installImportedPlaylistsIfNeeded() {
        var at = importedInsertionIndex()
        for gp in importedPlaylists {
            if let exist = playlists.firstIndex(where: { $0.name == gp.name }) {
                playlists[exist] = gp
                at = exist + 1
            } else {
                let pos = min(max(at, 0), playlists.count)
                playlists.insert(gp, at: pos)
                at = pos + 1
            }
        }
    }

    /// 启动时扫描 Documents/ImportedMelodies/*.json，重建「来源歌单 →（标题|作曲家 → 旋律）」运行时索引。
    /// 歌曲本身已由 importedPlaylists(UserDefaults) 持久化，这里只补旋律层。
    /// 旋律只绑定到“提供它的那个歌单”，不全局按曲名共享，避免同名 iRealPro 和声单串到别的歌单的旋律。
    private func loadExternalMelodies() {
        let dir = Self.externalMelodyDir
        guard let files = try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil) else { return }
        for f in files where f.pathExtension.lowercased() == "json" {
            guard let data = try? Data(contentsOf: f),
                  let lib = try? BuiltinMelodyLibrary.load(from: data) else { continue }
            // 归属与导入路由一致：单曲导入进 My Songs，多首以库名建命名歌单
            let owner = lib.songs.count == 1 ? mySongsPlaylistName : lib.name
            var inner = externalMelodies[owner] ?? [:]
            var rawInner = externalRawMelodies[owner] ?? [:]
            var annInner = externalAnnotations[owner] ?? [:]
            var mapInner = externalMeasureMaps[owner] ?? [:]
            for bs in lib.songs {
                let key = dedupKey(for: bs.song)
                inner[key] = bs.melody
                // [反复展开 v3] 同时重建原始谱与记号清单两个平行字典
                if let raw = bs.rawMelody { rawInner[key] = raw }
                if let ann = bs.repeatAnnotations { annInner[key] = ann }
                // [反复展开 v4] 重建展开映射表
                if let mm = bs.measureMap { mapInner[key] = mm }
            }
            externalMelodies[owner] = inner
            externalRawMelodies[owner] = rawInner
            externalAnnotations[owner] = annInner
            externalMeasureMaps[owner] = mapInner
        }
    }

    /// 把某个导入组的最新内容同步进内存 playlists（同名刷新，否则插到内置组之后）
    private func syncImportedGroupIntoPlaylists(_ gp: JazzPlaylist) {
        if let pi = playlists.firstIndex(where: { $0.name == gp.name }) {
            playlists[pi] = gp
        } else {
            let pos = min(importedInsertionIndex(), playlists.count)
            playlists.insert(gp, at: pos)
        }
    }

    /// 以“命名歌单”形式导入：同名分组组内去重合并，新名字则建组。返回真正新增的歌曲与跳过数。
    @discardableResult
    private func importSongsAsGroup(_ songs: [JazzSong], proposedName: String?) -> (newSongs: [JazzSong], skipped: Int) {
        let raw = (proposedName ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let name = raw.isEmpty ? NSLocalizedString("导入的歌单", comment: "") : raw

        if let gi = importedPlaylists.firstIndex(where: { $0.name.caseInsensitiveCompare(name) == .orderedSame }) {
            // 同名组：组内按 标题+作曲家 去重后追加
            let existKeys = Set(importedPlaylists[gi].songs.map { dedupKey(for: $0) })
            let newSongs = songs.filter { !existKeys.contains(dedupKey(for: $0)) }
            importedPlaylists[gi].songs.append(contentsOf: newSongs)
            saveImportedPlaylists()
            syncImportedGroupIntoPlaylists(importedPlaylists[gi])
            if let first = newSongs.first { selectedSong = first }
            return (newSongs, songs.count - newSongs.count)
        } else {
            // 新组：同一文件内部也先去重
            var seen = Set<String>(), uniq = [JazzSong]()
            for s in songs {
                if seen.insert(dedupKey(for: s)).inserted { uniq.append(s) }
            }
            let gp = JazzPlaylist(name: name, songs: uniq)
            importedPlaylists.append(gp)
            saveImportedPlaylists()
            syncImportedGroupIntoPlaylists(gp)
            if let first = uniq.first { selectedSong = first }
            return (uniq, songs.count - uniq.count)
        }
    }

    /// 单曲（无显式歌单名且仅 1 首）统一导入到 My Songs（Demo 之后），按 标题+作曲家 去重
    @discardableResult
    private func importSingleSongToMySongs(_ song: JazzSong) -> (newSongs: [JazzSong], skipped: Int) {
        let key = dedupKey(for: song)
        if let idx = playlists[0].songs.firstIndex(where: { dedupKey(for: $0) == key }) {
            // [H24 fix] 同名再导入：原位替换 + 重新选中，触发 onChange 重建 generatedSolo（不再静默跳过）
            playlists[0].songs[idx] = song
            savePlaylists()
            selectedSong = song
            return ([song], 0)
        }
        playlists[0].songs.append(song)
        savePlaylists()
        selectedSong = song
        return ([song], 0)
    }

    /// 统一导入入口：只要解析出 1 首即视为单曲 → 进 My Songs（忽略歌单名）；多首才按命名歌单导入
    @discardableResult
    private func importSongsUnified(_ songs: [JazzSong], proposedName: String?) -> (newSongs: [JazzSong], skipped: Int) {
        if songs.count == 1 {
            return importSingleSongToMySongs(songs[0])
        }
        return importSongsAsGroup(songs, proposedName: proposedName)
    }

    /// 删除整个用户导入分组（用户数据，直接从存储与内存移除；区别于内置组的“可恢复隐藏”）
    private func deleteImportedGroup(named name: String) {
        importedPlaylists.removeAll { $0.name == name }
        saveImportedPlaylists()
        playlists.removeAll { $0.name == name }
        if let sel = selectedSong, playlists.allSatisfy({ !$0.songs.contains(where: { $0.id == sel.id }) }) {
            selectedSong = playlists[0].songs.first
        }
    }

    // MARK: 废纸篓操作（仅单曲删除进入）
    /// 单曲删除 → 移入废纸篓（My Songs / 导入组）。内置 Classic Jazz 不经过这里。
    private func moveSongToTrash(_ song: JazzSong, from playlist: JazzPlaylist) {
        let sourceName = playlist.name
        if let pi = playlists.firstIndex(where: { $0.id == playlist.id }) {
            playlists[pi].songs.removeAll { $0.id == song.id }
        }
        if sourceName == mySongsPlaylistName {
            savePlaylists()
        } else if let ii = importedPlaylists.firstIndex(where: { $0.name == sourceName }),
                  let pi = playlists.firstIndex(where: { $0.name == sourceName }) {
            importedPlaylists[ii].songs = playlists[pi].songs
            saveImportedPlaylists()
        }
        let key = dedupKey(for: song)
        if !trashItems.contains(where: { dedupKey(for: $0.song) == key }) {
            trashItems.insert(TrashItem(song: song, sourcePlaylist: sourceName), at: 0)
            saveTrash()
        }
        if let sel = selectedSong, sel.id == song.id {
            selectedSong = playlists[0].songs.first
        }
    }

    /// 清空 My Songs（Demo 保留在第一位），其余单曲全部移入废纸篓
    private func clearMySongsToTrash() {
        guard playlists.indices.contains(0), playlists[0].songs.count > 1 else { return }
        let userSongs = Array(playlists[0].songs.dropFirst())
        for s in userSongs {
            let key = dedupKey(for: s)
            if !trashItems.contains(where: { dedupKey(for: $0.song) == key }) {
                trashItems.append(TrashItem(song: s, sourcePlaylist: mySongsPlaylistName))
            }
        }
        playlists[0].songs = [JazzPlaylist.demoSong]
        savePlaylists()
        saveTrash()
        if let sel = selectedSong, !playlists[0].songs.contains(where: { $0.id == sel.id }) {
            selectedSong = playlists[0].songs.first
        }
    }

    /// 恢复废纸篓单曲到原组；原导入组已被整组删除时兜底回到 My Songs
    private func restoreTrashItem(_ item: TrashItem) {
        let key = dedupKey(for: item.song)
        var target = item.sourcePlaylist
        if target != mySongsPlaylistName, !playlists.contains(where: { $0.name == target }) {
            target = mySongsPlaylistName
        }
        if let pi = playlists.firstIndex(where: { $0.name == target }) {
            let exist = Set(playlists[pi].songs.map { dedupKey(for: $0) })
            if !exist.contains(key) {
                playlists[pi].songs.append(item.song)  // My Songs 的 Demo 恒为 [0]，追加在末尾
            }
            if target == mySongsPlaylistName {
                savePlaylists()
            } else if let ii = importedPlaylists.firstIndex(where: { $0.name == target }) {
                importedPlaylists[ii].songs = playlists[pi].songs
                saveImportedPlaylists()
            }
        }
        trashItems.removeAll { $0.id == item.id }
        saveTrash()
    }

    /// 废纸篓单曲永久删除
    private func permanentlyDeleteTrashItem(_ item: TrashItem) {
        trashItems.removeAll { $0.id == item.id }
        saveTrash()
    }

    /// 清空废纸篓（永久，不可恢复）
    private func emptyTrash() {
        trashItems.removeAll()
        saveTrash()
    }

    /// 文件导入结果
    private struct FileImportResult {
        var songs: [JazzSong]
        var error: String?
        var groupName: String? = nil
        /// 外部旋律 JSON 导入时携带的「标题|作曲家 → 原旋律」索引（仅本文件；iRealPro 导入为 nil）
        var externalMelodies: [String: [GeneratedMeasure]]? = nil
        /// [反复展开 v3] 原始未展开谱索引
        var externalRawMelodies: [String: [GeneratedMeasure]]? = nil
        /// [反复展开 v3] 反复记号注解索引
        var externalAnnotations: [String: [RepeatAnnotation]]? = nil
        /// [反复展开 v4] 展开映射表索引（仅本文件；iRealPro 为 nil）
        var externalMeasureMaps: [String: [Int]]? = nil
        /// MusicXML 成功导入后的说明（风格固定 / 速度）；其余导入为 nil
        var reportNote: String? = nil
    }

    /// Documents/ImportedMelodies：持久化外部导入的旋律 JSON（GeneratedMeasure 不可 Codable，
    /// 故存原始文件，启动时再解码建索引）。
    private static var externalMelodyDir: URL {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        return docs.appendingPathComponent("ImportedMelodies", isDirectory: true)
    }

    private static func persistExternalMelodyFile(data: Data, name: String) {
        let dir = externalMelodyDir
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let safe = name.replacingOccurrences(of: "/", with: "_").replacingOccurrences(of: ":", with: "_")
        try? data.write(to: dir.appendingPathComponent("\(safe).json"), options: .atomic)
    }

    // MARK: - 孤儿文件清理（启动时回收 ImportedMelodies 中无引用的文件）
    /// 待判定文件的内容快照（IO 层产出，纯函数消费）
    private struct MelodyFileSnapshot {
        let fileName: String
        let library: BuiltinClassicLibrary?
    }

    /// 纯决策：返回应删除的文件名，无副作用。
    /// 解码失败(library=nil)保守保留；库内任一首歌 key 命中引用集则整文件保留（库粒度）；
    /// 库内所有歌 key 都不命中才判孤儿。取 key 用 normalizedSongKey，等价 dedupKey(for: bs.song)。
    private static func orphanFileNames(snapshots: [MelodyFileSnapshot],
                                       referencedKeys: Set<String>) -> [String] {
        var result: [String] = []
        for snap in snapshots {
            guard let lib = snap.library else { continue }   // 解码失败：保守保留，下次启动再试
            let isReferenced = lib.songs.contains {
                referencedKeys.contains(Self.normalizedSongKey(title: $0.song.title, composer: $0.song.composer))
            }
            if !isReferenced { result.append(snap.fileName) }
        }
        return result
    }

    /// 一次性标志：@State 由 SwiftUI 托管、跨 struct 重建保持，避免重复扫描
    @State private var didRunOrphanCleanup = false
    /// 删除失败统一日志（Release 仍输出，Console.app 可按 subsystem/category 检索）
    private static let orphanLogger = Logger(subsystem: Bundle.main.bundleIdentifier ?? "realimpro",
                                            category: "orphan-cleanup")

    /// 启动后台清理。引用快照在后台通过 main.sync 紧邻目录扫描获取，与扫描时刻对齐，消除 TOCTOU 误删。
    private func cleanupOrphanedMelodyFiles() {
        guard !didRunOrphanCleanup else { return }
        didRunOrphanCleanup = true
        DispatchQueue.global(qos: .utility).async {
            // 后台线程（非主线程）main.sync 回主线程读最新 playlists/trash，与 UI 更新串行，无死锁
            let referencedKeys: Set<String> = DispatchQueue.main.sync {
                var keys = Set<String>()
                for pl in playlists { keys.formUnion(pl.songs.map { dedupKey(for: $0) }) }
                keys.formUnion(trashItems.map { dedupKey(for: $0.song) })  // 废纸篓算引用，保证可恢复
                return keys
            }
            let dir = Self.externalMelodyDir
            guard let files = try? FileManager.default.contentsOfDirectory(at: dir,
                      includingPropertiesForKeys: nil) else { return }
            var snapshots: [MelodyFileSnapshot] = []
            for f in files where f.pathExtension.lowercased() == "json" {
                let lib: BuiltinClassicLibrary? = {
                    guard let data = try? Data(contentsOf: f) else { return nil }
                    return try? BuiltinMelodyLibrary.load(from: data)
                }()
                snapshots.append(MelodyFileSnapshot(fileName: f.lastPathComponent, library: lib))
            }
            let orphans = Self.orphanFileNames(snapshots: snapshots, referencedKeys: referencedKeys)
            var removed = 0, failed = 0
            for name in orphans {
                do {
                    try FileManager.default.removeItem(at: dir.appendingPathComponent(name))
                    removed += 1
                } catch {
                    failed += 1
                    Self.orphanLogger.error("删除失败 \(name, privacy: .public): \(error.localizedDescription, privacy: .public)")
                }
            }
            dprint("🧹 ImportedMelodies 孤儿清理：删 \(removed)，失败 \(failed)")
        }
    }

    /// 从文件 URL 读取并解析（后台线程）：.json 走旋律库解码器；其余走 iReal Pro 解析
    private static func importFromFile(url: URL) -> FileImportResult {
        let didAccess = url.startAccessingSecurityScopedResource()
        defer { if didAccess { url.stopAccessingSecurityScopedResource() } }

        // —— 旋律 JSON 导入分支 ——
        if url.pathExtension.lowercased() == "json" {
            guard let data = try? Data(contentsOf: url) else {
                return FileImportResult(songs: [], error: NSLocalizedString("无法读取 JSON 文件。", comment: ""))
            }
            do {
                let lib = try BuiltinMelodyLibrary.load(from: data)
                var mel: [String: [GeneratedMeasure]] = [:]
                var rawMel: [String: [GeneratedMeasure]] = [:]
                var annMap: [String: [RepeatAnnotation]] = [:]
                for bs in lib.songs {
                    let key = Self.normalizedSongKey(title: bs.song.title, composer: bs.song.composer)
                    mel[key] = bs.melody
                    if let raw = bs.rawMelody { rawMel[key] = raw }
                    if let ann = bs.repeatAnnotations { annMap[key] = ann }
                }
                persistExternalMelodyFile(data: data, name: lib.name)
                return FileImportResult(songs: lib.playlist.songs, error: nil,
                                        groupName: lib.name, externalMelodies: mel,
                                        externalRawMelodies: rawMel, externalAnnotations: annMap)
            } catch {
                return FileImportResult(songs: [], error: NSLocalizedString("旋律 JSON 解析失败。", comment: ""))
            }
        }

        // —— MusicXML 导入分支 —— .mxl(压缩)二期；.musicxml 直接走；.xml 先嗅探 <score-partwise>
        let ext = url.pathExtension.lowercased()
        if ext == "mxl" {
            return FileImportResult(songs: [], error: NSLocalizedString(
                "暂不支持压缩的 .mxl 文件，请在“文件”App 中解压或另存为 .musicxml/.xml 后再导入。", comment: ""))
        }
        if ext == "musicxml" {
            guard let data = try? Data(contentsOf: url) else {
                return FileImportResult(songs: [], error: NSLocalizedString("无法读取文件。", comment: ""))
            }
            return Self.importMusicXML(data: data, url: url)
        }
        if ext == "xml", let data = try? Data(contentsOf: url) {
            let head = String(data: data.prefix(8192), encoding: .utf8) ?? ""
            if head.contains("score-partwise") {
                return Self.importMusicXML(data: data, url: url)
            }
            // 非 score-partwise 的 .xml：当作普通文本，继续走下面的 iReal Pro 解析
        }

        guard let content = try? String(contentsOf: url, encoding: .utf8) else {
            return FileImportResult(songs: [], error: NSLocalizedString("无法读取文件，请确认文件编码为 UTF-8。", comment: ""))
        }

        let parsed = IRealProParser.parseHTML(html: content)
        if parsed.isEmpty {
            return FileImportResult(songs: [], error: NSLocalizedString("文件中未找到有效的 iReal Pro 乐谱。", comment: ""))
        }

        let songs = parsed.map { IRealProParser.toJazzSong($0) }
        // 仅 1 首视为单曲（不带歌单名 → 进 My Songs）；多首才用文件名（去扩展名，如 ireal.txt -> "ireal"）做歌单名
        let groupName: String? = songs.count == 1 ? nil : url.deletingPathExtension().lastPathComponent
        return FileImportResult(songs: songs, error: nil, groupName: groupName)
    }

    /// MusicXML → 解码为曲库 → 落库 ImportedMelodies，返回带旋律索引的导入结果
    private static func importMusicXML(data: Data, url: URL) -> FileImportResult {
        let fallback = url.deletingPathExtension().lastPathComponent
        do {
            let json = try MusicXMLImporter.libraryForApp(data: data, fallbackTitle: fallback)
            let lib = try BuiltinMelodyLibrary.load(from: json)
            guard let first = lib.songs.first else {
                return FileImportResult(songs: [], error: NSLocalizedString("MusicXML 中未解析出有效乐曲。", comment: ""))
            }
            // 唯一文件名（标题|作曲家），重导覆盖、不同曲不互相覆盖
            let key = Self.normalizedSongKey(title: first.title, composer: first.composer)
            let safe = ("mx_" + key)
                .replacingOccurrences(of: "|", with: "_")
                .replacingOccurrences(of: "/", with: "_")
                .replacingOccurrences(of: ":", with: "_")
            persistExternalMelodyFile(data: json, name: safe)
            var mel: [String: [GeneratedMeasure]] = [:]
            var rawMel: [String: [GeneratedMeasure]] = [:]
            var annMap: [String: [RepeatAnnotation]] = [:]
            var mapDict: [String: [Int]] = [:]
            for bs in lib.songs {
                let key = Self.normalizedSongKey(title: bs.title, composer: bs.composer)
                mel[key] = bs.melody
                if let raw = bs.rawMelody { rawMel[key] = raw }
                if let ann = bs.repeatAnnotations { annMap[key] = ann }
                if let mm = bs.measureMap { mapDict[key] = mm }
            }
            let tempo = first.song.tempo
            let note = String(format: NSLocalizedString(
                "已导入《%@》。MusicXML 无可靠风格字段，伴奏统一按 Medium Swing（中等摇摆）处理；速度 %d BPM。原曲旋律与和弦可直接显示、播放与即兴。",
                comment: ""), first.title, tempo)
            return FileImportResult(songs: lib.playlist.songs, error: nil, groupName: nil,
                                    externalMelodies: mel, externalRawMelodies: rawMel,
                                    externalAnnotations: annMap, externalMeasureMaps: mapDict,
                                    reportNote: note)
        } catch let e as MusicXMLImportError {
            return FileImportResult(songs: [], error: e.description)
        } catch {
            return FileImportResult(songs: [], error: NSLocalizedString(
                "MusicXML 解析失败，请确认是单 Part 的 lead sheet（和弦+旋律）。", comment: ""))
        }
    }

    /// 处理文件导入结果：以命名歌单形式落库（同名合并去重），再决定提示
    private func handleImportResult(_ result: FileImportResult) {
        if let error = result.error, result.songs.isEmpty {
            fileImportError = error
            importReportNote = nil
            importedTotalCount = 0
            importSkippedCount = 0
            mixedAlertCount = 0
            showImportResultAlert = true
            return
        }

        fileImportError = nil
        importReportNote = result.reportNote

        // 外部旋律 JSON：旋律并入“来源歌单”作用域（iRealPro 导入为 nil，无操作）。
        // 归属与导入路由一致：单曲进 My Songs、多首进命名歌单；不再全局按曲名挂旋律。
        if let em = result.externalMelodies {
            let owner = result.songs.count == 1 ? mySongsPlaylistName : (result.groupName ?? mySongsPlaylistName)
            var inner = externalMelodies[owner] ?? [:]
            inner.merge(em) { (_, new) in new }
            externalMelodies[owner] = inner
            // [反复展开 v3] 平行写入原始谱 + 反复记号
            if let erm = result.externalRawMelodies {
                var rawInner = externalRawMelodies[owner] ?? [:]
                rawInner.merge(erm) { (_, new) in new }
                externalRawMelodies[owner] = rawInner
            }
            if let eann = result.externalAnnotations {
                var annInner = externalAnnotations[owner] ?? [:]
                annInner.merge(eann) { (_, new) in new }
                externalAnnotations[owner] = annInner
            }
            if let emap = result.externalMeasureMaps {
                var mapInner = externalMeasureMaps[owner] ?? [:]
                mapInner.merge(emap) { (_, new) in new }
                externalMeasureMaps[owner] = mapInner
            }
        }

        let outcome = importSongsUnified(result.songs, proposedName: result.groupName)
        importSkippedCount = outcome.skipped
        importedTotalCount = outcome.newSongs.count
        mixedAlertCount = outcome.newSongs.filter { $0.hasMixedTimeSignature }.count

        let hasMixed = mixedAlertCount > 0
        let hasSkipped = importSkippedCount > 0
        let hasNew = importedTotalCount > 0
        showImportResultAlert = hasMixed || hasSkipped || !hasNew || (importReportNote != nil)
    }

    // MARK: - Lick Collection B1

    /// 进入 Lick 编辑器前停止主曲回放并复位主曲传输 UI（不清 generatedSolo /
    /// 歌单 / 主曲数据；退出编辑器后不自动恢复播放）。host 经 onWillEnterEditor 回调。
    private func resetMainTransportForLick() {
        // [MET-1a] 进 Lick 的可靠出口（host 嵌在 body，Pad onDisappear 不保证触发）：先停节拍器。
        MetronomeEngine.shared.stop()
        JazzMidiPlayer.shared.stop()
        isPlaying = false
        isPaused = false
        playingNoteId = ""
        activeMidiNotes = []
        startMeasureIndex = 0
    }

    // MARK: - [Lick Collection] 歌单接入

    /// 内置 demo 播种标志；仅在内置文档全部落盘后置位（防复活）。
    private static let lickBuiltinDemoSeededKey = "lickBuiltinDemoSeeded_v3"

    private func installLickPlaylistIfNeeded() {
        let stored = lickStore.loadSongs()
        lickSongs = stored
        if !UserDefaults.standard.bool(forKey: Self.lickBuiltinDemoSeededKey) {
            seedBuiltinLickDemos()
        }
        reconcileLickPlaylistIntoMemory()
    }

    /// 版本回填播种随包内置 Lick demo：内置资产跟随包内最新版，命中已有 UUID 也用包内文档覆盖。
    /// 顺序：先落源文档成功 → 再 mapper（固定 revision 1）→ 再 upsert；任一落盘失败不置位，下次启动幂等重试。
    /// 用户自存 Lick（UUID 不在内置集合）不进本循环，不受影响。
    private func seedBuiltinLickDemos() {
        guard let docs = try? BuiltinLickDemoLoader.documents() else {
            os_log("⚠️ [Lick] 内置 demo 资源解码失败，本次不播种")
            return
        }
        var persisted = true
        for doc in docs {
            // C3 顺序：先落源文档，成功后再出条目；失败不覆盖旧条目。
            guard (try? lickStore.saveDocument(doc)) != nil,
                  let song = try? LickScoreToPlaylistMapper.song(from: doc, revision: 1) else {
                os_log("⚠️ [Lick] 内置 demo 落盘失败: %{public}@", doc.title)
                persisted = false
                continue
            }
            lickSongs = lickStore.upsert(song)
        }
        if persisted {
            UserDefaults.standard.set(true, forKey: Self.lickBuiltinDemoSeededKey)
        }
    }

    /// 把 lickSongs 同步进内存 playlists（展示 + 旋律 owner 命中）；已存在同名组原位刷新，不重排。
    private func reconcileLickPlaylistIntoMemory() {
        let group = JazzPlaylist(name: lickPlaylistName, songs: lickSongs)
        if let idx = playlists.firstIndex(where: { $0.name == lickPlaylistName }) {
            playlists[idx] = group
        } else {
            // Lick Collection 固定排在歌单末尾（My Songs / 内置组 / 导入组之后）
            let insertAt = playlists.count
            playlists.insert(group, at: insertAt)
        }
    }

    /// 启动时用 adapter 现算 Lick 旋律索引；独立于导入目录读取成败（C2）。
    /// Lick 旋律进主谱前复用 TradingNoteTagger 打四色分类标签（和弦音/色彩/趋近/外音），
    /// 与 solo/Trading 链路同一套 tagger；纯函数、瞬态、不进持久化。
    private static func taggedLickMeasures(for document: LickEditorDocument) -> [GeneratedMeasure]? {
        guard let raw = try? LickPlaybackAdapter.measures(for: document) else { return nil }
        return TradingNoteTagger.tag(raw)
    }

    private func rebuildLickMelodiesIntoIndex() {
        // 先清空本歌单旧标题键，避免回填/改名后残留旧旋律键。
        externalMelodies[lickPlaylistName] = nil
        externalRawMelodies[lickPlaylistName] = nil
        externalAnnotations[lickPlaylistName] = nil
        externalMeasureMaps[lickPlaylistName] = nil
        for song in lickSongs {
            guard let doc = lickStore.loadDocument(id: song.lickDocumentID ?? song.id) else {
                os_log("⚠️ [Lick] 缺源文档: %{public}@", song.title)
                continue
            }
            guard let measures = Self.taggedLickMeasures(for: doc) else { continue }
            let key = SongDedupKey.normalized(title: song.title, composer: song.composer)
            var inner = externalMelodies[lickPlaylistName] ?? [:]
            inner[key] = measures
            externalMelodies[lickPlaylistName] = inner
        }
    }

    /// Save 提交事务（N2 时序；throws 不半提交）。
    private func submitLickToCollection(_ document: LickEditorDocument) -> Bool {
        let oldSong = lickStore.song(byDocumentID: document.id)
        let oldRevision = oldSong?.lickRevision ?? 0
        let oldKey = oldSong.map { SongDedupKey.normalized(title: $0.title, composer: $0.composer) }

        // C1 提交前一次性规范化署名：草稿期允许临时空串（reducer 不实时回退），
        // 落库/入条目前 trim 首尾空白，空串回退默认；不回写模型结构、不进去重键计算。
        var document = document
        let trimmedComposer = document.composer.trimmingCharacters(in: .whitespacesAndNewlines)
        document.composer = trimmedComposer.isEmpty ? LickBlankLickSpec.defaultComposer : trimmedComposer

        guard let measures = Self.taggedLickMeasures(for: document) else {
            os_log("⚠️ [Lick] adapter 重算旋律失败，未提交: %{public}@", document.title)
            return false
        }

        let newSong: JazzSong
        do {
            newSong = try LickScoreToPlaylistMapper.song(from: document, revision: oldRevision + 1)
        } catch {
            os_log("⚠️ [Lick] 和声映射失败，未提交: %{public}@", error.localizedDescription)
            return false
        }

        let newKey = SongDedupKey.normalized(title: newSong.title, composer: newSong.composer)

        // C3：先存源文档成功，再动内存键与条目，避免磁盘失败时半提交。
        do { try lickStore.saveDocument(document) } catch {
            os_log("⚠️ [Lick] 源文档保存失败，未提交条目: %{public}@", error.localizedDescription)
            return false
        }

        var inner = externalMelodies[lickPlaylistName] ?? [:]
        if let oldKey = oldKey, oldKey != newKey { inner.removeValue(forKey: oldKey) }
        inner[newKey] = measures
        externalMelodies[lickPlaylistName] = inner
        if let oldKey = oldKey, oldKey != newKey {
            externalRawMelodies[lickPlaylistName]?.removeValue(forKey: oldKey)
            externalAnnotations[lickPlaylistName]?.removeValue(forKey: oldKey)
            externalMeasureMaps[lickPlaylistName]?.removeValue(forKey: oldKey)
        }

        let refreshed = lickStore.upsert(newSong)
        lickSongs = refreshed
        reconcileLickPlaylistIntoMemory()

        selectedSong = newSong
        return true
    }

    /// 回编：载入源文档并经 Host binding 打开编辑器。
    private func editLickSong(_ song: JazzSong) {
        guard let id = song.lickDocumentID,
              let doc = lickStore.loadDocument(id: id) else {
            os_log("⚠️ [Lick] 回编缺文档: %{public}@", song.title)
            return
        }
        pendingLickEdit = doc
    }

    /// 删除 Lick 条目：清四字典键 + Store 删条目与源文档；不进废纸篓。
    private func deleteLickSong(_ song: JazzSong) {
        // C5：一期条目均带 lickDocumentID；兜底 song.id 仅防御。
        let id = song.lickDocumentID ?? song.id
        let key = SongDedupKey.normalized(title: song.title, composer: song.composer)
        externalMelodies[lickPlaylistName]?.removeValue(forKey: key)
        externalRawMelodies[lickPlaylistName]?.removeValue(forKey: key)
        externalAnnotations[lickPlaylistName]?.removeValue(forKey: key)
        externalMeasureMaps[lickPlaylistName]?.removeValue(forKey: key)
        lickStore.delete(id: id)
        lickSongs = lickStore.loadSongs()
        reconcileLickPlaylistIntoMemory()
        if let sel = selectedSong, sel.id == song.id {
            selectedSong = lickSongs.first
        }
    }

    /// Lick 编辑器门面视图（抽为属性，避免巨型 body 内联构造触发类型推断超时）。
    private var lickEditorHost: some View {
        LickEditorHost(
            viewModel: lickEditorViewModel,
            transport: JazzMidiPlayer.shared,
            onDismiss: { },
            styleRawValue: selectedStyle.rawValue,
            onWillEnterEditor: { resetMainTransportForLick() },
            initialInstrument: soloInstrument,
            onSaveToCollection: { doc in
                if submitLickToCollection(doc) {
                    // 入库成功后清掉对应草稿残留；回编已有条目时草稿目录无此文件，删除安全返回。
                    lickEditorViewModel.deleteDraft(id: doc.id)
                }
            },
            showWizard: $showNewLickWizard,
            pendingEditDocument: $pendingLickEdit
        )
    }

    /// 从 irealb:// 链接提取歌单名：=== 分隔的第一段若不是一首合法歌曲（字段不足）即为歌单名
    private func playlistName(fromIRealURL urlString: String) -> String? {
        var s = urlString
            .replacingOccurrences(of: "irealb://", with: "")
            .replacingOccurrences(of: "irealbook://", with: "")
        s = s.removingPercentEncoding ?? s
        guard let first = s.components(separatedBy: "===").first else { return nil }
        // 一首合法歌曲段至少含 title=composer=style=key=music 共 4 个以上 '='
        if first.filter({ $0 == "=" }).count >= 4 { return nil }
        let n = first.trimmingCharacters(in: .whitespacesAndNewlines)
        return n.isEmpty ? nil : n
    }

    /// 处理 URL Scheme 导入 (irealb:// 或 irealbook://)
    private func handleURLImport(_ url: URL) {
        let urlString = url.absoluteString
        guard urlString.hasPrefix("irealb://") || urlString.hasPrefix("irealbook://") else { return }

        isLoadingFile = true
        DispatchQueue.global(qos: .userInitiated).async {
            let parsed = IRealProParser.parsePlaylist(url: urlString)
            let songs = parsed.map { IRealProParser.toJazzSong($0) }
            let groupName = self.playlistName(fromIRealURL: urlString)

            DispatchQueue.main.async {
                isLoadingFile = false
                if songs.isEmpty {
                    handleImportResult(FileImportResult(
                        songs: [],
                        error: NSLocalizedString("Failed to parse iReal Pro link.", comment: "")
                    ))
                } else {
                    handleImportResult(FileImportResult(songs: songs, error: nil, groupName: groupName))
                }
            }
        }
    }

    @State private var showImportSheet = false
    @State private var showImportResultAlert = false
    @State private var importSkippedCount = 0
    @State private var mixedAlertCount = 0
    @State private var importedTotalCount = 0
    @State private var showFilePicker = false        // 🌟 系统文件选择器
    @State private var isLoadingFile = false         // 🌟 文件导入 loading
    // Lick Collection B1：仅 iPad 暴露空白草稿向导与全屏编辑器；不进入主曲/歌单状态。
    @State private var showNewLickWizard = false
    @StateObject private var lickEditorViewModel = LickEditorViewModel()
    /// [Lick Collection] 持久化边界（条目 UserDefaults + 源文档目录）。
    private let lickStore = LickCollectionStore()
    /// [Lick Collection] 内存内条目（独立于 playlists[0]/imported；展示组由 reconcile 同步进内存 playlists）。
    @State private var lickSongs: [JazzSong] = []
    /// [Lick Collection] 待回编文档（binding 传给 Host 驱动 cover）。
    @State private var pendingLickEdit: LickEditorDocument? = nil
    /// 旋律字典 owner 键：跟随运行时本地化组名（外审 N1）。"lick" 仅作逻辑标识，不当字典键。
    private var lickPlaylistName: String {
        NSLocalizedString("Lick Collection", comment: "")
    }
    @State private var fileImportError: String? = nil // 🌟 文件级错误消息
    @State private var importReportNote: String? = nil // MusicXML 成功导入说明（风格/速度）
    @State private var showFileReadError = false     // 文件选择器物化失败（iCloud 未下载等）
    @State private var playlists: [JazzPlaylist] = PadRootView.loadPlaylists()
    @State private var importedPlaylists: [JazzPlaylist] = PadRootView.loadImportedPlaylists()
    @State private var selectedPlaylistIndex = 0

    // MARK: - 内置 Classic Jazz（公共领域80首，Bundle 加载；加载失败为 nil 时该功能整体优雅缺席）
    @State private var builtinLibrary: BuiltinClassicLibrary? = PadRootView.loadBuiltinLibrary()
    // [Practice] 内置练习曲集（12 首经典和声走向，固定不可隐藏）
    @State private var practiceLibrary: BuiltinPracticeLibrary? = PadRootView.loadPracticeLibrary()
    // [For Soloist] 内置大师适配曲集（11 首纯和弦骨架，固定不可隐藏，无 Bundle 依赖）
    @State private var forSoloistLibrary: BuiltinForSoloistLibrary? = PadRootView.loadForSoloistLibrary()
    // [Jazz Standards] 内置标准曲纯和弦骨架（99 首，固定不可隐藏/不可删，随包 JSON）
    @State private var standardsLibrary: BuiltinStandardsLibrary? = PadRootView.loadStandardsLibrary()

    /// For Soloist 歌曲 id → 大师友好名（供 SidebarView 区分同名版本）
    private var soloistMasterMap: [UUID: String] {
        guard let lib = forSoloistLibrary else { return [:] }
        var map: [UUID: String] = [:]
        for e in lib.entries {
            if let d = SoloistResourceDirectory.descriptor(for: e.resource) {
                map[e.song.id] = d.displayName
            }
        }
        return map
    }
    // [For Soloist 联动] 进入该歌单前用户的全局资源原值；nil=当前不在 For Soloist 上下文中
    @State private var savedResourceBeforeSoloist: String? = nil
    /// 外部导入旋律索引（来自 Documents/ImportedMelodies，启动重建）：
    /// [来源歌单名: [标题|作曲家(小写): 旋律]]；旋律只在其来源歌单内命中，不跨歌单串
    @State private var externalMelodies: [String: [String: [GeneratedMeasure]]] = [:]
    /// [反复展开 v3] 原始未展开谱索引（与 externalMelodies 同构）
    @State private var externalRawMelodies: [String: [String: [GeneratedMeasure]]] = [:]
    /// [反复展开 v3] 反复记号注解索引
    @State private var externalAnnotations: [String: [String: [RepeatAnnotation]]] = [:]
    /// [反复展开 v4] 展开映射表索引（与 externalAnnotations 同构）
    @State private var externalMeasureMaps: [String: [String: [Int]]] = [:]
    // 整组隐藏记录（按组名）；内置组每次启动由 Bundle 重建，故用 UserDefaults 持久化“隐藏”
    @State private var hiddenBuiltinPlaylistNames: Set<String> = Set(UserDefaults.standard.stringArray(forKey: "hiddenBuiltinPlaylistNames") ?? [])
    // 内置单曲删除记录（稳定键 = 标题|作曲家，不用易变的 UUID）
    @State private var hiddenBuiltinSongKeys: Set<String> = Set(UserDefaults.standard.stringArray(forKey: "hiddenBuiltinSongKeys") ?? [])
    // 废纸篓（My Songs / 导入组的单曲删除先进入这里，可恢复；内置组不进）
    @State private var trashItems: [TrashItem] = PadRootView.loadTrash()
    // 当前是否正显示“内置原曲旋律”（仅用于此状态下禁用转调；非界面标签）
    @State private var isShowingBuiltinMelody = false

    // 音域范围
    @State private var lowNoteMidi: Int = 60    // 最低音 MIDI（默认 C4，中央C）
    @State private var highNoteMidi: Int = 81   // 最高音 MIDI（默认 A5）
    
    // 钢琴键盘高亮的音符（MIDI 编号集合）
    @State private var activeMidiNotes: Set<Int> = []
    
    // 追踪播放游标 ID 以及曲谱更新版本
    @State private var playingNoteId: String = ""
    @State private var soloVersion: UUID = UUID()
    @State private var hasGeneratedSolo: Bool = false // 🌟 区分屏幕上当前是“骨架谱”还是“真实的 Solo”
   @State private var isGenerating: Bool = false       // 🌟 P0-1: 生成中状态（防重入 + 转圈遮罩）
   @State private var generationTask: Task<Void, Never>? // 🌟 P0-1: 后台生成任务句柄（离开页面/切歌时可取消）

    // 🌟 新增：播放状态机与跳转锚点
    @State private var isPlaying: Bool = false
    @State private var isPaused: Bool = false
    /// 当前播放器内 playTask 启动时对应的标签：true=Original 原旋律，false=Solo 即兴。
    /// 用于 resume 前核对：标签已切说明 playTask 属于旧源，不能直接恢复，须按当前源重新播放。
    @State private var taskSourceIsOriginal: Bool = true
    @State private var startMeasureIndex: Int = 0

    // MARK: [M2-10] 统一传输态（普通播放 / Trading 共用三键）
    /// 当前是否处于 Trading 组
    private var isTradingGroup: Bool { selectedAlgorithmGroup == .trading }
    /// 传输是否处于"运行"态（用于播放键置灰）
    private var transportActive: Bool {
        // [fix157] Trading 下活动源有两种：会话（coordinator）或结束态普通回放（isPlaying）。
        // 补 isPaused：回放暂停时 V-3 会把 isPlaying 置 false，需靠 isPaused 保持停止键可点（对齐 §1 矩阵）。
        // [TopBarFix] 非 Trading 链路也加 isPaused，保证暂停后停止键可点（与 Trading 对齐）
        isTradingGroup
            ? (tradingCoordinator.isRunning || isPlaying || isPaused)
            : (isPlaying || isPaused)
    }
    /// 传输是否正在发声（未暂停，用于暂停键可用）
    private var transportAudible: Bool {
        isTradingGroup
            ? ((tradingCoordinator.isRunning && !tradingCoordinator.isPaused)
               || (isPlaying && !isPaused))
            : (isPlaying && !isPaused)
    }

    // MARK: [Repeat #128] 普通播放多遍源构造
    /// 按当前 repeatCount 构造普通播放的 solo，并同步逐音高亮所需的多遍状态。
    /// - 1X：完全走原路径，不写多遍状态（基准零变化），并清掉可能残留的多遍数据；
    /// - worker 已生成且遍数恰好匹配当前 repeatCount：复用其每遍独立即兴；
    /// - 否则（纯伴奏/未生成直接播放，或临时改了 repeatCount）：把 displayedMeasures 复制 N 遍拼接。
    @discardableResult
    private func makeRepeatPlayback() -> [GeneratedMeasure] {
        let passes = max(1, repeatCount)
        let perRepeat = displayedMeasures.count

        if passes <= 1 {
            playbackMeasures = []
            measuresPerRepeat = 0
            generatedSoloRepeats = []
            currentRepeatIndex = 0
            return displayedMeasures
        }

        // [Repeat 源隔离 20261209] worker 多遍独立即兴缓存只归属 Solo 标签：
        // 仅 Solo 源、且遍数/小节数匹配才复用；Original 原旋律重复 N 遍一律不复用，
        // 否则小节数相同时会把生成时的 Solo 多遍缓存回放成 Original（2X 串音根因，日志 2940/618 取证）。
        if !showOriginalMelody,
           measuresPerRepeat == perRepeat, playbackMeasures.count == passes * perRepeat {
            currentRepeatIndex = 0
            return playbackMeasures
        }

        // 当前显示源复制 N 遍拼接
        let repeated = (0..<passes).flatMap { _ in displayedMeasures }

        if showOriginalMelody {
            // Original：同一份原旋律重复 N 遍，局部拼接即可；不写 Solo 的 worker 多遍缓存
            // （playbackMeasures/measuresPerRepeat/generatedSoloRepeats 保留 Solo 生成结果），
            // 避免原旋律副本覆盖每遍独立即兴，也避免切回 Solo 时误复用 orig 缓存。
            currentRepeatIndex = 0
            return repeated
        }

        // Solo：写 worker 多遍缓存（每遍独立即兴 / 单遍复制）
        playbackMeasures = repeated
        measuresPerRepeat = perRepeat
        generatedSoloRepeats = Array(repeating: displayedMeasures, count: passes)
        currentRepeatIndex = 0
        return repeated
    }

    // MARK: - [M-E1a] MIDI 导出

    /// 导出基础可用条件：有谱、非生成中、Trading 会话未运行。
    /// 播放/暂停中不禁用——导出走只读纯展开（RepeatExportExpander），不写任何播放/Repeat 状态。
    private var exportActionsAllowed: Bool {
        !displayedMeasures.isEmpty
        && !isGenerating
        && !tradingCoordinator.isRunning
    }

    /// 各格式独立重入态；Menu 在任一导出 busy 时整体显示进度并禁用。
    private var midiExportAllowed: Bool { exportActionsAllowed && !isExportingMIDI }
    private var xmlExportAllowed: Bool { exportActionsAllowed && !isExportingXML }

    private func performMIDIExport() {
        guard midiExportAllowed else { return }
        // 不调用 makeRepeatPlayback()：它会写 playbackMeasures/generatedSoloRepeats 并归零遍索引。
        let expansion = RepeatExportExpander.expand(
            displayed: displayedMeasures,
            passes: repeatCount,
            showOriginalMelody: showOriginalMelody,
            playbackMeasures: playbackMeasures,
            measuresPerRepeat: measuresPerRepeat
        )
        let measures = expansion.measures
        guard !measures.isEmpty else { return }

        isExportingMIDI = true
        let bpm = Double(tempo)
        let style = selectedStyle.rawValue
        let title = selectedSong?.title ?? "Untitled"

        // 数据量为单曲目量级，同步纯生成即可（外审允许 MainActor 计算并显示 busy）；
        // 不调用 play/stop、不清 LiveKeys/Roll、不改 Repeat 与播放头。
        do {
            let payload = try MIDIExportBuilder.makeMIDI(
                measures: measures,
                bpm: bpm,
                style: style
            )
            #if DEBUG
            print("[M-E1a] MIDI export measures=\(payload.measureCount) " +
                  "solo=\(payload.soloCount) piano=\(payload.pianoCount) " +
                  "bass=\(payload.bassCount) drum=\(payload.drumCount) " +
                  "workerCache=\(expansion.usedWorkerCache) bytes=\(payload.data.count)")
            #endif
            midiExportBaseName = ExportFilename.baseName(title: title)
            midiExportDocument = ExportMIDIDocument(data: payload.data)
            isExportingMIDI = false
            showMIDIExporter = true
        } catch {
            isExportingMIDI = false
            midiExportErrorMessage = error.localizedDescription
            showMIDIExportError = true
        }
    }

    // [M-E1b] MusicXML lead sheet 导出（仅旋律+和弦；Repeat 只读展开；不碰播放/Repeat/高亮状态）。
    private func performMusicXMLExport() {
        guard xmlExportAllowed else { return }

        let expansion = RepeatExportExpander.expand(
            displayed: displayedMeasures,
            passes: repeatCount,
            showOriginalMelody: showOriginalMelody,
            playbackMeasures: playbackMeasures,
            measuresPerRepeat: measuresPerRepeat
        )
        let measures = expansion.measures
        guard !measures.isEmpty else { return }

        isExportingXML = true
        let title = selectedSong?.title ?? "Untitled"
        let composer = selectedSong?.composer ?? ""
        let key = selectedKey
        let timeSignature = selectedSong?.timeSignature
        let mixedMeter = selectedSong?.hasMixedTimeSignature ?? false

        do {
            let payload = try LeadSheetMusicXMLExporter.export(
                measures: measures,
                title: title,
                composer: composer,
                selectedKey: key,
                songTimeSignature: timeSignature,
                songMixedMeter: mixedMeter,
                passes: expansion.passes,
                usedWorkerCache: expansion.usedWorkerCache
            )
            #if DEBUG
            let report = payload.report
            print("[M-E1b] XML export measures=\(report.measureCount) atoms=\(report.atomCount) " +
                  "harmonies=\(report.harmonyCount) ties=\(report.tieCount) " +
                  "graces=\(report.graceCount) passes=\(report.passes) " +
                  "workerCache=\(report.usedWorkerCache) bytes=\(payload.data.count)")
            for warning in report.warnings {
                print("[M-E1b][warn] \(warning)")
            }
            #endif

            xmlExportBaseName = ExportFilename.baseName(title: title)
            xmlExportDocument = ExportMusicXMLDocument(data: payload.data)
            isExportingXML = false
            showXMLExporter = true
        } catch {
            isExportingXML = false
            xmlExportErrorMessage = error.localizedDescription
            showXMLExportError = true
        }
    }

    // MARK: - 设置面板开关
    @State private var showSettings = false
    
    // MARK: - 🎵 算法分组 & 选择（顶部栏专用）
    // [旧码封存 P2] @State private var selectedAlgorithmGroup: ImproAlgorithmGroup = .basic
    @State private var selectedAlgorithmGroup: ImproAlgorithmGroup = .grammar   // [P2] 默认 Grammar；下一行 selectedAlgorithm 默认 .chordExercise 即第一个免费基础语法
    // [C13-Restore] Grammar 选择跨启动恢复（仅 Grammar 算法；非法/Learning 回退 Chord+App）。
    @State private var selectedAlgorithm: ImproAlgorithmType =
        SoloInstrumentStartup.storedGrammarAlgorithm() ?? .chordExercise
    // [专题13] Solo 主音色唯一真相源（默认 Tenor Sax 与现状一致）。
    // 手动下拉与两个 Grammar File 自动联动都只改这个值；onChange 单一执行点负责切换采样器。
    // [C13-Restore] 冷启动按 Soloist 开关 → Grammar 大师 → Tenor 同源裁决；运行时仍由 onChange 切换。
    @State private var soloInstrument: SoloInstrument = SoloInstrumentStartup.initialInstrument()
    // Soloist 大师选择（与 ModeSettingsCard 同一 AppStorage，可被 onChange 监听以联动乐器）
    @AppStorage(SoloistResourceDirectory.selectedResourceKey)
    private var selectedSoloistResource = SoloistResourceDirectory.defaultResource
    // Use Soloist 开关（与设置卡同一 AppStorage），用于进入/退出 Soloist 时联动乐器
    @AppStorage(FaithfulSettings.enabledKey) private var useSoloistEnabled = false
    // [P2.1 20261009] 各链路算法选中记忆槽（Learning⇄Grammar 往返保留各自选中）：
    //   Grammar 槽默认第一个免费基础语法；Learning 槽默认 Combination；Guide 组无算法列表不记忆。
    // [C13-Restore] Grammar 分槽与启动恢复值一致，首次切组往返不丢。
    @State private var lastGrammarAlgorithm: ImproAlgorithmType =
        SoloInstrumentStartup.storedGrammarAlgorithm() ?? .chordExercise
    @State private var lastLearningAlgorithm: ImproAlgorithmType = .combination
    // [旧码封存 P1 20261009] @State private var selectedGuidePreset: GuideLinePreset = .smooth  // Guide 组四档线条
    // [P1] 四预设废弃 → 三参数自由组合 + 可参数化音域；出厂值逐参数=旧 Smooth（0/"1"/240/60/79）
    @State private var showModeSettings: Bool = false

    // [P2.3b] 设置卡改为自定义居中紧凑卡片（从系统 .sheet 迁出）；拆成独立子视图，避免 body 单表达式过大导致类型检查超时
    @ViewBuilder private var modeSettingsOverlay: some View {
        if showModeSettings {
            // [竖屏空白修复] 在 overlay 层读安全区内实测高度，算出滚动区上限后传入卡片；
            // 卡片保持紧凑，居中与遮罩点击均沿用现有结构，不依赖 GeometryReader 的默认对齐。
            GeometryReader { proxy in
                // 标题栏固定 52（ModeSettingsCard）+ Divider 约 1 = 53
                let maxScrollHeight = max(0, proxy.size.height - 53)
                ZStack {
                    settingsDimmingLayer
                    settingsCardLayer(maxScrollHeight: maxScrollHeight)
                }
                .zIndex(10)
            }
        }
    }
    private var settingsDimmingLayer: some View {
        Color.black.opacity(0.4)
            .ignoresSafeArea()
            .onTapGesture {
                withAnimation(.easeInOut(duration: 0.22)) { showModeSettings = false }
            }
    }
    private func settingsCardLayer(maxScrollHeight: CGFloat) -> some View {
        ModeSettingsCard(
            group: selectedAlgorithmGroup,
            options: currentAlgorithmList,
            selectedAlgorithm: $selectedAlgorithm,
            guideDirection: $guideDirection,
            guideStartDegree: $guideStartDegree,
            guideMaxDuration: $guideMaxDuration,
            guideLow: $guideLow,
            guideHigh: $guideHigh,
            pendingMasterAlgorithm: $pendingMasterAlgorithm,
            showPaywall: $showPaywall,
            iapManager: iapManager,
            coordinator: tradingCoordinator,
            faithfulContext: selectedSong.map { FaithfulPreview.context(for: $0) },
            maxScrollHeight: maxScrollHeight,
            onClose: {
                withAnimation(.easeInOut(duration: 0.22)) { showModeSettings = false }
            }
        )
        .padding(.horizontal, 24)
        .shadow(color: .black.opacity(0.25), radius: 24, x: 0, y: 12)
        .transition(.opacity.combined(with: .scale(scale: 0.96, anchor: .center)))
    }

    @State private var guideDirection: Int = 0          // Direction：0=No Preference（@State，不跨启动，同旧预设）
    @State private var guideStartDegree: String = "1"   // Start on Scale Degree（@State，不跨启动）
    @State private var guideMaxDuration: Int = 240      // Max Note Duration：240=Half（@State，不跨启动）
    // [P1 补充 20261009] Range 跨启动持久化（用户拍板）：标准 Int 键，默认仍 60/79；Binding 语义与 @State 一致
    @AppStorage("guideLowMidi") private var guideLow: Int = 60   // Range 最低音（持久化）
    @AppStorage("guideHighMidi") private var guideHigh: Int = 79 // Range 最高音（持久化）
    @AppStorage("transformEnabled") private var enableTransform: Bool = false  // [Hunk10] 调音台圆点，默认关
    @AppStorage("transformMusician") private var selectedTransformMusician: String = TransformMusicianRegistry.defaultMusician  // [Hunk10] guide/grammar 两链共用，默认 My
    @AppStorage("guideColorEnabled") private var guideColorEnabled: Bool = false  // [Guide 双色彩 20261002] 现＝Guide「加花色彩 ✧」，TRANSFORM 点亮才生效，默认关
    @AppStorage("guideLineColorEnabled") private var guideLineColorEnabled: Bool = false  // [Guide 双色彩 20261002] Guide「骨架/线条色彩」，独立于 TRANSFORM，默认关（对齐 Java Guide 面板出厂关）
    // [默认值翻转 20260925] Basic/Master 整流「是否启用色彩」：默认 false=Java spell-only，手动点亮才加色彩。
    //   旧值封存（原默认 true=grammar 默认带色彩、听感零变化）：@AppStorage("grammarColorEnabled") ... = true
    //   关 → grammar 整流走 Java 出厂 spell-only（RectifyMode.javaSpellOnly）。与 guideColorEnabled 分键、切组互不污染。
    @AppStorage("grammarColorEnabled") private var grammarColorEnabled: Bool = false  // 默认 false=Java spell-only，手动点亮才加色彩
    // [LSTM P2] Learning 色彩独立键，默认 false=spell-only；与 guide/grammar 分键、切组互不污染
    @AppStorage("lstmColorEnabled") private var lstmColorEnabled: Bool = false
    // 整流(Rectify)固定为"全拍对齐原版"(.allBeats)，不再提供 UI 切换；
    // 三档逻辑仍保留在 GrammarLickGlue.swift，调试时改下方 grammarStrategy.rectifyMode 赋值即可。
    // [旧码封存 P1.5] 全局单宽度键（现按链路/层级拆分，各管各的）：
    // D4 色彩音池档位（conservative 基础 / full 扩展全量），调音台切换
    // @AppStorage("colorModeRaw") private var colorModeRaw: String = ColorPaletteMode.conservative.rawValue
    // [P1.5] 四条宽度键：三张卡各管源头，调音台胶囊管 Transform 最终整流
    @AppStorage("guideSkeletonWidthRaw") private var guideSkeletonWidthRaw: String = ColorPaletteMode.conservative.rawValue
    @AppStorage("grammarWidthRaw") private var grammarWidthRaw: String = ColorPaletteMode.conservative.rawValue
    @AppStorage("learningWidthRaw") private var learningWidthRaw: String = ColorPaletteMode.conservative.rawValue
    @AppStorage("transformWidthRaw") private var transformWidthRaw: String = ColorPaletteMode.conservative.rawValue
    // [方案21 20260915] Original 原旋律 ⇄ Solo 即兴 显示源（三组通用；当前曲自带旋律且已生成即兴才出胶囊）
    // showOriginalMelody：true=显示曲库原旋律（按需取、转调感知、永不加花）；false=显示生成缓存 generatedSolo。切换只换显示、不重新随机。
    @State private var showOriginalMelody: Bool = true
    // [反复展开 v2] 导入提示：反复/导航未展开时的可见横幅
    @State private var importWarningMessage: String?
    // hasGeneratedImprovisation：是否【已通过 Guide/Basic/Master worker 成功生成过即兴】（选曲铺原旋律不算，
    // 区别于铺原旋律也会置 true 的 hasGeneratedSolo）；换曲/切组置 false。胶囊出现条件 = 自带旋律 && 本标记。
    @State private var hasGeneratedImprovisation: Bool = false
    // didGenerateInCurrentGroup：当前组内用户是否点过生成（转调时区分"只是铺了原旋律" vs "已生成该组 solo"）
    @State private var didGenerateInCurrentGroup: Bool = false
    // Q4 八度盲听已定稿（2026-09-06）：真机对比后固定 Smooth（听感更佳）、放弃 Leaps(rooted)，调音台入口已封存。
    // 恢复 A/B 时：取消下行注释，并恢复 generateMeasuresWorker 的 octaveRaw 传参、注入，以及 PadMixerView 的 OCTAVE Menu。
    // @AppStorage("octaveModeRaw") private var octaveModeRaw: String = OctavePlacementMode.smooth.rawValue
    
    /// 根据当前分组，动态返回下拉算法列表
    private var currentAlgorithmList: [ImproAlgorithmType] {
        switch selectedAlgorithmGroup {
        case .guide:
            // Guide 组第二控件显示四档线条预设，不用语法列表（GuideLinePreset）
            return []
        case .grammar:
            // [P2] Grammar 合并组：3 个免费基础语法在前，9 位大师在后；
            //   大师排序沿用原 Master 组规则（显示名长度由短到长，同长按字母序），日后增删自动排序。
            let basics: [ImproAlgorithmType] = [.chordExercise, .colorTone, .Lick]
            let masters: [ImproAlgorithmType] = [.LeeMorgan, .charlieParker, .billEvans, .joePass,
                                                 .johnColtrane, .milesDavis, .cannonballAdderley,
                                                 .chetBaker, .redGarland,
                                                 .artPepper, .budPowell, .wayneShorter,
                                                 .sonnyRollins, .wesMontgomery, .dizzyGillespie,
                                                 .stanGetz, .freddieHubbard, .joeHenderson,
                                                 .dexterGordon, .gerryMulligan, .tommyFlanagan,
                                                 .jjJohnson,
                                                 .jackieMcLean, .kennyBarron, .patMartino,
                                                 .artFarmer, .woodyShaw, .warneMarsh,
                                                 .kennyBurrell, .bobBerg,
                                                 .daveLiebman, .kennyDorham, .tomHarrell,
                                                 .grantGreen, .royHargrove, .oliverNelson,
                                                 .keithJarrrett, .georgeColeman, .bobBrookmeyer,
                                                 .vincentHerring, .jimmyHeath, .blueMitchell,
                                                 .billWatrous, .wardellGray,
                                                 .colemanHawkins, .tomHarrellWaltzes,
                                                 .kennyGarrett, .nickBrignola, .lesterYoung,
                                                 .cliffordBrown, .cedarWalton, .joeLovano, .richPerry]
            let sortedMasters = masters.sorted {
                let len0 = $0.rawValue.count, len1 = $1.rawValue.count
                if len0 != len1 { return len0 < len1 }
                return $0.rawValue < $1.rawValue
            }
            return basics + sortedMasters
        case .learning:
            // [LSTM P2] Learning 组仅两个 LSTM 模型
            return [.combination, .greatMoments]
        case .trading:
            // [M2-10] Trading 组不使用算法类型列表（参数在独立设置面板）
            return []
        }
        // [旧码封存 P2] 合并前的两个独立分支：
        // case .basic:  // Great Lick 放在两个基础练习之后（由 Master 组移入，Basic 免费、不走付费墙）
        //     return [.chordExercise, .colorTone, .Lick]
        // case .master: // 9 大师按显示名长度+字母序排序（现并入 .grammar）
        //     let masterList …; return masterList.sorted { … }
    }

    /// [P2] 当前选择是否需要付费（统一判据，供生成按钮 / 管线两道门使用）：
    ///   启用 Soloist（11 条大师语料，含其回退同名 grammar）→ true；
    ///   Grammar 组且选中 9 位付费大师文法之一 → true；Learning 组 → true；Guide / 3 基础语法 → false。
    private var currentSelectionRequiresPurchase: Bool {
        // Soloist 门控：勾选 Use Soloist 时，仅当选中付费资源才要求付费；
        // 免费橱窗大师（含其回退同名 grammar）整条路径放行，保证免费体验不被意外锁死。
        if FaithfulSettings.isEnabled {
            return !SoloistResourceDirectory.isFree(SoloistResourceDirectory.selectedResource)
        }
        switch selectedAlgorithmGroup {
        case .learning: return true
        case .grammar:  return selectedAlgorithm.isPaidGrammar
        case .guide:    return false
        case .trading:  return false
        }
    }

    // MARK: - [方案21] 旋律可用性 + 统一显示源
    /// 当前选中歌曲是否带内置原曲旋律（无旋律=导入/iRealPro，不出现 Original/Solo 对照胶囊）
    /// 统一按歌曲取原旋律：先查内置 Classic Jazz，再查外部导入旋律索引。
    private func melody(for song: JazzSong) -> [GeneratedMeasure]? {
        // 内置 Classic Jazz：按歌曲对象 id 精确匹配（不会串到导入曲）
        if let m = builtinLibrary?.melody(for: song) { return m }
        // 外部导入旋律：只在“这首歌所属的那个歌单”里按 标题|作曲家 命中；
        // iRealPro 歌单从不提供旋律，同名 iRealPro 曲不会再错误挂上别的歌单的旋律。
        let key = dedupKey(for: song)
        if let owner = playlists.first(where: { $0.songs.contains { $0.id == song.id } })?.name {
            return externalMelodies[owner]?[key]
        }
        return nil
    }

    private var hasMelodyForCurrentSong: Bool {
        guard let s = selectedSong else { return false }
        return melody(for: s) != nil
    }

    // [反复展开 v3] 原始未展开谱查找（与 melody(for:) 同构，只查 externalRawMelodies）
    private func rawMelody(for song: JazzSong) -> [GeneratedMeasure]? {
        let key = dedupKey(for: song)
        if let owner = playlists.first(where: { $0.songs.contains { $0.id == song.id } })?.name {
            return externalRawMelodies[owner]?[key]
        }
        return nil
    }

    // [反复展开 v3] 反复记号注解查找
    private func annotations(for song: JazzSong) -> [RepeatAnnotation]? {
        let key = dedupKey(for: song)
        if let owner = playlists.first(where: { $0.songs.contains { $0.id == song.id } })?.name {
            return externalAnnotations[owner]?[key]
        }
        return nil
    }

    // [反复展开 v4] 展开映射表查找（展开下标 → 原始下标）
    private func measureMap(for song: JazzSong) -> [Int]? {
        let key = dedupKey(for: song)
        if let owner = playlists.first(where: { $0.songs.contains { $0.id == song.id } })?.name {
            return externalMeasureMaps[owner]?[key]
        }
        return nil
    }

    // [H23 fix] 求展开小节内 note 下标 → 原始小节内 note 下标 的对齐表。
    // 结构/序号对齐：转调后 pitch 本就该不同，故只按 isRest/duration/isTriplet 匹配，不比较音高。
    // 数量守卫与安全降级（对不齐返回空）由 NoteAlignment 统一负责。
    private func noteIndexMap(expanded: GeneratedMeasure, raw: GeneratedMeasure) -> [Int: Int] {
        func structures(_ m: GeneratedMeasure) -> [NoteStructure] {
            m.notes.map { NoteStructure(isRest: $0.isRest,
                                        duration: $0.duration,
                                        isTriplet: $0.isTriplet) }
        }
        return NoteAlignment.indexMap(expanded: structures(expanded),
                                      raw: structures(raw))
    }

    /// 当前【真正用于显示/播放/高亮】的小节：
    /// - 正在对照「原旋律」(showOriginalMelody) 且本曲自带旋律、且已生成过即兴：按需从曲库取原旋律，
    ///   并按 selectedKey 整体半音转调（原旋律不缓存；方案21 R3：音符与和弦载体同步转）；
    /// - 其余情况（未生成即兴、或正在看 Solo）：返回生成缓存 generatedSolo（Guide/Basic/Master 结果，Transform/Color 照常作用其上）。
    /// 写入仍只写 generatedSolo；所有显示/播放/高亮读取点统一读本属性，保证切换显示时同源、不重新随机。
    /// 挂起的播放任务与当前显示源同源（标签未切）才允许直接恢复；
    /// 标签已切则返回 false，由正常播放分支按当前 displayedMeasures 重新播放，避免恢复旧 Solo 任务。
    private var canResumeSuspendedTask: Bool {
        taskSourceIsOriginal == showOriginalMelody
    }

    private var displayedMeasures: [GeneratedMeasure] {
        // [M2-6b] Solo 标签下采用 Trading 会话产出的谱；Original 标签（showOriginalMelody=true）
        // 绕过累积谱，回退原旋律，保证画面与声音同源（Trading 会话期间 showOriginal 恒 false，不影响对话）
        if !showOriginalMelody, let trading = tradingDisplay.measures { return trading }
        if showOriginalMelody, hasGeneratedImprovisation, hasMelodyForCurrentSong,
           let s = selectedSong, let orig = melody(for: s) {
            if s.key != selectedKey {
                return MelodyTransformAdapter.transposeMeasures(
                    orig,
                    by: Self.semitoneDifference(from: s.key, to: selectedKey),
                    preferSharps: Self.isSharpKey(selectedKey))
            }
            return orig
        }
        return generatedSolo
    }

    // [反复展开 v3] 只喂五线谱的显示谱。与 displayedMeasures 解耦：
    // - Notation 模式：返回原始谱 rawMelody（带转调），五线谱画反复记号
    // - 其他模式：返回 displayedMeasures（= 播放/Repeat/Trading 用的同一数据）
    // 播放、N 遍 Repeat、Trading 骨架、逐音高亮全部继续用 displayedMeasures，完全不动
    private var displayNotationMeasures: [GeneratedMeasure] {
        // [反复展开 v4] Original 模式且导入曲带原始谱 → 喂原始谱（画反复记号）；
        // 内置曲无 raw、或 Solo 模式 → 回退 displayedMeasures
        if showOriginalMelody, let s = selectedSong, let raw = rawMelody(for: s) {
            if s.key != selectedKey {
                return MelodyTransformAdapter.transposeMeasures(
                    raw,
                    by: Self.semitoneDifference(from: s.key, to: selectedKey),
                    preferSharps: Self.isSharpKey(selectedKey))
            }
            return raw
        }
        return displayedMeasures
    }

    // MARK: - [C2c-1] chord 页 Trading 走带输入

    /// 仅在 Trading 运行且已 latch 传输配置时返回 playhead；形状/导航门由 chord 层 mapper 裁决。
    /// roadmapCount 已在 Coordinator.start 锁定为实际 skeleton.count，这里只补 chord 侧形状与头像映射。
    private func makeChordTradingPlayhead(chart: ChordChartSong) -> ChordTradingPlayhead? {
        guard tradingCoordinator.isRunning,
              let config = tradingCoordinator.transportConfig else { return nil }

        // [C2c-2] 形状/导航输入与逐和弦高亮共用同一构造，避免两份拍号/导航标志逻辑漂移。
        let shape = makeChordTradingShape(chart: chart, fallbackSlotsPerBar: config.slotsPerBar)

        // grammarFile -> ImproAlgorithmType -> 权威头像名（基础语法返回 LaunchIcon，由 resolver 拒绝给电脑）。
        let grammarImage = TradingSettingsCard.grammarAlgos
            .first { $0.grammarFileName == tradingCoordinator.grammarFile }
            .map { MasterProfileDirectory.profile(for: $0).avatarImageName }

        let coordinator = tradingCoordinator
        // [C2c-3a] 头像裁决/资源存在性在构造时解析一次；叶子 TimelineView 不再每帧查询。
        let computerKind = TradingAvatarResolver.computerKind(
            engine: config.engine,
            grammarImage: grammarImage,
            transformImage: tradingCoordinator.transformMusician,
            imageExists: { UIImage(named: $0) != nil })
        return ChordTradingPlayhead(
            sessionToken: tradingCoordinator.tradingSessionToken,
            config: config,
            shape: shape,
            isPaused: tradingCoordinator.isPaused,
            grammarAvatarName: grammarImage,
            transformMusician: tradingCoordinator.transformMusician,
            slotProvider: { coordinator.tradingTransportSlot() },
            computerKind: computerKind)
    }

    /// [C2c-2] 组装 chord 侧形状/导航门输入，供 C2c-1 走带与 C2c-2 逐和弦高亮共用。
    /// - Parameter fallbackSlotsPerBar: Trading 已 latch 的实际 slots；缺省时再回退 480。
    private func makeChordTradingShape(chart: ChordChartSong,
                                       fallbackSlotsPerBar: Int? = nil) -> ChordTradingShapeInput {
        // chord 全局拍号 -> 期望 slots；解析失败时退回 Trading 实际 slots（拍号门仍会因其它项保守处理）。
        let chartSpb = ChordTradingBarMapper.expectedSlotsPerBar(timeSignature: chart.timeSignature)
            ?? fallbackSlotsPerBar
            ?? tradingCoordinator.transportConfig?.slotsPerBar
            ?? 480
        return ChordTradingShapeInput(
            chartMeasureCount: chart.measures.count,
            chartSlotsPerBar: chartSpb,
            hasMixedMeter: selectedSong?.hasMixedTimeSignature ?? false,
            repeatsNotExpanded: selectedSong?.repeatsNotExpanded ?? false,
            navigationNotExpanded: selectedSong?.navigationNotExpanded ?? false)
    }

    /// [C2c-2] 按 Coordinator 当前 latch 同步 Trading 逐和弦高亮 provider。
    ///
    /// 终审约束 1：只允许在明确生命周期点调用——`isRunning` 变化、chord `.task` 配置完成、
    /// 切歌清理；**不得**放进 SwiftUI body 重算路径（`makeChordTradingPlayhead` 虽在 body 调用，
    /// 但它只产出值、不调用本方法、不清空 FollowModel 高亮）。
    /// config/fingerprint 缺失或非运行时注入 nil，由 FollowModel 停 Trading 轮询。
    private func syncChordTradingHighlight() {
        guard tradingCoordinator.isRunning,
              let config = tradingCoordinator.transportConfig,
              let fingerprint = tradingCoordinator.chordFingerprint else {
            chordFollow.setTradingHighlight(nil)
            return
        }

        let shape: ChordTradingShapeInput
        if let chart = chordChartSong {
            shape = makeChordTradingShape(chart: chart, fallbackSlotsPerBar: config.slotsPerBar)
        } else {
            // 无 chord 展示模型（极端时序）：强制形状/导航门失败，只保留 C2c-1 HUD，不猜高亮。
            shape = ChordTradingShapeInput(
                chartMeasureCount: config.roadmapCount,
                chartSlotsPerBar: config.slotsPerBar,
                hasMixedMeter: true,
                repeatsNotExpanded: true,
                navigationNotExpanded: true)
        }

        let token = tradingCoordinator.tradingSessionToken
        let coordinator = tradingCoordinator
        chordFollow.setTradingHighlight(
            TradingHighlightInput(
                config: config,
                shape: shape,
                fingerprint: fingerprint,
                isBuiltin: selectedSongIsFromBuiltin,
                sessionToken: token,
                slotProvider: { coordinator.tradingTransportSlot() }))
    }

    /// [M2-8f] Trading 会话期间，五线谱高亮源切换为累积谱的逐音高亮；其余情况走普通播放的 playingNoteId。
    /// [G5] Trading 中切 Original 时，高亮经 measureMap + noteIndexMap 从展开谱换算到原始谱
    private var effectivePlayingNoteId: String {
        guard tradingDisplay.measures != nil else { return playingNoteId }
        let tid = tradingDisplay.highlightedNoteId
        if showOriginalMelody { return tradingHighlightToOriginal(tid) }
        return tid
    }

    // [G5] Trading 展开高亮 id → 原始谱高亮 id（复用 measureMap + noteIndexMap，与普通 Original 高亮 H23 同源）
    private func tradingHighlightToOriginal(_ tid: String) -> String {
        guard tid.hasPrefix("note-"),
              let s = selectedSong,
              let mmap = measureMap(for: s),
              let rawMel = rawMelody(for: s) else { return tid }
        let parts = tid.dropFirst(5).split(separator: "-")
        guard parts.count == 2, let expM = Int(parts[0]), let expN = Int(parts[1]),
              expM < mmap.count else { return tid }
        let rawM = mmap[expM]
        guard expM < displayedMeasures.count, rawM < rawMel.count else { return "" }
        let align = noteIndexMap(expanded: displayedMeasures[expM], raw: rawMel[rawM])
        if let rawN = align[expN] { return "note-\(rawM)-\(rawN)" }
        return ""
    }

    // [方案21] 原 melody 专用失效函数 invalidateMelodyEmbellishIfNeeded 已删除：
    // Guide/Basic/Master 改乐手/圆点本就"下次点生成才生效"，不自动清结果（保证 Basic/Master 逐音行为不变）。


    
    // MARK: - 🎵 播放与调号设置
    /// [M2-6b] Trading 谱面显示桥（nil = 不接管，走原有显示逻辑）
    @StateObject private var tradingDisplay = TradingDisplay.shared
    @StateObject private var tradingCoordinator = TradingCoordinator()
    @State private var tempo: Int = 120
    // [MET-1a] 节拍器为全局单例：Pad/Lick 共用一个定时器，避免 cover 覆盖时双层叠音。
    @ObservedObject private var metronome = MetronomeEngine.shared
    @State private var selectedKey: String = "C"
    // [C1 和弦谱] 谱式：默认五线谱，不持久化；切歌/成功生成/进入 Trading 复位为 notation。
    @State private var chordScoreMode: ChordScoreMode = .notation
    // [TopBar] BPM/调号 popover 卡片显示状态
    @State private var showTempoCard: Bool = false
    @State private var showKeyCard: Bool = false

    // [M-E1a] MIDI 导出（系统文件保存面板 + 错误提示；导出为离线纯数据，不碰播放状态）
    @State private var isExportingMIDI = false
    @State private var showMIDIExporter = false
    @State private var midiExportDocument: ExportMIDIDocument?
    @State private var midiExportBaseName = "Untitled"
    @State private var showMIDIExportError = false
    @State private var midiExportErrorMessage = ""

    // [M-E1b] MusicXML lead sheet 导出（独立文件面板/错误提示；取消不弹错）。
    @State private var isExportingXML = false
    @State private var showXMLExporter = false
    @State private var xmlExportDocument: ExportMusicXMLDocument?
    @State private var xmlExportBaseName = "Untitled"
    @State private var showXMLExportError = false
    @State private var xmlExportErrorMessage = ""

    // MARK: - 🎛️ 调音台状态
    @State private var saxVolume: Float     = 0.8
    @State private var pianoVolume: Float   = 0.8
    @State private var bassVolume: Float    = 0.8
    @State private var drumVolume: Float    = 0.8
    @State private var saxMuted: Bool       = false
    @State private var pianoMuted: Bool     = false
    @State private var bassMuted: Bool      = false
    @State private var drumMuted: Bool      = false
    // [P3-e] 原默认 .swing（Simple Swing）已随真机听感下架；默认迁移到 Java 本体 Swing（.stySwing）。旧码封存：
    // @State private var selectedStyle: MixerDisplayMode = .swing
    @State private var selectedStyle: MixerDisplayMode = .stySwing
    @State private var showMixer: Bool      = true
    
    // MARK: - 🎵 辅助：时值转换与空谱表骨架生成
    // 🌟 全新上帝视角映射引擎：无论传入什么数字，必定返回在数学上绝对匹配的 (字符串, 连音修饰)
    private func getExactVexFlowDuration(for slots: Int, isRest: Bool) -> (dur: String, tuplet: Int) {
        var dur = "32"
        var tup = 0
        
        switch slots {
        case 480...Int.max: dur = "w"; tup = 0
        case 360...479: dur = "hd"; tup = 0
        case 320...359: dur = "w"; tup = 3    // 480 * 2/3 = 320
        case 240...319: dur = "h"; tup = 0
        case 180...239: dur = "qd"; tup = 0
        case 160...179: dur = "h"; tup = 3    // 240 * 2/3 = 160
        case 120...159: dur = "q"; tup = 0
        case 96...119: dur = "q"; tup = 5     // 120 * 4/5 = 96
        case 90...95: dur = "8d"; tup = 0
        case 80...89: dur = "q"; tup = 3      // 120 * 2/3 = 80
        case 72...79: dur = "8d"; tup = 5     // 90 * 4/5 = 72
        case 60...71: dur = "8"; tup = 0
        case 48...59: dur = "8"; tup = 5      // 60 * 4/5 = 48
        case 45...47: dur = "16d"; tup = 0
        case 40...44: dur = "8"; tup = 3      // 60 * 2/3 = 40
        case 30...39: dur = "16"; tup = 0
        case 24...29: dur = "16"; tup = 5     // 30 * 4/5 = 24
        case 20...23: dur = "16"; tup = 3     // 30 * 2/3 = 20
        case 15...19: dur = "32"; tup = 0
        case 12...14: dur = "32"; tup = 5     // 15 * 4/5 = 12 (自愈 483 bug)
        case 10...11: dur = "32"; tup = 3     // 15 * 2/3 = 10 (自愈 482 bug)
        case 7...9: dur = "64"; tup = 0
        case 5...6: dur = "64"; tup = 3
        default: dur = "128"; tup = 0
        }
        
        if isRest { dur += "r" }
        return (dur, tup)
    }

    /// [新增 2026-09-23] 只计算并返回某首歌在指定调下的级数分析（不改显示、不填休止）。
    /// 供「铺原旋律」分支选歌/转调时刷新 currentAnalysis，避免 #按钮显示上一首的陈旧分析。
    /// 与 generateEmptyRoadmap 的分析构建逻辑同源（过滤空/NC、带 section 标记、按调号显式主调）。
    private func buildSongAnalysis(forSong song: JazzSong, key: String) -> AnalysisResult {
        // [旧码封存 J3 2026-10-08] 原 887-909 内联 roadmap 构建（workSong/timeSig/tsNum/for-in 拼 ChordBlock）
        // 已逐行抽到 buildAnalysisRoadmap，供 Chord Degrees 与 Key Sections 两套分析共用；
        // 原文逐行保留于 J3_backup_20261008/PadRootView.swift.J3bak。
        let m = buildAnalysisRoadmap(forSong: song, key: key)
        let keyInfo = KeyParser.parseKey(key)
        return PostProcessorFull.analyze(roadmap: m.roadmap,
                                         tonicPC: keyInfo.tonicPC,
                                         mode: keyInfo.mode,
                                         beatsPerMeasure: Double(m.tsNum))
    }

    /// [J3] 分析用 roadmap 构建（原 buildSongAnalysis 内联段原样抽出，输出口径不变），两套分析共用、避免分歧。
    private func buildAnalysisRoadmap(forSong song: JazzSong, key: String) -> (roadmap: JazzRoadmap, tsNum: Int) {
        let workSong = (song.key == key) ? song : Self.transposeSong(song, to: key)
        let timeSig = workSong.timeSignature ?? "4/4"
        let tsNum = Int(timeSig.split(separator: "/").first ?? "4") ?? 4
        let roadmap = JazzRoadmap(title: workSong.title, tempo: workSong.tempo)
        for (measureIndex, measureChords) in workSong.measures.enumerated() {
            let measureDurations = measureIndex < workSong.measureDurations.count
                ? workSong.measureDurations[measureIndex] : [4.0]
            let pairs = zip(measureChords, measureDurations).filter { chord, _ in
                let clean = chord.trimmingCharacters(in: .whitespacesAndNewlines)
                return !clean.isEmpty && clean != "NC" && clean != "N.C."
            }
            for (chordName, duration) in pairs {
                let cleanChord = chordName.trimmingCharacters(in: .whitespacesAndNewlines)
                let isSectionStart = workSong.sectionMarkers[measureIndex] != nil
                roadmap.append(block: ChordBlock(name: cleanChord, duration: duration,
                                                 isSectionStart: isSectionStart))
            }
        }
        return (roadmap, tsNum)
    }

    /// [J3] 独立 Java 对齐 Key Sections（与 buildSongAnalysis 从同一 roadmap 派生）。
    private func buildKeySections(forSong song: JazzSong, key: String) -> JavaRoadmapResult {
        let m = buildAnalysisRoadmap(forSong: song, key: key)
        let keyInfo = KeyParser.parseKey(key)
        return JavaRoadmapAnalyzer.analyze(roadmap: m.roadmap,
                                           tonicPC: keyInfo.tonicPC,
                                           mode: keyInfo.mode,
                                           beatsPerMeasure: Double(m.tsNum))
    }

    /// [J3] 后台异步刷新 Key Sections（不卡 UI）；token 防止快速切歌/转调后套用陈旧结果。
    private func refreshKeySections(forSong song: JazzSong, key: String) {
        let token = UUID(); keySectionsToken = token
        Task.detached(priority: .utility) {
            let result = self.buildKeySections(forSong: song, key: key)
            await MainActor.run {
                guard self.keySectionsToken == token else { return }
                self.currentKeySections = result
                if self.showAnalysis && self.analysisMode == .keySections {
                    self.soloVersion = UUID()
                }
            }
        }
    }

    private func generateEmptyRoadmap() {
        guard let song = selectedSong else {
            generatedSolo.removeAll()
            // [Repeat] 无选中歌曲：清普通链路重复状态
            generatedSoloRepeats = []
            playbackMeasures = []
            currentRepeatIndex = 0
            measuresPerRepeat = 0
            return
        }
        
        let actualSong = (song.key == selectedKey) ? song : Self.transposeSong(song, to: selectedKey)
        let timeSig = actualSong.timeSignature ?? "4/4"
        let tsParts = timeSig.split(separator: "/")
        let tsNum = Int(tsParts.first ?? "4") ?? 4
        let tsBeat = Int(tsParts.last ?? "4") ?? 4
        let slotsPerMeasure = tsNum * (480 / tsBeat)
        let profile = TimeSignatureManager.getProfile(for: timeSig)
        var tempMeasures: [GeneratedMeasure] = []
        
        for (measureIndex, measureChords) in actualSong.measures.enumerated() {
            // 🌟 修复类型不匹配：measureDurations 存储的是拍数(Double，如 4.0 拍)，而不是 slots(480)
            let durations = measureIndex < actualSong.measureDurations.count ? actualSong.measureDurations[measureIndex] : [4.0]
            let sectionName = actualSong.sectionMarkers[measureIndex]
            var measureNotes: [GeneratedNote] = []
            var chordAnnotations: [(chord: String, noteIndex: Int)] = []
            
            let validChords = measureChords.filter {
                let clean = $0.trimmingCharacters(in: .whitespacesAndNewlines)
                return !clean.isEmpty && clean != "NC" && clean != "N.C."
            }
            let mainChord = validChords.first ?? ""

            // 小节内每个有效和弦 + 相对小节起点的 slot（拍数×120），供伴奏按段跟上小节内多和声
            var measureChordSlots: [(chord: String, startSlot: Int)] = []
            do {
                var accumulated = 0
                for (ci, ch) in measureChords.enumerated() {
                    let clean = ch.trimmingCharacters(in: .whitespacesAndNewlines)
                    if !clean.isEmpty && clean != "NC" && clean != "N.C." {
                        measureChordSlots.append((chord: clean, startSlot: accumulated))
                    }
                    let d = ci < durations.count ? durations[ci] : 4.0
                    accumulated += Int(d * 120.0)
                }
            }
            
            var currentSlotsInMeasure = 0
            var chordIndex = 0
            var noteIndexCounter = 0
            
            // 用休止符完美按照和弦时值填满小节，构建完美的铅字排版骨架
            while currentSlotsInMeasure < profile.slotsPerMeasure {
                let takeSlots: Int
                let currentChord: String
                
                if chordIndex < durations.count {
                    let chordSlots = Int(durations[chordIndex] * 120.0)
                    takeSlots = min(chordSlots, profile.slotsPerMeasure - currentSlotsInMeasure)
                    currentChord = measureChords[chordIndex]
                    chordIndex += 1
                } else {
                    takeSlots = profile.slotsPerMeasure - currentSlotsInMeasure
                    currentChord = ""
                }
                
                guard takeSlots > 0 else { continue }
                
                let cleanChord = currentChord.trimmingCharacters(in: .whitespacesAndNewlines)
                if !cleanChord.isEmpty && cleanChord != "NC" && cleanChord != "N.C." {
                    chordAnnotations.append((chord: cleanChord, noteIndex: noteIndexCounter))
                }
                
                // 🌟 核心修复：引入安全分块机制 (Chunking)，防止时值超过 VexFlow 最大支持的全音符(480)导致 Ticks 丢失！
                var remainingTake = takeSlots
                let standards = [480, 360, 240, 180, 120, 90, 60, 30, 15]
                
                while remainingTake > 0 {
                    var chunk = remainingTake
                    for std in standards {
                        if std <= remainingTake {
                            chunk = std
                            break
                        }
                    }
                    
                    let vf = self.getExactVexFlowDuration(for: chunk, isRest: true)
                    let encodedDuration = vf.tuplet > 0 ? "\(vf.dur)_t\(vf.tuplet)" : vf.dur
                    
                    measureNotes.append(GeneratedNote(
                        pitch: "B/4", tag: .chordTone, isRest: true,
                        duration: encodedDuration,
                        isTriplet: vf.tuplet > 0, 
                        isTieStart: false, isTieEnd: false
                    ))
                    
                    remainingTake -= chunk
                    noteIndexCounter += 1
                }
                
                currentSlotsInMeasure += takeSlots
            }
            tempMeasures.append(GeneratedMeasure(
                chord: mainChord, notes: measureNotes,
                chordAnnotations: chordAnnotations, sectionName: sectionName,
                slotsPerMeasure: slotsPerMeasure,
                chordSlots: measureChordSlots
            ))
        }
        
        // 🔍 诊断增强：模拟 VexFlow ticks 累加，检查每个小节是否合法
        #if DEBUG
        dprint("========== 小节 ticks 预检查 ==========")
        #endif
        for (mi, m) in tempMeasures.enumerated() {
            let ticks = m.notes.reduce(0.0) { total, note in
                let parts = note.duration.components(separatedBy: "_t")
                let durWithDot = parts[0].replacingOccurrences(of: "r", with: "")
                // 🌟 把附点也剥离干净，拿到纯净的基础字母做 switch！
                let baseDur = durWithDot.replacingOccurrences(of: "d", with: "") 
                let tupletVal = parts.count > 1 ? Int(parts[1]) ?? 0 : 0
                var baseTicks: Double = 4096
                switch baseDur {
                case "w": baseTicks = 4096
                case "h": baseTicks = 2048
                case "q": baseTicks = 1024
                case "8": baseTicks = 512
                case "16": baseTicks = 256
                case "32": baseTicks = 128
                case "64": baseTicks = 64
                case "128": baseTicks = 32
                default: baseTicks = 1024
                }
                if durWithDot.contains("d") { baseTicks *= 1.5 }
                if tupletVal == 3 { baseTicks *= 2.0/3.0 }
                else if tupletVal == 5 { baseTicks *= 4.0/5.0 }
                else if tupletVal == 7 { baseTicks *= 4.0/7.0 }
                return total + baseTicks
            }
            // 基于 1个四分音符 = 120 slots = 1024 ticks 的绝对映射关系计算本小节标准 Ticks
            let expectedTicks = Double(profile.slotsPerMeasure) / 120.0 * 1024.0
            let diff = abs(ticks - expectedTicks)
            if diff > 0.1 {
                dprint("❌ 小节 \(mi+1) ticks 异常: 计算值=\(ticks) (目标=\(expectedTicks), diff=\(diff))")
                for (ni, n) in m.notes.enumerated() {
                    #if DEBUG
                    dprint("  音符\(ni): \(n.pitch) dur=\(n.duration) isTri=\(n.isTriplet)")
                    #endif
                }
            } else {
                #if DEBUG
                dprint("✅ 小节 \(mi+1) ticks=\(ticks) 合法")
                #endif
            }
        }
        #if DEBUG
        dprint("========================================")
        #endif
        
        // ── 级数分析：生成调性分析数据（用歌曲调号作为显式主调，不再用首和弦推断）──
        let roadmap = JazzRoadmap(title: actualSong.title, tempo: actualSong.tempo)
        for (measureIndex, measureChords) in actualSong.measures.enumerated() {
            let measureDurations = measureIndex < actualSong.measureDurations.count ? actualSong.measureDurations[measureIndex] : [4.0]
            let chordDurationPairs = zip(measureChords, measureDurations)
                .filter { chord, _ in
                    let clean = chord.trimmingCharacters(in: .whitespacesAndNewlines)
                    return !clean.isEmpty && clean != "NC" && clean != "N.C."
                }
            for (chordName, duration) in chordDurationPairs {
                let cleanChord = chordName.trimmingCharacters(in: .whitespacesAndNewlines)
                let isSectionStart = actualSong.sectionMarkers[measureIndex] != nil
                roadmap.append(block: ChordBlock(name: cleanChord, duration: duration, isSectionStart: isSectionStart))
            }
        }
        let keyInfo = KeyParser.parseKey(selectedKey)
        self.currentAnalysis = PostProcessorFull.analyze(
            roadmap: roadmap,
            tonicPC: keyInfo.tonicPC,
            mode: keyInfo.mode,
            beatsPerMeasure: Double(tsNum)
        )
        self.refreshKeySections(forSong: actualSong, key: selectedKey) // [J3]
        self.generatedSolo = tempMeasures // [补回 J3 落地误删]
        self.soloVersion = UUID()
        // [Repeat] 切歌：清普通链路重复状态
        self.generatedSoloRepeats = []
        self.playbackMeasures = []
        self.currentRepeatIndex = 0
        self.measuresPerRepeat = 0
    }
    
    // MARK: - 🎷 核心即兴算法管线
    // MARK: - 🎵 Solo 生成（后台异步，不阻塞主线程）
    // [方案21] jumpToSolo=true：用户点生成键，生成后切到 Solo；false：转调重算，只刷新 Solo 缓存、不抢当前 Original/Solo 视图
    private func runJazzGenerationPipeline(jumpToSolo: Bool = true) {
        guard let song = selectedSong else { return }
        // [P2] 最底层保险：Grammar 下选中付费大师文法、或 Learning 组，未购一律拦截
        // [旧码封存 P2] // 最底层保险：任何路径调用 Master 算法都必须先购买
        // [旧码封存 P2] if (selectedAlgorithmGroup == .master || selectedAlgorithmGroup == .learning) && !iapManager.isPurchased {
        if currentSelectionRequiresPurchase && !iapManager.isPurchased {
            pendingMasterAlgorithm = selectedAlgorithm
            showPaywall = true
            return
        }
        // [旧码封存 P1修复 20261010] 此门禁会吞掉生成中转调重算（STA-005）：
        // guard !isGenerating else { return }
        // 改为下方「取消旧任务 + 换发 generationToken」，新一次生成（含转调重算）一律取代旧一次。

        let key = selectedKey
        let algorithm = selectedAlgorithm
        let group = selectedAlgorithmGroup
        // [旧码封存 P1] let guidePreset = selectedGuidePreset
        let guideDir = guideDirection          // [P1] Guide 三参数+音域 捕获到后台
        let guideStart = guideStartDegree
        let guideMax = guideMaxDuration
        let guideLowCap = guideLow
        let guideHighCap = guideHigh
        let transform = enableTransform
        let transformMusician = selectedTransformMusician  // [Hunk10] 两链共用所选乐手
        // [P1.5] 四个宽度键分别捕获到后台（替代旧 colorRaw 全局）
        let gSkelW = guideSkeletonWidthRaw
        let gGrammarW = grammarWidthRaw
        let gLearningW = learningWidthRaw
        let gTransformW = transformWidthRaw
        let guideColor = guideColorEnabled  // [Guide 双色彩] 加花色彩 ✧ 捕获到后台（Guide 整流三态用）
        let guideLineColor = guideLineColorEnabled  // [Guide 双色彩] 骨架/线条色彩 捕获到后台（Guide 线条本身用）
        let grammarColor = grammarColorEnabled  // [Grammar Color 圆点 20260925] 捕获到后台线程（grammar spell-only 分流用）
        let lstmColor = lstmColorEnabled  // [LSTM P2] 捕获到后台（Learning Rectify 色彩用）
        // Q4 定稿固定 Smooth，不再从 UI 读 octaveRaw（恢复 A/B 时取消注释并同步下方调用/签名/注入）
        // let octaveRaw = octaveModeRaw
        // 转调在主线程快速完成（纯值操作），重计算全部放后台
        let songToUse: JazzSong = (song.key == key) ? song : Self.transposeSong(song, to: key)

        // [P1修复] 新一次生成（含生成中转调重算）一律取代旧任务：取消 + 换发令牌。
        generationTask?.cancel()
        let genToken = UUID()
        generationToken = genToken
        isGenerating = true

        generationTask = Task.detached(priority: .userInitiated) { [self] in
            let passes = await MainActor.run { max(1, self.repeatCount) }   // 主线程快照，避免后台读隔离属性

            // [Repeat] 循环 N 次调完整 worker（含加花/后处理/切片/analysis 全套），用不可变 map
            let repeats: [(measures: [GeneratedMeasure], analysis: AnalysisResult?)] = (0..<passes).map { _ in
                self.generateMeasuresWorker(song: songToUse, key: key, group: group, algorithm: algorithm, guideDirection: guideDir, guideStartDegree: guideStart, guideMaxDuration: guideMax, guideLow: guideLowCap, guideHigh: guideHighCap, enableTransform: transform, transformMusician: transformMusician, guideSkeletonWidthRaw: gSkelW, grammarWidthRaw: gGrammarW, learningWidthRaw: gLearningW, transformWidthRaw: gTransformW, guideColorEnabled: guideColor, guideLineColorEnabled: guideLineColor, grammarColorEnabled: grammarColor, lstmColorEnabled: lstmColor)
            }

            let perRepeat = repeats.first?.measures.count ?? 0
            let longPlayback = repeats.flatMap { $0.measures }
            assert(longPlayback.count == passes * perRepeat,
                   "Repeat: playback count \(longPlayback.count) != \(passes * perRepeat)")

            await MainActor.run {
                // [P1修复] 只有最新一代生成允许写谱面/UI；被取消/被取代的任务静默退出：
                // 不写 generatedSolo（防白谱 STA-002、防旧曲覆盖 STA-001）、不动 isGenerating、不碰任务句柄（防 STA-003）。
                // 只用令牌、不判 result.measures.isEmpty：合法空结果须正常落账，取消场景令牌必已换发，单靠令牌即可封死。
                guard self.generationToken == genToken else { return }
                self.generatedSolo = repeats.first?.measures ?? []
                // [Repeat] 写回重复播放状态
                self.generatedSoloRepeats = repeats.map { $0.measures }
                self.playbackMeasures = longPlayback
                self.measuresPerRepeat = perRepeat
                self.currentRepeatIndex = 0
                self.soloVersion = UUID()
                self.currentAnalysis = repeats.first?.analysis
                self.refreshKeySections(forSong: songToUse, key: key) // [J3]
                // [方案21] 任意组生成成功 → 标记"有即兴"（胶囊据此出现）；显式点生成跳 Solo，转调重算(jumpToSolo=false)保持当前视图
                self.hasGeneratedImprovisation = true
                if jumpToSolo { self.showOriginalMelody = false }
                self.isGenerating = false
                self.generationTask = nil
            }
        }
    }

    /// 重计算主体（纯函数，不触碰 @State；nonisolated 确保在后台线程执行）
    // [旧码封存 P1] 旧形参 guidePreset: GuideLinePreset = .smooth（四预设）
    // [旧码封存 P2] worker 形参默认组原为 group: ImproAlgorithmGroup = .basic
    nonisolated private func generateMeasuresWorker(song: JazzSong, key: String, group: ImproAlgorithmGroup = .grammar, algorithm: ImproAlgorithmType, guideDirection: Int = 0, guideStartDegree: String = "1", guideMaxDuration: Int = 240, guideLow: Int = 60, guideHigh: Int = 79, enableTransform: Bool, transformMusician: String, guideSkeletonWidthRaw: String, grammarWidthRaw: String, learningWidthRaw: String, transformWidthRaw: String, guideColorEnabled: Bool = false, guideLineColorEnabled: Bool = false, grammarColorEnabled: Bool = false, lstmColorEnabled: Bool = false) -> (measures: [GeneratedMeasure], analysis: AnalysisResult?) {  // [P1.5] 旧形参 colorRaw 已拆为四个宽度键；grammarColorEnabled 默认 false=Java spell-only
        let actualSong = song   // 调用方已完成转调
        let isGuide = (group == .guide)   // Guide Tone Line 分支：走引导音策略，不走 grammar 专属 mode/合并

        // 1. 初始化大脑 Roadmap
        let roadmap = JazzRoadmap(title: actualSong.title, tempo: actualSong.tempo)
        #if DEBUG
        dprint("🎵 小节数: \(actualSong.measures.count), 时值数组数: \(actualSong.measureDurations.count)")
        #endif
        for (i, m) in actualSong.measures.enumerated() {
            let d = actualSong.measureDurations[i]
            #if DEBUG
            dprint("小节 \(i): 和弦数 \(m.count), 时值数 \(d.count), 时值: \(d)")
            #endif
        }
        for (measureIndex, measureChords) in actualSong.measures.enumerated() {
            let measureDurations = actualSong.measureDurations[measureIndex]
            if isGuide {
                // [Guide F1] 保留 NC/N.C.（N.C. 归一为 NC）连同其时值，全 NC 小节也不跳过：
                // 引导音策略对 NC 产出"整段时长单个休止"(G7)，休止后下一和弦重起首音(G10)；
                // 若像 grammar 路径那样 filter 掉，会丢 slot、破坏小节对齐且 G10 永不触发。
                for (index, rawChord) in measureChords.enumerated() {
                    let cleanChord = rawChord.trimmingCharacters(in: .whitespacesAndNewlines)
                    guard !cleanChord.isEmpty else { continue }
                    let duration = index < measureDurations.count ? measureDurations[index] : 4.0
                    let guideName = (cleanChord == "N.C.") ? "NC" : cleanChord
                    let isSectionStart = (index == 0) && (actualSong.sectionMarkers[measureIndex] != nil)
                    roadmap.append(block: ChordBlock(name: guideName, duration: duration, isSectionStart: isSectionStart))
                }
            } else {
            // 把和弦和对应的时值打包，然后过滤出有效和弦（Basic/Master 原逻辑逐字保留，硬回归不得改）
            let chordDurationPairs = zip(measureChords, measureDurations)
                .filter { chord, _ in
                    let clean = chord.trimmingCharacters(in: .whitespacesAndNewlines)
                    return !clean.isEmpty && clean != "NC" && clean != "N.C."
                }
            let validChords = chordDurationPairs.map { $0.0 }
            let durations = chordDurationPairs.map { $0.1 }

            guard !validChords.isEmpty else { continue }

            for (index, chordName) in validChords.enumerated() {
                let cleanChord = chordName.trimmingCharacters(in: .whitespacesAndNewlines)
                let duration = durations[index]
                // 🌟 检查当前小节是不是段落开始，如果是，给第一个和弦打上标记
                let isSectionStart = (index == 0) && (actualSong.sectionMarkers[measureIndex] != nil)
                roadmap.append(block: ChordBlock(name: cleanChord, duration: duration, isSectionStart: isSectionStart))
                #if DEBUG
                dprint("🔍 [ROADMAP] 小节\(measureIndex) 和弦\(index): \(cleanChord) duration=\(duration)拍")
                #endif
            }
            }
        }

        // 2. 🎯 根据选中算法构造策略 + 设置Transform模式
        // [Hunk10] 两条链路共用所选乐手：grammar 经此全局（Transform.swift 内读取 javaAlignedMusician），
        // guide 经下方 GuideTransformBridge 显式传参。生成有 !isGenerating 互斥，单条生成内无竞争。
        TransformEngine.javaAlignedMusician = transformMusician
        let activeStrategy: JazzImproStrategy?
        var isFaithful = false   // [P3] 真复刻命中标志，供后处理跳过倚音剥离
        if isGuide {
            // [Guide F2] 走已与原版逐音对齐的引导音线策略；不触碰 grammar 专属的
            // transformMode/rectifyMode/colorMode/octaveMode（引导音策略没有这些属性）。
            let guideStrategy = ImproVisorOriginalGuideToneStrategy()
            // [旧码封存 P1] 四预设填值与写死音域：
            // guideStrategy.direction   = guidePreset.direction    // 四档：0 / +1 / -1 / 0
            // guideStrategy.maxDuration = guidePreset.maxDuration  // 四档：240 / 240 / 240 / 120
            // guideStrategy.startDegree = "1"                      // 显式起始级=1，不吃类自带 "3"
            // guideStrategy.lowLimit    = 60                       // 显式音域 [60,79]
            // guideStrategy.highLimit   = 79                       // 不吃类自带 40–84
            guideStrategy.direction   = guideDirection    // [P1] 卡片三参数自由组合
            guideStrategy.maxDuration = guideMaxDuration
            guideStrategy.startDegree = guideStartDegree
            guideStrategy.lowLimit    = guideLow          // [P1] 音域可参数化（持久化）
            guideStrategy.highLimit   = guideHigh
            // [P1.5] 骨架色彩三态：关=off；开则按【Guide 卡宽度 guideSkeletonWidthRaw】
            // [旧码封存 P1.5] // [P1] 骨架色彩三态：关=off；开则按全局宽度出 conservative/full（默认 conservative）
            // [旧码封存 P1.5] let guideSkeletonPalette = ColorPaletteMode(rawValue: colorRaw) ?? .conservative
            let guideSkeletonPalette = ColorPaletteMode(rawValue: guideSkeletonWidthRaw) ?? .conservative
            guideStrategy.colorMode = guideLineColorEnabled
                ? (guideSkeletonPalette == .full ? .full : .conservative)
                : .off
            activeStrategy = guideStrategy
        } else if group == .learning {
        // [LSTM P2] Learning 走 LSTM（付费门控见 1087/2292/2301/2516）；模型由 algorithm 决定，色彩默认 spell-only
        let lstmModel = (algorithm == .greatMoments) ? "GreatMoments" : "combination"
        activeStrategy = LSTMStrategy(modelName: lstmModel,
                                      colorEnabled: lstmColorEnabled,
                                      colorMode: ColorPaletteMode(rawValue: learningWidthRaw) ?? .conservative)
        } else {
        // [LSTM P1] DEBUG 调试分支可改走 LSTM（默认关）；Release 恒 false、正常用户路径走不到。
        #if DEBUG
        let useLSTM = LSTMDebugSwitch.useLSTM
        #else
        let useLSTM = false
        #endif
        if useLSTM {
            activeStrategy = LSTMStrategy()
        } else {
        guard let grammarStrategy = algorithm.getStrategyInstance() else { return ([], nil) }
        // 统一配置内核：对任意 GrammarStrategy 实例施加相同的色彩/整流/八度口径
        func configureGrammar(_ gs: GrammarStrategy) {
            gs.transformMode = enableTransform ? .grammarWithTransform : .rawGrammar
            gs.colorMode = ColorPaletteMode(rawValue: grammarWidthRaw) ?? .conservative
            let finalColorOn = enableTransform ? guideColorEnabled : grammarColorEnabled
            let finalPaletteRaw = enableTransform ? transformWidthRaw : grammarWidthRaw
            gs.finalColorEnabled = finalColorOn
            gs.finalColorMode = ColorPaletteMode(rawValue: finalPaletteRaw) ?? .conservative
            gs.rectifyMode = finalColorOn ? .allBeats : .javaSpellOnly
            gs.octaveMode = .smooth
        }
        configureGrammar(grammarStrategy)
        // [UI 优化] 真复刻门控：用户显式选择 resource，命中走 FaithfulStrategy；
        //   未命中自动回退该 resource 的同名 grammar（临时，不改 Use Grammar 持久化选择）；
        //   未勾选 Use Soloist → 当前 grammar 策略（默认路径逐音不变）。
        //   目标小节数扣掉弱起空小节（这些小节在下方排版循环里整小节补休止、不消费生成流）。
        let soloistPickup = SongMeasureMap.leadingPickupCount(actualSong.measures)
        // Faithful 口径保留 NC 占位（对齐 Java 小节守恒），故 beats 用保留 NC 的 blocks 总时长，
        // 而非 grammar 共用 roadmap（后者过滤 NC、少 4 拍，硬回归不得改）。
        let faithfulBlocks = FaithfulChordPlan.blocksKeepingNoChord(from: actualSong)
        let faithfulBeats = faithfulBlocks.map(\.duration).reduce(0.0, +)
        let faithfulContext = FaithfulContext(
            targetMeasures: actualSong.measures.count - soloistPickup,
            roadmapBeats: faithfulBeats,
            timeSignature: actualSong.timeSignature,
            hasMixedMeter: actualSong.hasMixedTimeSignature)
        let soloistResource = SoloistResourceDirectory.selectedResource
        let faithfulGate = FaithfulGate.evaluate(
            enabled: FaithfulSettings.isEnabled,
            resource: soloistResource,
            context: faithfulContext)
        switch faithfulGate {
        case .disabled:
            activeStrategy = grammarStrategy
        case .hit(let resource, let measures):
            // 命中：FaithfulStrategy；其内部失败回退同名 grammar
            let fallback: GrammarStrategy
            if let algo = SoloistResourceDirectory.descriptor(for: resource)?.fallbackAlgorithm,
               let gs = algo.getStrategyInstance() {
                configureGrammar(gs)
                fallback = gs
            } else {
                fallback = grammarStrategy
            }
            isFaithful = true
            activeStrategy = FaithfulStrategy(grammar: fallback,
                                             resource: resource,
                                             targetMeasures: measures,
                                             faithfulBlocks: faithfulBlocks)
        case .fallback:
            // 自动回退同名 grammar（找不到则用当前 grammar）
            if let algo = SoloistResourceDirectory.descriptor(for: soloistResource)?.fallbackAlgorithm,
               let fb = algo.getStrategyInstance() {
                configureGrammar(fb)
                activeStrategy = fb
            } else {
                activeStrategy = grammarStrategy
            }
        }
        }
        }
        var analysis: AnalysisResult? = nil   // 🌟 调性分析结果，通过返回值带回主线程
        
        // ── 排版兜底：生成 Solo 后检查 Slot 守恒，不通过则重新生成（最多 5 次）──
        let maxRetries = 5
        var retryCount = 0
        var finalMeasures: [GeneratedMeasure] = []   // 🌟 P0-1: 暂存最终结果，循环结束后返回主线程
        var finalPhysicalNotes: [PhysicalNote] = []
        var hasLayoutWarning = false
        var hasCrossGrid = false
        var hasOrphanTie = false

        // ⏱️ 性能分析: 管线总起点
        let perfPipelineStart = CFAbsoluteTimeGetCurrent()
        var perfTotalGenTime: Double = 0
        var perfTotalPostTime: Double = 0

        repeat {
            if Task.isCancelled { break }   // 🌟 P0-1: 支持后台任务取消（离开页面/切歌时立即停止重试）
            // ⏱️ 单次 generateSolo 耗时
            let perfGenStart = CFAbsoluteTimeGetCurrent()
            // [方案21] 原 melody 物理化分支已删：Guide/Basic/Master 统一由策略生成。
            let physicalNotes: [PhysicalNote] = activeStrategy!.generateSolo(for: roadmap)
            var producedNotes = physicalNotes
            // [Hunk10] Guide & Transform：圆点开时，对 08 单线骨架走【同一套】Java 对齐通用内核加花，
            // 并走 guide 专用 spell-only 整流；圆点关时 producedNotes==骨架，08 单线逐音不变（不经过桥）。
            // 接桥在重试循环内：每次重试都用 SystemTransformRNG 取新种子，符合"每次生成可复现记录种子"的设计。
            if isGuide && enableTransform {
                // [Guide 双色彩] 加花色彩✧：✧关→.off(spell-only)；✧开→按宽度下拉 conservative/full
                let gColor: GuideRectifyColorMode = {
                    guard guideColorEnabled else { return .off }
                    // [P1.5] 加花最终宽度读【调音台 transformWidthRaw】
                    // [旧码封存 P1.5] return (ColorPaletteMode(rawValue: colorRaw) == .full) ? .full : .conservative
                    return (ColorPaletteMode(rawValue: transformWidthRaw) == .full) ? .full : .conservative
                }()
                producedNotes = GuideTransformBridge.apply(
                    producedNotes,
                    chordBlocks: roadmap.flattenRoadmap(),
                    musician: transformMusician,
                    mode: .randomized(SystemTransformRNG()),
                    rectifyColorMode: gColor)
            }
            finalPhysicalNotes = producedNotes
            let perfGenElapsed = (CFAbsoluteTimeGetCurrent() - perfGenStart) * 1000
            perfTotalGenTime += perfGenElapsed

            // ⏱️ 单次后处理(量化+排版+校验)耗时
            let perfPostStart = CFAbsoluteTimeGetCurrent()

            // [Guide F3] 引导音跨和弦同音在原版是两个独立音头/符头，不做相邻同音合并
            // （33 首实测 md240 有 14.8%、md120 有 8.8% 相邻同音，合并会与原版逐音不一致）；
            // Basic/Master 仍走原兜底合并（approach 碎片渲染需要）。
            if !isGuide {
                finalPhysicalNotes = LightPostProcessor.mergeAdjacent(finalPhysicalNotes)  // 兜底相邻同音合并，防止渲染分裂
            }


        //dprint("🎼 [架构日志] 策略选择: \(activeStrategy.name) | 成功生成物理音符数: \(finalPhysicalNotes.count)")
        
       // 🌟 诊断探针：拦截并打印被 VexFlow 屠宰前的原始物理时值
        //dprint("==================================================")
        //dprint("🕵️‍♂️ [底层数据透视] 准备切割的小节总数: \(actualSong.measures.count)")
        let rawDurations = finalPhysicalNotes.map { String($0.durationSlots) }.joined(separator: ", ")
        //dprint("⏱️ 所有原始物理音符的时值数组 (Slots):")
        //dprint("[\(rawDurations)]")
        //dprint("==================================================")
        // 3. 将物理音符翻译为前端渲染及 MIDI 播放器可看懂的 GeneratedMeasure
        
        // ==============================================================
        // 🌟 Phase 2: 倚音全局预处理 (剥离 <= 15 的碎片)
        // [P3] 真复刻路径跳过剥离：32 分音符（15 slot）是大师快速跑句的独立音，
        //   Java 原样渲染为 32 分音符（量化器亦支持其符杠组），剥离成倚音会破坏逐音 1:1。
        var globalEnriched: [EnrichedNote] = []
        var pendingGraces: [Int] = [] // 🌟 缓存区：暂存属于下一个主干音的倚音音高
        
        for pNote in finalPhysicalNotes {
            if pNote.durationSlots <= 15 && pNote.midiPitch >= 0 && !isFaithful {
                // 1. 数学时值补偿：把被偷走的 slots 还给前一个音符（维持网格绝对对齐）
                if !globalEnriched.isEmpty && !globalEnriched[globalEnriched.count - 1].isRest {
                    globalEnriched[globalEnriched.count - 1].durationSlots += pNote.durationSlots
                }
                // 2. 视觉排版脱钩：将音高暂存，准备挂载给【下一个】主干音！
                pendingGraces.append(pNote.midiPitch)
            } else {
                // 遇到主干音：将之前缓存的趋近音全部挂载给它，实现完美的先现引导！
                // 🔍 排查: pNote运行时类型确认
                //dprint("【PhysicalNote来到CV】 type=\(type(of: pNote)) midi=\(pNote.midiPitch) terminalType=\(pNote.terminalType ?? "nil")")
                globalEnriched.append(EnrichedNote(midiPitch: pNote.midiPitch, durationSlots: pNote.durationSlots, gracePitches: pendingGraces, terminalType: pNote.terminalType))
                // 🔍 排查日志: EnrichedNote透传
                //dprint("【EnrichedNote透传】 midi=\(pNote.midiPitch) terminalType=\(pNote.terminalType ?? "nil")")
                pendingGraces = [] // 清空缓存
            }
        }

        let timeSig = actualSong.timeSignature ?? "4/4"
        let tsParts = timeSig.split(separator: "/")
        let tsNum = Int(tsParts.first ?? "4") ?? 4
        let tsBeat = Int(tsParts.last ?? "4") ?? 4
        let slotsPerMeasure = tsNum * (480 / tsBeat)
        let profile = TimeSignatureManager.getProfile(for: timeSig)
        // 🌟 Phase 3: 绝对数学切片 (将全局流按小节无情切分为 480 slots 的生肉)
        var measureRawChunks: [[EnrichedNote]] = []
        var noteIdx = 0
        var remainingSlots = 0
        var currentGNote: EnrichedNote? = nil
        let totalMeasures = actualSong.measures.count
        // [2026-09-23 弱起对齐补丁·新增] 前置空小节（pickup）数量：这些小节不占 roadmap 内容，
        // 引擎 solo 从首个真和弦小节起算；切分时前 pickup 小节整小节补休止、不消费生成流，
        // 使引擎栏 k 落进显示小节 k+pickup（与级数分析、整流和弦上下文对齐）。
        let pickupMeasureCount = SongMeasureMap.leadingPickupCount(actualSong.measures)

        var pendingTie = false // 🌟 恢复跨小节连线状态追踪！
        var measurePendingTie: [Bool] = [] // 🔍 TIE BUG 追踪：捕获每小节进入时的 pendingTie

        // [旧码封存 2026-09-23] 原循环表头不感知弱起，导致 32 栏 solo 被切进 33 小节、整体左移：
        // for _ in 0..<totalMeasures {
        for mIndex in 0..<totalMeasures {
            measurePendingTie.append(pendingTie) // 🔍 快照：进入本小节前的跨小节连线状态
            // [2026-09-23 弱起对齐补丁·新增] 弱起小节：生成内容不覆盖，整小节休止，不消费 globalEnriched
            if mIndex < pickupMeasureCount {
                measureRawChunks.append([EnrichedNote(midiPitch: -1,
                                                      durationSlots: profile.slotsPerMeasure,
                                                      gracePitches: [])])
                continue
            }
            var chunksInMeasure: [EnrichedNote] = []
            var slotsInMeasure = 0

            while slotsInMeasure < profile.slotsPerMeasure {
                if remainingSlots <= 0 {
                    if noteIdx < globalEnriched.count {
                        currentGNote = globalEnriched[noteIdx]
                        remainingSlots = currentGNote!.durationSlots
                        noteIdx += 1
                    } else {
                        remainingSlots = profile.slotsPerMeasure - slotsInMeasure
                        currentGNote = EnrichedNote(midiPitch: -1, durationSlots: remainingSlots, gracePitches: [])
                    }
                }

                guard let note = currentGNote else { break }
                let spaceLeft = profile.slotsPerMeasure - slotsInMeasure
                let take = min(remainingSlots, spaceLeft)

                let isFirstSlice = (remainingSlots == note.durationSlots)
                let isLastSlice = (take == remainingSlots) // 音符已完全放进本小节

                var currentTieStart = false
                var currentTieEnd = false

                // 🌟 承接上一小节抛过来的延音线
                if pendingTie && !note.isRest {
                    currentTieEnd = true
                    pendingTie = false
                }
                // 🌟 如果音符没放完（被小节线无情切断），向下一小节抛出延音线
                if !isLastSlice && !note.isRest {
                    currentTieStart = true
                    pendingTie = true
                }

                let graces = isFirstSlice ? note.gracePitches : []
                chunksInMeasure.append(EnrichedNote(
                    midiPitch: note.midiPitch,
                    durationSlots: take,
                    gracePitches: graces,
                    isTieStart: currentTieStart, // 注入给量化器
                    isTieEnd: currentTieEnd,      // 注入给量化器
                    terminalType: note.terminalType
                ))

                slotsInMeasure += take
                remainingSlots -= take
            }
            measureRawChunks.append(chunksInMeasure)
        }

        // 🌟 Phase 4: 网格量化与 UI 数据映射
        var tempMeasures: [GeneratedMeasure] = []

        for measureIndex in 0..<totalMeasures {
            let sectionName = actualSong.sectionMarkers[measureIndex]
            var measureNotes: [GeneratedNote] = []
            var chordAnnotations: [(chord: String, noteIndex: Int)] = []

            // 获取本小节和弦槽位
            var mainChord = ""
            var chordStartSlots: [(chord: String, startSlot: Int)] = []
            if measureIndex < actualSong.measures.count {
                let chords = actualSong.measures[measureIndex]
                let durations = measureIndex < actualSong.measureDurations.count ? actualSong.measureDurations[measureIndex] : [4.0]
                var accumulatedSlots = 0
                for (idx, ch) in chords.enumerated() {
                    let clean = ch.trimmingCharacters(in: .whitespacesAndNewlines)
                    if !clean.isEmpty && clean != "NC" && clean != "N.C." {
                        if mainChord.isEmpty { mainChord = clean }
                        chordStartSlots.append((chord: clean, startSlot: accumulatedSlots))
                    }
                    let dur = idx < durations.count ? durations[idx] : 4.0
                    accumulatedSlots += Int(dur * 120.0)
                }
            }

            // 🚀 核心大招：调用 GridQuantizer 获取完全符合乐理规范的音符碎片！
            let rawChunks = measureRawChunks[measureIndex]
            let quantizedNotes = GridQuantizer.quantize(notes: rawChunks, profile: profile, hasPendingTie: measurePendingTie[measureIndex], isFaithful: isFaithful)
            // [Guide F3] 量化层等长同音合并同样跳过（保留两个独立符头）；跨小节连线由上方切片阶段处理，不依赖此合并
            let mergedNotes = isGuide ? quantizedNotes : GridQuantizer.mergeAdjacentEnriched(quantizedNotes)
            let splitNotes = GridQuantizer.splitCrossBeatDots(mergedNotes, beatSize: 120)
            // 调试：步骤 S - splitCrossBeatDots 后（跨拍拆分后 tie 快照）
            if measurePendingTie[measureIndex] && (rawChunks.first?.isRest ?? false) {
                #if DEBUG
                dprint("⚠️ [TIE BUG 追踪] 小节 \(measureIndex+1) - 步骤 S：splitCrossBeatDots 后")
                #endif
                for (si, sn) in splitNotes.enumerated() {
                    #if DEBUG
                    dprint("  音符 \(si): pitch=\(sn.midiPitch), dur=\(sn.durationSlots), isTieStart=\(sn.isTieStart), isTieEnd=\(sn.isTieEnd)")
                    #endif
                }
            }
            // 🔍 排查日志: 量化后音符terminalType
            for (qi, qn) in splitNotes.enumerated() {
                //dprint("【量化后音符】 idx=\(qi) midi=\(qn.midiPitch) terminalType=\(qn.terminalType ?? "nil")")
            }

            var currentSlotsInMeasure = 0
            var nextChordIndex = 0

            for qNote in splitNotes {
                let nextNonRestPitch: Int? = {
                    let nextIdx = measureNotes.count + 1
                    for j in nextIdx..<splitNotes.count {
                        if splitNotes[j].midiPitch >= 0 { return splitNotes[j].midiPitch }
                    }
                    return nil
                }()
                // 绑定和弦记号
                while nextChordIndex < chordStartSlots.count && currentSlotsInMeasure >= chordStartSlots[nextChordIndex].startSlot {
                    chordAnnotations.append((chord: chordStartSlots[nextChordIndex].chord, noteIndex: measureNotes.count))
                    nextChordIndex += 1
                }

                // 获取 VexFlow 标准时值 (此时 qNote.durationSlots 必然是合法的标准值或白名单上的连音)
                let vf = self.getExactVexFlowDuration(for: qNote.durationSlots, isRest: qNote.isRest)
                // 🌟 恢复：如果解析出 tuplet 值，则加上 _t 尾缀供 JS 端识别
                let encodedDuration = vf.tuplet > 0 ? "\(vf.dur)_t\(vf.tuplet)" : vf.dur

                // 计算音高拼写
                let pitchStr: String
                var activeChord = mainChord  // 提到外部作用域
                if qNote.isRest {
                    pitchStr = "B/4"
                } else {
                    if nextChordIndex > 0 && nextChordIndex - 1 < chordStartSlots.count {
                        activeChord = chordStartSlots[nextChordIndex - 1].chord
                    } else if !chordStartSlots.isEmpty {
                        activeChord = chordStartSlots[0].chord
                    }
                    var useFlats = false
                    if activeChord.contains("b") || (activeChord.hasPrefix("F") && !activeChord.hasPrefix("F#")) { useFlats = true }
                    else if activeChord.hasPrefix("Cm") || activeChord.hasPrefix("Dm") || activeChord.hasPrefix("Gm") { useFlats = true }

                    let sharpNames = ["C", "C#", "D", "D#", "E", "F", "F#", "G", "G#", "A", "A#", "B"]
                    let flatNames  = ["C", "Db", "D", "Eb", "E", "F", "Gb", "G", "Ab", "A", "Bb", "B"]
                    let noteNames = useFlats ? flatNames : sharpNames
                    let safePitch = max(0, min(127, qNote.midiPitch))
                    let octave = (safePitch / 12) - 1
                    let pitchClass = ((safePitch % 12) + 12) % 12
                    pitchStr = "\(noteNames[pitchClass])/\(octave)"
                }

                // 挂载倚音
                var generatedGraces: [GeneratedGraceNote] = []
                // 🌟 乐理排版升级：单倚音用带斜杠的 8 分音符，连续倚音组强制用无斜杠的 16 分音符双符杠排版！
                let graceDur = qNote.gracePitches.count >= 2 ? "16" : "8"
                for gp in qNote.gracePitches {
                    let gpStr = self.pitchForMIDI(gp, chordStartSlots: chordStartSlots, currentSlotsInMeasure: currentSlotsInMeasure, mainChord: mainChord, nextChordIndex: nextChordIndex)
                    generatedGraces.append(GeneratedGraceNote(pitch: gpStr, duration: graceDur, isRest: false))
                }

                // 使用 GrammarNoteConverter 透传的 terminalType，不再从 MIDI 音高反推
                var noteTag: MusicTheoryTag = tagFromTerminalType(qNote.terminalType)
                // 和弦音 → 永远黑色（最高优先级）
                let groundTruth = detectMusicTheoryTag(midiPitch: qNote.midiPitch, chordName: activeChord)
                if case .chordTone = groundTruth {
                    noteTag = .chordTone
                }
                // 非和弦音 → 色彩音优先（绿 > 蓝）：趋近音验证通过后，
                // 是色彩音→标绿，是避免音→标蓝；趋近音验证失败→用 groundTruth
                else if noteTag == .approachNote {
                    // terminalType=="A" 的趋近音：级进验证（≤2半音）
                    if let nextPitch = nextNonRestPitch, isStepwiseApproach(qNote.midiPitch, nextPitch) {
                        // 趋近音验证通过：色彩音优先（绿 > 蓝）
                        if case .colorTone = groundTruth {
                            noteTag = .colorTone  // 色彩音+趋近音 → 绿色
                        } else {
                            // 保留趋近音标签(蓝色) — 避免音+趋近音
                        }
                    } else {
                        noteTag = groundTruth
                    }
                } else {
                    // 非 A 终端（X/L/S 等）：声学趋近检测
                    // 若与下一非休止音 ±1 半音级进（对齐 Java Note.adjacentPitch）即趋近；
                    // 方案甲：合法落点对齐吸附层 / Java RectifyPitchesCommand 的 usableTones =
                    // 和弦音 + 色彩音（spell + color）——下一音是和弦音【或色彩音】都算解决，
                    // 因此"半音蹭到绿色彩音"的外音标为蓝色趋近，而不是红色避免音（看到=听到）。
                    // 注意：跨和弦趋近可能漏判（此处检查当前和弦 activeChord，rectify 检查下一音位置和弦），本次不动。
                    if let nextPitch = nextNonRestPitch,
                       abs(nextPitch - qNote.midiPitch) == 1 {
                        let nextTag = detectMusicTheoryTag(midiPitch: nextPitch, chordName: activeChord)
                        if nextTag == .chordTone || nextTag == .colorTone {
                            // 声学趋近音验证通过：色彩音优先（绿 > 蓝）
                            if case .colorTone = groundTruth {
                                noteTag = .colorTone  // 自身就是色彩音+趋近 → 绿色
                            } else {
                                noteTag = .approachNote  // 避免音半音解决到和弦/色彩音 → 蓝色趋近
                            }
                        } else {
                            noteTag = groundTruth
                        }
                    } else {
                        noteTag = groundTruth
                    }
                }
                
                // 🔍 排查日志（诊断"色彩音被标蓝"：蓝趋近/红外音都打印判色所用和弦与时间窗，零行为改动）
                if noteTag == .foreignTone || noteTag == .chordTone || noteTag == .approachNote {
                    let groundTruth2 = detectMusicTheoryTag(midiPitch: qNote.midiPitch, chordName: activeChord)
                    #if DEBUG
                    let dbgPC = ((qNote.midiPitch % 12) + 12) % 12
                    let dbgWindows = chordStartSlots.map { "\($0.chord)@\($0.startSlot)" }.joined(separator: ",")
                    dprint("🔍 [TAG-TRACE] midi=\(qNote.midiPitch) pc=\(dbgPC) activeChord=\(activeChord) slotInMeasure=\(currentSlotsInMeasure) windows=[\(dbgWindows)] terminal=\(qNote.terminalType ?? "nil") next=\(nextNonRestPitch.map(String.init) ?? "nil") → tag=\(noteTag) groundTruth=\(groundTruth2)")
                    #endif
                }
                //dprint("【最终输出音符】 和弦=\(activeChord) midi=\(qNote.midiPitch) terminalType=\(qNote.terminalType ?? "nil") → tag=\(noteTag)")
                
                measureNotes.append(GeneratedNote(
                    pitch: pitchStr,
                    tag: noteTag,
                    isRest: qNote.isRest,
                    duration: encodedDuration,
                    isTriplet: vf.tuplet > 0, // 🌟 恢复：真正通知 VexFlow 这是一组需要画连音括号的音符！
                    isTieStart: qNote.isTieStart,
                    isTieEnd: qNote.isTieEnd,
                    graceNotes: generatedGraces
                ))

                currentSlotsInMeasure += qNote.durationSlots
            }

            tempMeasures.append(GeneratedMeasure(
                chord: mainChord,
                notes: measureNotes,
                chordAnnotations: chordAnnotations,
                sectionName: sectionName,
                slotsPerMeasure: slotsPerMeasure,
                chordSlots: chordStartSlots
            ))
        }

        // ==============================================================
        // 🌟 联合探针：出厂前全景核对单 (采用无损 Slots 核验)
        //dprint("\n================ 🎼 Swift端: 乐谱生成最终核对清单 ================")
        hasLayoutWarning = false
        hasCrossGrid = false
        hasOrphanTie = false
        for (mi, measure) in tempMeasures.enumerated() {
            var totalSlots = 0
            var noteDetails: [String] = []

            for note in measure.notes {
                let parts = note.duration.components(separatedBy: "_t")
                let base = parts[0].replacingOccurrences(of: "r", with: "").replacingOccurrences(of: "d", with: "")
                let hasDot = parts[0].contains("d")
                let tup = parts.count > 1 ? (Int(parts[1]) ?? 0) : 0
                
                var baseSlot = 120
                switch base {
                case "w": baseSlot = 480; case "h": baseSlot = 240; case "q": baseSlot = 120
                case "8": baseSlot = 60; case "16": baseSlot = 30; case "32": baseSlot = 15; default: break
                }
                if hasDot { baseSlot = Int(Double(baseSlot) * 1.5) }
                
                if tup == 3 { baseSlot = Int(Double(baseSlot) * 2.0/3.0) }
                else if tup == 5 { baseSlot = Int(Double(baseSlot) * 4.0/5.0) }
                else if tup == 7 { baseSlot = Int(Double(baseSlot) * 4.0/7.0) }
                
                totalSlots += baseSlot
                let tieStr = note.isTieStart ? "->" : (note.isTieEnd ? "<-" : "")
                let restStr = note.isRest ? "R" : ""
                noteDetails.append("[\(note.duration)\(restStr)\(tieStr) | \(baseSlot)s]")
            }

            #if DEBUG
            dprint("小节 \(mi + 1) | 总 Slots: \(totalSlots)")
            #endif
            #if DEBUG
            dprint("  ↳ 音符 (\(measure.notes.count)个): \(noteDetails.joined(separator: ", "))")
            #endif

            if totalSlots != profile.slotsPerMeasure {
                dprint("  ❌ [排版警告] 本小节 Slots 不守恒！偏差: \(totalSlots - profile.slotsPerMeasure)")
                hasLayoutWarning = true
            }
        }
        #if DEBUG
        dprint("==============================================================\n")
        #endif
        
        // 🔍 跨网格 tie 检测——异常时触发重试
        if hasCrossGridTie(in: tempMeasures) {
            #if DEBUG
            dprint("⚠️ [跨网格tie] 检测到跨网格延音线，第 \(retryCount + 1) 次重试")
            #endif
            hasCrossGrid = true
        }
        
        // 🔍 悬挂 tie 检测——异常时触发重试
        if hasOrphanTieStart(in: tempMeasures) {
            #if DEBUG
            dprint("⚠️ [悬挂tie] 检测到悬挂延音线，第 \(retryCount + 1) 次重试")
            #endif
            hasOrphanTie = true
        }
        
        // ── 级数分析：生成调性分析数据（复用已构建的 roadmap，用歌曲调号作为显式主调）──
        // [Guide F4] 级数分析红线：PostProcessorFull 假设 NC 已在构建前过滤（见其 NOCHORD 注释）。
        // Guide 的生成 roadmap 保留了 NC，故分析另用一条剔除 NC 的副本；非 Guide 的 roadmap 本就无 NC，原样传入（硬回归零变化）。
        // 另：选歌/转调时的空谱分析在 generateEmptyRoadmap()，那里本就自建过滤 roadmap，无需改动。
        let analysisRoadmap: JazzRoadmap
        if isGuide {
            let filtered = JazzRoadmap(title: roadmap.title, tempo: roadmap.tempo)
            for block in roadmap.flattenRoadmap() where block.name != "NC" { filtered.append(block: block) }
            analysisRoadmap = filtered
        } else {
            analysisRoadmap = roadmap
        }
        let keyInfo = KeyParser.parseKey(key)
        analysis = PostProcessorFull.analyze(
            roadmap: analysisRoadmap,
            tonicPC: keyInfo.tonicPC,
            mode: keyInfo.mode,
            beatsPerMeasure: Double(tsNum)
        )
        
        // 🌟 全局反向趋近音推导（对齐 Java Coloration.determineColor 反向推导机制）
        // 正向遍历所有音符：如果当前音是和弦音/色彩音(approachable)，
        // 且前一个非休止符与当前音半音相邻(±1半音)，且前一音不是和弦音，
        // 且前一音在反拍上（正拍/强拍不标趋近音，对齐 Java Generator.offbeat gate），
        // 则把前一音标记为趋近音(蓝色)——即使它原本是避免音/外音。
        // 这解决了"非A终端生成的音在音高关系上起到趋近音作用却被标为避免音"的问题。
        let slotsPerBeat = 120  // 一拍=四分音符=120 slots
        let strongBeatsPerMeasure = tsNum <= 3 ? 1 : (tsNum % 2 == 0 ? 2 : (tsNum % 3 == 0 ? 3 : 1))
        let totalSlotsPerMeasure = tempMeasures.first?.slotsPerMeasure ?? 480
        let timeBetweenStrongBeats = totalSlotsPerMeasure / strongBeatsPerMeasure
        
        var prevNonRest: (measureIdx: Int, noteIdx: Int, midi: Int, isOffBeat: Bool)? = nil
        for mi in 0..<tempMeasures.count {
            var slotInMeasure = 0  // 当前音符在小节内的 slot 位置
            for ni in 0..<tempMeasures[mi].notes.count {
                let note = tempMeasures[mi].notes[ni]
                let noteSlots = durationToSlots(note.duration) ?? 60
                
                if !note.isRest {
                    let currMidi = midiNumber(from: note.pitch) ?? -1
                    if currMidi >= 0 {
                        // 拍位判断：正拍(slot%120==0) 或 强拍 → 不标趋近音
                        let isOnBeat = slotInMeasure % slotsPerBeat == 0
                        let isStrongBeat = slotInMeasure % timeBetweenStrongBeats == 0
                        let isOffBeat = !isOnBeat && !isStrongBeat
                        
                        // 当前音是和弦音或色彩音 → 检查前一个非休止符是否半音趋近
                        // 且前一个音必须在反拍上
                        if note.tag == .chordTone || note.tag == .colorTone {
                            if let prev = prevNonRest,
                               prev.isOffBeat,
                               abs(prev.midi - currMidi) == 1 {
                                // 2026-09-06 修复（色彩音优先，绿>蓝）：
                                // 反向回填只应作用于【真正的外音/避免音(foreign)】。原条件只排除了和弦音，
                                // 没排除色彩音，导致主判定(L874/L894)已正确标绿的色彩音（如 B7 的 11 音 E，
                                // 半音蹭向五音 F#），仅因"在反拍+半音趋近"就被覆盖成蓝色趋近音，与主判定
                                // "色彩音优先"自相矛盾。现同时排除 colorTone：合法色彩音保持绿色，
                                // 只有外音半音解决到稳定音时才回填为蓝色趋近。
                                let prevTag = tempMeasures[prev.measureIdx].notes[prev.noteIdx].tag
                                if prevTag != .chordTone && prevTag != .colorTone {
                                    tempMeasures[prev.measureIdx].notes[prev.noteIdx].tag = .approachNote
                                }
                            }
                        }
                        
                        prevNonRest = (mi, ni, currMidi, isOffBeat)
                    }
                }
                slotInMeasure += noteSlots
            }
        }

        // ⏱️ 后处理耗时结束
        let perfPostElapsed = (CFAbsoluteTimeGetCurrent() - perfPostStart) * 1000
        perfTotalPostTime += perfPostElapsed

        finalMeasures = tempMeasures   // 🌟 P0-1: 暂存本次结果，循环结束后通过返回值带回主线程

        retryCount += 1
        } while (hasLayoutWarning || hasCrossGrid || hasOrphanTie) && retryCount < maxRetries

        // [P1修复] 被取消的任务不再走收尾日志与回传（回调侧令牌守卫也会拦截，双保险）。
        if Task.isCancelled { return ([], nil) }

        // ⏱️ 性能分析: 管线总耗时 + 重试次数
        let perfPipelineElapsed = (CFAbsoluteTimeGetCurrent() - perfPipelineStart) * 1000
        dprint("⏱️ [PERF] === 管线总览 === 总耗时: \(String(format: "%.1f", perfPipelineElapsed))ms | " +
              "重试次数: \(retryCount)/\(maxRetries) | " +
              "generateSolo累计: \(String(format: "%.1f", perfTotalGenTime))ms | " +
              "后处理累计: \(String(format: "%.1f", perfTotalPostTime))ms | " +
              "最终音符数: \(finalPhysicalNotes.count) | " +
              "layoutWarning: \(hasLayoutWarning) crossGrid: \(hasCrossGrid) orphanTie: \(hasOrphanTie)")
        return (finalMeasures, analysis)
    }
    
    // MARK: - 跨网格 tie 检测
    private func hasCrossGridTie(in measures: [GeneratedMeasure]) -> Bool {
        for measure in measures {
            let notes = measure.notes
            for i in 0..<(notes.count - 1) {
                let a = notes[i], b = notes[i + 1]
                guard a.isTieStart, b.isTieEnd, !a.isRest, !b.isRest else { continue }
                guard let aSlots = durationToSlots(a.duration),
                      let bSlots = durationToSlots(b.duration) else { continue }
                let aStandard = GridQuantizer.standardSlots.contains(aSlots)
                let bStandard = GridQuantizer.standardSlots.contains(bSlots)
                if aStandard != bStandard { return true }
            }
        }
        return false
    }
    
    private func hasOrphanTieStart(in measures: [GeneratedMeasure]) -> Bool {
        for i in 0..<(measures.count - 1) {
            let currNotes = measures[i].notes
            let nextNotes = measures[i + 1].notes
            guard let last = currNotes.last, last.isTieStart, !last.isRest else { continue }
            guard let first = nextNotes.first else { return true }
            if first.isRest { return true }
            if !first.isTieEnd { return true }
            if last.pitch != first.pitch { return true }
        }
        return false
    }
    
    private func durationToSlots(_ dur: String) -> Int? {
        let cleaned = dur.replacingOccurrences(of: "_t3", with: "")
                         .replacingOccurrences(of: "_t5", with: "")
        let hasDot = cleaned.hasSuffix("d")
        let base = hasDot ? String(cleaned.dropLast()) : cleaned
        var slots = 0
        switch base {
        case "w": slots = 480
        case "h": slots = 240
        case "q": slots = 120
        case "8": slots = 60
        case "16": slots = 30
        case "32": slots = 15
        default: return nil
        }
        if hasDot { slots = slots * 3 / 2 }
        return slots
    }
    
    // MARK: - 辅助：根据 MIDI 音高与当前和弦信息生成正确的拼写字符串
    private func pitchForMIDI(_ midi: Int, chordStartSlots: [(chord: String, startSlot: Int)], currentSlotsInMeasure: Int, mainChord: String, nextChordIndex: Int) -> String {
        var activeChord = mainChord
        if nextChordIndex > 0 && nextChordIndex - 1 < chordStartSlots.count {
            activeChord = chordStartSlots[nextChordIndex - 1].chord
        } else if !chordStartSlots.isEmpty {
            activeChord = chordStartSlots[0].chord
        }
        var useFlats = false
        if activeChord.contains("b") || (activeChord.hasPrefix("F") && !activeChord.hasPrefix("F#")) {
            useFlats = true
        } else if activeChord.hasPrefix("Cm") || activeChord.hasPrefix("Dm") || activeChord.hasPrefix("Gm") {
            useFlats = true
        }
        let sharpNames = ["C", "C#", "D", "D#", "E", "F", "F#", "G", "G#", "A", "A#", "B"]
        let flatNames  = ["C", "Db", "D", "Eb", "E", "F", "Gb", "G", "Ab", "A", "Bb", "B"]
        let noteNames = useFlats ? flatNames : sharpNames
        let safePitch = max(0, min(127, midi))
        let octave = (safePitch / 12) - 1
        let pitchClass = ((safePitch % 12) + 12) % 12
        let name = noteNames[pitchClass]
        return "\(name)/\(octave)"
    }

    
    var body: some View {
        // [C2c-3b-S1.5a] DEBUG 聚合 PadRoot body 求值频率（只计数，Release 空实现），
        // 随 Trading chord marker 的每秒 KEYGATE 行输出 padBody；非该场景无 flush，不保证可见。
        let _ = ChordTradingProbe.padBodyEvaluate()
        GeometryReader { geometry in
            NavigationStack {
                VStack(spacing: 0) {
                    // Lick 编辑器门面：向导 sheet → 编辑器 cover 路由内聚于此（M3a）。
                    lickEditorHost

                    // 顶部工具栏（一直都有侧边栏按钮）
                topToolbar
                
                Divider()
                
                // 主内容区
                if sidebarAsOverlay {
                    // === <950pt：overlay 模式 ===
                    ZStack(alignment: .leading) {
                        mainContent
                            .frame(maxWidth: .infinity)
                        
                        if showSidebar {
                            Color.black.opacity(0.3)
                                .ignoresSafeArea()
                                .onTapGesture {
                                    withAnimation(.easeInOut(duration: 0.2)) {
                                        showSidebar = false
                                    }
                                }
                            
                            SidebarView(
                                playlists: $playlists,
                                selectedPlaylistIndex: $selectedPlaylistIndex,
                                selectedSong: $selectedSong,
                                onImportFromFile: { showFilePicker = true },
                                onImportFromLink: { showImportSheet = true },
                                onNewBlankLick: { showNewLickWizard = true },
                                builtinPlaylistName: builtinLibrary?.name,
                                forSoloistPlaylistName: forSoloistLibrary?.name,
                                standardsPlaylistName: standardsLibrary?.name,
                                practicePlaylistName: practiceLibrary?.name,
                                forSoloistMaster: soloistMasterMap,
                                onDeleteBuiltinSong: { song in hideBuiltinSong(song) },
                                onHideBuiltinPlaylist: { name in hideBuiltinPlaylist(named: name) },
                                onRestoreBuiltinPlaylist: { restoreBuiltinPlaylist() },
                                importedPlaylistNames: Set(importedPlaylists.map { $0.name }),
                                onDeleteImportedGroup: { name in deleteImportedGroup(named: name) },
                                trashItems: trashItems,
                                onMoveSongToTrash: { song, pl in moveSongToTrash(song, from: pl) },
                                onClearMySongs: { clearMySongsToTrash() },
                                onRestoreTrashItem: { item in restoreTrashItem(item) },
                                onDeleteTrashItem: { item in permanentlyDeleteTrashItem(item) },
                                onEmptyTrash: { emptyTrash() },
                                onDeleteLickSong: { song in deleteLickSong(song) },
                                builtinLickDemoIDs: BuiltinLickDemoLoader.builtinDemoDocumentIDs
                            )
                            .frame(width: 280)
                            .background(Color(.systemBackground))
                            .transition(.move(edge: .leading))
                            .zIndex(1)
                        }
                    }
                    .animation(.easeInOut(duration: 0.2), value: showSidebar)
                } else {
                    // === ≥950pt：内联模式——与当前完全相同 ===
                    HStack(spacing: 0) {
                        if showSidebar {
                            SidebarView(
                                playlists: $playlists,
                                selectedPlaylistIndex: $selectedPlaylistIndex,
                                selectedSong: $selectedSong,
                                onImportFromFile: { showFilePicker = true },
                                onImportFromLink: { showImportSheet = true },
                                onNewBlankLick: { showNewLickWizard = true },
                                builtinPlaylistName: builtinLibrary?.name,
                                forSoloistPlaylistName: forSoloistLibrary?.name,
                                standardsPlaylistName: standardsLibrary?.name,
                                practicePlaylistName: practiceLibrary?.name,
                                forSoloistMaster: soloistMasterMap,
                                onDeleteBuiltinSong: { song in hideBuiltinSong(song) },
                                onHideBuiltinPlaylist: { name in hideBuiltinPlaylist(named: name) },
                                onRestoreBuiltinPlaylist: { restoreBuiltinPlaylist() },
                                importedPlaylistNames: Set(importedPlaylists.map { $0.name }),
                                onDeleteImportedGroup: { name in deleteImportedGroup(named: name) },
                                trashItems: trashItems,
                                onMoveSongToTrash: { song, pl in moveSongToTrash(song, from: pl) },
                                onClearMySongs: { clearMySongsToTrash() },
                                onRestoreTrashItem: { item in restoreTrashItem(item) },
                                onDeleteTrashItem: { item in permanentlyDeleteTrashItem(item) },
                                onEmptyTrash: { emptyTrash() },
                                onDeleteLickSong: { song in deleteLickSong(song) },
                                builtinLickDemoIDs: BuiltinLickDemoLoader.builtinDemoDocumentIDs
                            )
                            .frame(width: 280)
                            .transition(.move(edge: .leading))
                            
                            Divider()
                        }
                        
                        mainContent
                            .frame(maxWidth: .infinity)
                    }
                    .animation(.easeInOut(duration: 0.2), value: showSidebar)
                    .onChange(of: showSidebar) { _ in
                        // [方案19] 此处只判断"有无内容"来决定是否逼 WebView 重排，不读取具体音，
                        // 故保持读缓存 generatedSolo（原旋律态 L1770 也写入它、同样非空）；不改读 displayedMeasures。
                        if !generatedSolo.isEmpty {
                            soloVersion = UUID()
                        }
                    }
                }
            }
            .navigationBarTitleDisplayMode(.inline)
            // 和弦音/色彩音字典：右边缘向左滑呼出（与左侧曲目栏镜像对称，不占用工具栏、不压五线谱 WebView 滚谱）
            .overlay(alignment: .trailing) {
                ZStack(alignment: .trailing) {
                    if showChordDictionary {
                        Color.black.opacity(0.22)
                            .ignoresSafeArea()
                            .contentShape(Rectangle())
                            .onTapGesture {
                                withAnimation(.easeInOut(duration: 0.22)) { showChordDictionary = false }
                            }
                            .transition(.opacity)
                        Group {
                            // [旧码封存 P2.3] 右缘左滑原为「和弦音/色彩音字典」ChordDictionaryView（现移至设置卡问号帮助）：
                            // if geometry.size.width < 1000 {
                            //     ChordDictionaryView(isPresented: $showChordDictionary).frame(maxWidth: .infinity, maxHeight: .infinity)
                            // } else {
                            //     ChordDictionaryView(isPresented: $showChordDictionary).frame(width: min(780, geometry.size.width * 0.96)).frame(maxHeight: .infinity)
                            // }
                            if geometry.size.width < 1000 {
                                // [P2.3] 竖屏 iPad / 紧凑分屏：致谢页全屏
                                licensesDrawerContent
                                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                            } else {
                                // [P2.3] 横屏 iPad：致谢页右侧抽屉（沿用 780 宽）
                                licensesDrawerContent
                                    .frame(width: min(780, geometry.size.width * 0.96))
                                    .frame(maxHeight: .infinity)
                            }
                        }
                        .background(Color(.systemGroupedBackground))
                        .shadow(color: Color.black.opacity(0.18), radius: 18, x: -4, y: 0)
                        .transition(.move(edge: .trailing))
                    } else {
                        // 仅屏幕右边缘热区；垂直方向排除顶部导航栏与底部控制栏（56pt），
                        // 避免边缘手势拦截底部 Solo 生成等按钮的点击（mini6 真机手指接触面积大易误触发）
                        EdgePanProxy(edge: .right) {
                            withAnimation(.easeInOut(duration: 0.25)) { showChordDictionary = true }
                        }
                        .frame(width: 24)
                        .padding(.top, 60)
                        .padding(.bottom, 76)
                        .ignoresSafeArea()
                    }
                }
                .animation(.easeInOut(duration: 0.25), value: showChordDictionary)
            }
            // [专题35-百科] 大师百科：左边缘向右滑呼出（与右滑致谢镜像对称）
            .overlay(alignment: .leading) {
                ZStack(alignment: .leading) {
                    if showEncyclopedia {
                        Color.black.opacity(0.22)
                            .ignoresSafeArea()
                            .contentShape(Rectangle())
                            .onTapGesture {
                                withAnimation(.easeInOut(duration: 0.22)) { showEncyclopedia = false }
                            }
                            .transition(.opacity)
                        Group {
                            if geometry.size.width < 1000 {
                                // 竖屏 / 紧凑分屏：全屏
                                encyclopediaDrawerContent
                                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                            } else {
                                // 横屏 iPad：左侧抽屉（780 宽）
                                encyclopediaDrawerContent
                                    .frame(width: min(780, geometry.size.width * 0.96))
                                    .frame(maxHeight: .infinity)
                            }
                        }
                        .background(Color(.systemGroupedBackground))
                        .shadow(color: Color.black.opacity(0.18), radius: 18, x: 4, y: 0)
                        .transition(.move(edge: .leading))
                    } else {
                        // 仅屏幕左边缘热区；垂直方向排除顶部导航栏与底部控制栏，避免误拦截
                        EdgePanProxy(edge: .left) {
                            withAnimation(.easeInOut(duration: 0.25)) { showEncyclopedia = true }
                        }
                        .frame(width: 24)
                        .padding(.top, 60)
                        .padding(.bottom, 76)
                        .ignoresSafeArea()
                    }
                }
                .animation(.easeInOut(duration: 0.25), value: showEncyclopedia)
            }
            // 设置面板
            .sheet(isPresented: $showSettings) {
                SettingsView(
                    lowNoteMidi: $lowNoteMidi,
                    highNoteMidi: $highNoteMidi
                )
            }
            // 导入乐谱弹窗
            .sheet(isPresented: $showImportSheet) {
                ImportPlaylistView { name, songs in
                    // 统一入口：仅 1 首且无歌单名→My Songs；否则同名分组合并、新名字建组
                    let outcome = importSongsUnified(songs, proposedName: name)
                    importSkippedCount = outcome.skipped
                    importedTotalCount = outcome.newSongs.count
                    mixedAlertCount = outcome.newSongs.filter { $0.hasMixedTimeSignature }.count

                    // 5 路提示：仅 New>0 + 无混合 + 无跳过 = 不弹窗
                    let hasMixed = mixedAlertCount > 0
                    let hasSkipped = importSkippedCount > 0
                    let hasNew = importedTotalCount > 0
                    showImportResultAlert = hasMixed || hasSkipped || !hasNew
                }
            }
            .sheet(isPresented: $showPaywall) {
                PaywallView {
                    showPaywall = false
                    if let pending = pendingMasterAlgorithm {
                        selectedAlgorithm = pending
                        pendingMasterAlgorithm = nil
                    }
                }
                .environmentObject(iapManager)
            }
            // [Key Section 术语] 点击术语后的解释卡片
            .sheet(isPresented: $showTermCard) {
                if let entry = selectedTermEntry {
                    TermExplanationCard(entry: entry, onOpenGlossary: {
                        glossaryHighlight = entry.term
                        showTermCard = false
                        showGlossary = true
                    })
                    .presentationDetents([.height(260), .large])
                }
            }
            // [Key Section 术语] 完整术语词典
            .sheet(isPresented: $showGlossary) {
                TermGlossary(highlightedTerm: glossaryHighlight)
            }
            // [P1] 随当前模式变化的设置卡片
            // [旧码封存 P2.3b] 原用系统 .sheet(formSheet) 呈现设置卡，iPad 卡宽高固定偏大、空旷：
            // .sheet(isPresented: $showModeSettings) { ModeSettingsCard(group:…, …) }
            // [P2.3b] 改为自定义居中紧凑卡片（宽随内容、高随内容），半透明遮罩点按关闭；子视图实现见 modeSettingsOverlay（showModeSettings 声明处）：
            .overlay { modeSettingsOverlay }
            .animation(.easeInOut(duration: 0.22), value: showModeSettings)
            // 系统文件选择器（从文件导入）
            .sheet(isPresented: $showFilePicker) {
                DocumentPickerView(
                    onPick: { url in
                        showFilePicker = false
                        isLoadingFile = true
                        DispatchQueue.global(qos: .userInitiated).async {
                            let result = Self.importFromFile(url: url)
                            DispatchQueue.main.async {
                                isLoadingFile = false
                                handleImportResult(result)
                            }
                        }
                    },
                    onError: {
                        showFilePicker = false
                        showFileReadError = true
                    }
                )
            }
            .alert(NSLocalizedString("Import Complete", comment: ""), isPresented: $showImportResultAlert) {
                Button("OK") {}
            } message: {
                if let fileError = fileImportError {
                    Text(fileError)
                } else if let note = importReportNote {
                    Text(note)
                } else if importedTotalCount == 0 {
                    Text(NSLocalizedString("All songs already exist.", comment: ""))
                } else if mixedAlertCount > 0 && importSkippedCount > 0 {
                    Text(String(format: NSLocalizedString(
                        "Successfully imported %d songs, skipped %d duplicates. %d songs with mixed time signatures are partially supported.",
                        comment: ""), importedTotalCount, importSkippedCount, mixedAlertCount))
                } else if mixedAlertCount > 0 {
                    Text(String(format: NSLocalizedString(
                        "Successfully imported %d songs. %d songs with mixed time signatures are partially supported (shown in primary time signature).",
                        comment: ""), importedTotalCount, mixedAlertCount))
                } else {
                    Text(String(format: NSLocalizedString(
                        "Successfully imported %d songs, skipped %d duplicates.",
                        comment: ""), importedTotalCount, importSkippedCount))
                }
            }
            .alert(NSLocalizedString("Cannot Read File", comment: ""), isPresented: $showFileReadError) {
                Button("OK") {}
            } message: {
                Text(NSLocalizedString(
                    "The file could not be read. Please download it in the Files app first.",
                    comment: ""))
            }
        }
        // 启动时默认选中第一首歌
        .onAppear {
            #if DEBUG
            NSLog("🌐 [Lick DIAG] onAppear enter t=%.3f", CACurrentMediaTime())
            #endif
            // [MIDI Passthrough] 启动常驻直通引擎：检测到键盘即发声、零渲染（单例首次访问建立独立 client）
            _ = MIDIPassthrough.engine
            // 音频中断（来电/Siri/闹钟）或耳机拔出时，同步播放按钮状态（与用户手动点暂停同语义）
            JazzMidiPlayer.shared.onExternalPlaybackChange = { isPlaying, isPaused in
                self.isPlaying = isPlaying
                self.isPaused = isPaused
            }
            // [PianoRoll M1] backing 快照：弱持有 store，仅主线程值拷贝入库。
            JazzMidiPlayer.shared.onBackingPrepared = { [weak pianoRollStore] snapshot in
                Task { @MainActor in
                    pianoRollStore?.applyBacking(snapshot)
                }
            }
            // [M3-a2.1] 卷帘 Trading 自然结束/手动停止事件桥（Coordinator 长生命周期，onAppear 幂等重设）。
            // 播放时钟 provider 改为会话级注入：随 beginTrading(...) 与 rollToken/window 同批绑定，
            // 不再在此 onAppear 一次性装配（旧桥被 configureSolo/stop/reset 清空后不重注，播放头钉 0）。
            // 结束回调区分“自然结束保留末位”与“手动停止归零”。
            let m3RollStore = pianoRollStore
            let m3Coordinator = tradingCoordinator
            m3Coordinator.onTradingNaturalFinish = { [weak m3RollStore] finalSlot in
                m3RollStore?.finishTrading(finalRawSlot: finalSlot)
            }
            m3Coordinator.onTradingManualStop = { [weak m3RollStore] in
                m3RollStore?.stopTradingPlayback(resetHead: true)
            }
            // [M2-b LiveKeys] 播放器后台线程回调 → 仅跳主线程入 store；不在音频线程持锁/改 UI。
            // [C2c-3b-S1.5a] box.store 为稳定引用，先取局部常量再 weak 捕获，
            // 避免对计算属性使用捕获列表的语义歧义。
            let keyStore = keyStoreBox.store
            JazzMidiPlayer.shared.onKeyVisual = { [weak keyStore] pitch, channel, isOn in
                Task { @MainActor in
                    // [C2c-3b-S1.5a] PadRoot 不再因键灯 counts 订阅而整体刷新；
                    // 键灯直接写入 store，由可见的键盘叶子视图自行观察。
                    keyStore?.apply(pitch: pitch, channel: channel, isNoteOn: isOn)
                }
            }
            JazzMidiPlayer.shared.onKeyVisualReset = { [weak keyStore] channel in
                Task { @MainActor in
                    keyStore?.reset(channel: channel)
                }
            }
            installPracticePlaylistIfNeeded()   // [Practice] 把练习曲集插到 My Songs 之后、Classic 之前
            // [隐藏] For Soloist 歌单本批不暴露；install 方法、BuiltinForSoloistLibrary 与 Soloist 引擎/百科/徽章/门控全部保留备用
            // installForSoloistPlaylistIfNeeded()
            installStandardsPlaylistIfNeeded()  // [Jazz Standards] 插到 For Soloist 之后、Classic 之前
            installBuiltinPlaylistIfNeeded()   // 把 Classic Jazz 追加到 My Songs 之后
            installImportedPlaylistsIfNeeded() // 用户导入的命名歌单排在 Classic Jazz 之后
            installLickPlaylistIfNeeded()      // [Lick Collection] 内置组组装完后插到末尾；已存在原地刷新
            reorderBuiltinPlaylists()           // 固定顺序兜底重排：My Songs → Exercises → Standards → Classic → 导入/Lick
            #if DEBUG
            NSLog("🌐 [Lick DIAG] onAppear installs done t=%.3f", CACurrentMediaTime())
            #endif
            loadExternalMelodies()             // 重建外部导入旋律索引
            rebuildLickMelodiesIntoIndex()     // [Lick Collection] adapter 现算，独立于导入目录成败（C2）
            #if DEBUG
            NSLog("🌐 [Lick DIAG] onAppear loadExternalMelodies done t=%.3f", CACurrentMediaTime())
            #endif
            cleanupOrphanedMelodyFiles()       // 后台清理无引用的 ImportedMelodies 文件
            if selectedSong == nil {
                selectedSong = currentPlaylist.songs.first
            }
            if let song = selectedSong {
                tempo = song.tempo
                selectedKey = song.key
                selectedStyle = matchStyleMode(from: song.style)
            }
            #if DEBUG
            NSLog("🌐 [Lick DIAG] onAppear exit t=%.3f", CACurrentMediaTime())
            #endif
        }
        #if DEBUG
        .task {
            // [LSTM P1] DEBUG-only 测试钩子：仅当启动参数含 -lstm / -autogen 时动作，正常路径惰性。
            let dbgArgs = ProcessInfo.processInfo.arguments
            if dbgArgs.contains("-lstm") {
                LSTMDebugSwitch.useLSTM = true
            }
            if dbgArgs.contains("-landscape") {
                DebugOrientationDelegate.forceLandscapeIfNeeded()
            }
            if let si = dbgArgs.firstIndex(of: "-song"), si + 1 < dbgArgs.count {
                let needle = dbgArgs[si + 1]
                installBuiltinPlaylistIfNeeded()
                var found = playlists.flatMap({ $0.songs }).first(where: { ($0.title ?? "").localizedCaseInsensitiveContains(needle) })
                if found == nil {
                    for _ in 0..<20 {
                        try? await Task.sleep(nanoseconds: 50_000_000)
                        installBuiltinPlaylistIfNeeded()
                        found = playlists.flatMap({ $0.songs }).first(where: { ($0.title ?? "").localizedCaseInsensitiveContains(needle) })
                        if found != nil { break }
                    }
                }
                if let match = found {
                    selectedSong = match
                    tempo = match.tempo
                    selectedKey = match.key
                }
            }
            if dbgArgs.contains("-autogen") {
                for _ in 0..<30 where selectedSong == nil {
                    try? await Task.sleep(nanoseconds: 100_000_000)
                }
                try? await Task.sleep(nanoseconds: 800_000_000)
                let jumpToSolo: Bool = !dbgArgs.contains("-showoriginal")
                runJazzGenerationPipeline(jumpToSolo: jumpToSolo)
            }
        }
        #endif
        .onDisappear {
            // [MET-1a] 真正离开 Pad 的兜底停止（clickSampler 不随播放器 stop 清理）。
            metronome.stop()
            generationTask?.cancel()   // 🌟 P0-1: 离开页面时取消后台生成，避免白跑
            // [P1修复] 退页作废旧令牌；被取消任务回调会被守卫拦截、不再执行 isGenerating=false，
            // 而 onAppear 不复位转圈，故此处必须显式复位，避免退页再回转圈常驻/生成键永久禁用。
            generationToken = UUID()
            isGenerating = false
        // [PianoRoll M1] 单例闭包清理，避免离开后旧回调写脏 Store。
        JazzMidiPlayer.shared.onBackingPrepared = nil
        // [M2-b LiveKeys] 同步清理键灯闭包。
        JazzMidiPlayer.shared.onKeyVisual = nil
        JazzMidiPlayer.shared.onKeyVisualReset = nil
        }
        .onChange(of: selectedSong) { newSong in
            // [MET-1a] 切歌必停；新拍号在下次点亮时重新解析。
            metronome.stop()
            // [C1 和弦谱] 切歌不记忆谱式，回五线谱。
            chordScoreMode = .notation
            // [C1b-r1] 切歌一律关闭 Roadmap 分析，默认干净谱面（转调不改 selectedSong，不会走到这里）。
            showAnalysis = false
            if let song = newSong {
                // [For Soloist 方案甲] 资源联动：仅在该歌单内临时切到对应大师，离开恢复用户原值
                if let targetResource = forSoloistLibrary?.resource(for: song) {
                    // 进入 For Soloist：仅在进入的第一首保存真正的全局原值，避免连续切歌覆盖
                    if savedResourceBeforeSoloist == nil {
                        savedResourceBeforeSoloist = SoloistResourceDirectory.selectedResource
                    }
                    if SoloistResourceDirectory.selectedResource != targetResource {
                        SoloistResourceDirectory.setSelectedResource(targetResource)
                    }
                    // 直接同步 solo 乐器，不依赖 @AppStorage 跨源监听，保证各设备/iOS 版本行为一致
                    if let d = SoloistResourceDirectory.descriptor(for: targetResource) {
                        soloInstrument = d.fallbackAlgorithm.soloInstrument
                    }
                } else if let saved = savedResourceBeforeSoloist {
                    // 离开 For Soloist：恢复用户原有全局偏好，并清除暂存
                    SoloistResourceDirectory.setSelectedResource(saved)
                    if let d = SoloistResourceDirectory.descriptor(for: saved) {
                        soloInstrument = d.fallbackAlgorithm.soloInstrument
                    }
                    savedResourceBeforeSoloist = nil
                }
                // [M2-10] 切歌：停掉可能在跑的 Trading 会话，并清旧累积谱，避免显示/启动串到旧歌
                tradingCoordinator.stop()
                TradingDisplay.shared.clear()
                // [P1修复] 切歌：立即取消上一首在途生成、换发令牌、复位转圈；旧任务回调令牌不符无法覆盖新曲（STA-001/002/003）。
                self.generationTask?.cancel()
                self.generationToken = UUID()
                self.isGenerating = false
                // [方案21] 换曲：尚无新即兴→胶囊隐藏，默认看原旋律，重置本组已生成标记
                self.hasGeneratedImprovisation = false
                self.showOriginalMelody = true
                self.didGenerateInCurrentGroup = false
                tempo = song.tempo
                selectedKey = song.key
                selectedStyle = matchStyleMode(from: song.style)

                JazzMidiPlayer.shared.stop()
                playingNoteId = ""
                activeMidiNotes = []

                // [反复展开 v2] 切歌时计算导入警告（导航优先）
                if song.navigationNotExpanded {
                    self.importWarningMessage = "Navigation shown but not playable: this score's D.S./Coda structure couldn't be resolved"
                } else if song.repeatsNotExpanded {
                    self.importWarningMessage = "Repeats shown but not playable: this score's repeat structure is incomplete"
                } else {
                    self.importWarningMessage = nil
                }

                // 🌟 新增2：顺手修复切歌时的 UI 播放按钮状态残留 Bug
                self.isPlaying = false
                self.isPaused = false

                // [Repeat fix] 切歌统一复位 N 遍状态，避免上一首 playbackMeasures 残留被误当多遍长数组播放
                self.generatedSoloRepeats = []
                self.playbackMeasures = []
                self.currentRepeatIndex = 0
                self.measuresPerRepeat = 0

                // [PianoRoll M1-r1] 切歌清空旧镜像/播放头；保留卷帘面板打开显示空态，不强制收起。
                pianoRollStore.reset()
                liveKeyStore.reset()   // [M2-b] 切歌清灯
                // [C2a] 切歌清空和弦谱跟随 descriptor/高亮/挂起态（轮询随 chord 视图消失停止）。
                chordFollow.resetForSongChange()

                if let builtinMelody = melody(for: song) {
                    // 内置 Classic Jazz：直接铺原曲旋律（自带和弦），选完即可看、即可播放，不走骨架/算法
                    self.generatedSolo = builtinMelody
                    self.hasGeneratedSolo = true   // 让播放控制可用（它们只认这个开关）
                    self.isShowingBuiltinMelody = true
                    self.soloVersion = UUID()
                    // [新增 2026-09-23] 铺原旋律分支此前不刷新级数，#按钮会显示上一首的陈旧分析；此处按本曲重建
                    self.currentAnalysis = self.buildSongAnalysis(forSong: song, key: self.selectedKey)
                    self.refreshKeySections(forSong: song, key: self.selectedKey) // [J3]
                } else {
                    // 用户导入的 iRealPro 歌：维持现状——先出和弦骨架，等用户点生成
                    self.isShowingBuiltinMelody = false
                    self.hasGeneratedSolo = false
                    self.generateEmptyRoadmap()
                }
            }
        }
        .onChange(of: selectedKey) { newKey in
            // [Repeat] 转调：先清旧调重复状态，各分支再按需重建（runJazzGenerationPipeline 会重新填充）
            generatedSoloRepeats = []
            playbackMeasures = []
            currentRepeatIndex = 0
            measuresPerRepeat = 0
            // [方案21] 不再要求"目标调≠原始调"：转回初始调也进入流程，由现有逻辑自然还原（半音差为 0 时
            // transposeMeasures 直接返回原始旋律），避免转回初始调时整块跳过、谱面停在上一个调。
            if let originalKey = selectedSong?.key {
                // [方案21] 三组统一：已在本组生成→按新调重算 Solo 缓存（不抢当前 Original/Solo 视图）；
                // 只铺了原旋律未生成→整数半音转原旋律（R3：音符与和弦载体同步转）；纯骨架→刷新骨架。
                if didGenerateInCurrentGroup {
                    // Guide/Basic/Master 已在本组点过生成 → 重跑对应算法（Transform 开则取新随机，属既有行为）
                    runJazzGenerationPipeline(jumpToSolo: false)
                } else if let s = selectedSong, let orig = melody(for: s) {
                    // 仅铺了内置原旋律、从未在本组生成 → 转原旋律继续铺，不跳成 guide/grammar solo
                    // 转回初始调时 semis=0，transposeMeasures 直接返回原始旋律，精确还原、无累积误差。
                    let semis = Self.semitoneDifference(from: originalKey, to: newKey)
                    let transposed = MelodyTransformAdapter.transposeMeasures(
                        orig, by: semis, preferSharps: Self.isSharpKey(newKey))
                    self.generatedSolo = transposed
                    self.soloVersion = UUID()
                    // [新增 2026-09-23] 原旋律未生成即转调：级数同步换到新调（与选歌分支同根因的对称路径）
                    self.currentAnalysis = self.buildSongAnalysis(forSong: s, key: newKey)
                    self.refreshKeySections(forSong: s, key: newKey) // [J3]
                } else {
                    // 只是一张骨架谱：转调后仅刷新和弦骨架（原行为）
                    generateEmptyRoadmap()
                }
            } else {
                // 仅当歌曲缺少原始调信息时才会到这里：无原始调可参照，保持上一状态，不做转调。
            }
        }
        .onChange(of: tempo) { newTempo in
            // 实时调整播放速度（播放中也能调）
            JazzMidiPlayer.shared.setTempo(Double(newTempo))
            // [MET-1a] free 节拍器运行中则按新 BPM 重建；未运行仅更新待生效值。
            metronome.update(bpm: newTempo)
        }
        // [方案21] 原 4 个 melody 加花失效 onChange（乐手/圆点/色彩档变化即回退原旋律）已删除：
        // Guide/Basic/Master 改这些设置统一"下次点生成生效"，不自动清当前结果。
        .onChange(of: horizontalSizeClass) { newSizeClass in
            if newSizeClass == .compact {
                withAnimation { showSidebar = false }
            }
        }
        .overlay {
            if isLoadingFile {
                Color.black.opacity(0.3)
                    .ignoresSafeArea()
                    .overlay {
                        VStack(spacing: 12) {
                            ProgressView()
                                .scaleEffect(1.5)
                            Text(NSLocalizedString("正在导入…", comment: ""))
                                .font(.headline)
                                .foregroundColor(.white)
                        }
                    }
            }
        }
        .preference(key: ToolbarSizeKey.self, value: geometry.size)
    }
    .onPreferenceChange(ToolbarSizeKey.self) { size in
        toolbarSize = size
    }
    .onOpenURL { url in handleURLImport(url) }
}

// MARK: - 智能风格嗅探
    private func matchStyleMode(from style: String) -> MixerDisplayMode {
        let lower = style.lowercased()
        // [P3-e]+[P3-f] 手写 Simple 已全部下架，嗅探一律映射同族 Java .sty；
        //        所有返回值（含兜底）均为 .sty 项，绝不落到任何被删的手写型。
        // 旧码封存：
        // if lower.contains("waltz") || lower.contains("3/4") { return .waltz }
        // if lower.contains("latin") ... { return .latin }
        // if lower.contains("ballad") { return .ballad }
        // return .swing
        if lower.contains("waltz") || lower.contains("3/4") { return .styWaltz }
        // [P3-f] 旧手写映射封存：if lower.contains("bossa") { return .bossa }
        if lower.contains("bossa") { return .styBossa }
        if lower.contains("latin") || lower.contains("samba") || lower.contains("rhumba") || lower.contains("mambo") { return .styLatin }
        // [P3-f] 旧手写映射封存：if lower.contains("afro") || lower.contains("african") { return .afro }
        if lower.contains("afro") || lower.contains("african") { return .styAfrican }
        if lower.contains("ballad") { return .styBallad }
        // [P3-f] 旧手写映射封存：if lower.contains("blues") || lower.contains("shuffle") { return .blues }
        if lower.contains("blues") || lower.contains("shuffle") { return .styShuffle }
        // [Practice] 新增：Funk
        if lower.contains("funk") { return .styFunk }
        // [Practice] 新增：Folk Rock / Pop Rock
        if lower.contains("folk rock") || lower.contains("pop rock") || lower.contains("rock pop") { return .styFolkRock }
        return .stySwing
    }
    
    // MARK: - 🌟 P0-2 触觉反馈（工具栏按钮用）
    private func triggerImpactHaptic(_ style: UIImpactFeedbackGenerator.FeedbackStyle) {
        UIImpactFeedbackGenerator(style: style).impactOccurred()
    }

    // MARK: - 顶部工具栏
    private var topToolbar: some View {
        VStack(spacing: 8) {
            HStack(spacing: 0) {
                // ===== 左栏 280pt =====
                if horizontalSizeClass != .compact {
                HStack(spacing: 12) {
                    Button(action: {
                        triggerImpactHaptic(.light)   // 🌟 P0-2
                        withAnimation(.easeInOut(duration: 0.2)) {
                            showSidebar.toggle()
                        }
                    }) {
                        Image(systemName: "sidebar.left")
                            .font(.system(size: 18, weight: .medium))
                            .foregroundColor(showSidebar ? .accentColor : .secondary)
                            .frame(width: 44, height: 44)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(PressableButtonStyle())
                    
                    Text(selectedSong?.title ?? NSLocalizedString("未选择歌曲", comment: ""))
                        .font(.system(size: sidebarAsOverlay ? (isVerySmallScreen ? 13 : 14) : 15, weight: .semibold))
                        .lineLimit(1)
                        .truncationMode(.tail)
                        // P2 工具栏紧凑化：竖屏收窄歌名（标签尺寸均不变），为右侧播放/生成键腾位；mini 80、11寸竖 96
                        .frame(width: sidebarAsOverlay ? (isVerySmallScreen ? 80 : 96) : nil, alignment: .leading)
                }
                .padding(.horizontal, 18)
                .frame(width: sidebarAsOverlay ? nil : 280, alignment: .leading)
                }
                
                // ===== 右栏 =====
                HStack(spacing: 12) {
                if selectedSong != nil {
                    // 算法组
                    // [P2.2 R2 20261009] 紧凑竖屏（744/820/834）Menu 与 Settings 图标间距 12→6，
                    //   为 mini 档 Menu 加宽到 86 回收 6pt（弹性余量 E 保持 +4）；两控件视觉图标间距仍约 19pt、热区不重叠。
                    // [旧码封存 P2.2a 20261009] mini 竖原间距 6（改 GuideTone 后菜单需 +6pt 容纳，仅此档回收）：
                    // HStack(spacing: isCompactPortrait ? 6 : 12) {
                    // [P2.2a] 仅 mini 竖(showCompactLabels) spacing 收 0 给菜单腾 6pt；Settings 44 框自带约 13pt 内留白，胶囊到滑块视觉间距仍约 11–13pt、热区不重叠；Air11/Pro11 竖仍 6
                    HStack(spacing: showCompactLabels ? 0 : (isCompactPortrait ? 6 : 12)) {
                    // 算法组：Guide/Grammar/Learning 下拉（宽度取 segmentedControlMaxWidth，固定不被压缩）
                    Menu {
                        // [旧码封存 P2] ForEach([ImproAlgorithmGroup.guide, .basic, .master, .learning], id: \.self) { grp in
                        ForEach([ImproAlgorithmGroup.guide, .grammar, .learning, .trading], id: \.self) { grp in
                            Button {
                                // [P2.1 20261009] 切组前先记忆旧组选中（必须在 selectedAlgorithmGroup 覆盖前取值）；
                                //   Grammar/ Learning 各自记住，Guide 无算法列表不记。
                                let oldGroup = selectedAlgorithmGroup
                                let oldList = currentAlgorithmList   // 仍为旧组列表
                                let oldAlgo = selectedAlgorithm
                                if oldGroup == .grammar, oldList.contains(oldAlgo) {
                                    lastGrammarAlgorithm = oldAlgo
                                } else if oldGroup == .learning, oldList.contains(oldAlgo) {
                                    lastLearningAlgorithm = oldAlgo
                                }
                                // [M2-10] 切组：停掉可能在跑的 Trading 会话，并清旧累积谱
                                tradingCoordinator.stop()
                                TradingDisplay.shared.clear()
                                // [M3-a2] 离开 Trading 链路：运行中已由 manual 回调归零（幂等），
                                // 自然结束态在此显式关闭 Trading 传输并归零播放头。
                                pianoRollStore.stopTradingPlayback(resetHead: true)
                                selectedAlgorithmGroup = grp
                                // [P1.5a 20261009] 切换链路即把调音台 TRANSFORM 区全部状态复位为初始未选择态，
                                //   避免「切到 Learning 后圆点置灰但仍点亮」的歧义：圆点关、✝ 星光关、乐手回 My、宽度回 Conservative
                                enableTransform = false
                                guideColorEnabled = false
                                selectedTransformMusician = TransformMusicianRegistry.defaultMusician
                                transformWidthRaw = ColorPaletteMode.conservative.rawValue
                                // [方案21] 切到新组即视为新组未生成：三个标记一并重置，转调分支判断才干净；胶囊隐藏直到新组生成
                                didGenerateInCurrentGroup = false
                                hasGeneratedImprovisation = false
                                showOriginalMelody = true
                                // [新 20261102] 切链路即把谱面恢复到该曲初始状态，不残留旧链路 generatedSolo：
                                //   先停普通回放；有内置原旋律→铺原旋律（转调感知），无旋律→铺和弦骨架。
                                JazzMidiPlayer.shared.stop()
                                playingNoteId = ""
                                activeMidiNotes = []
                                startMeasureIndex = 0
                                isPlaying = false
                                isPaused = false
                                // [Repeat] 切链路：清普通链路重复状态
                                generatedSoloRepeats = []
                                playbackMeasures = []
                                currentRepeatIndex = 0
                                measuresPerRepeat = 0
                                if let s = selectedSong, let orig = melody(for: s) {
                                    if s.key != selectedKey {
                                        generatedSolo = MelodyTransformAdapter.transposeMeasures(
                                            orig,
                                            by: Self.semitoneDifference(from: s.key, to: selectedKey),
                                            preferSharps: Self.isSharpKey(selectedKey))
                                    } else {
                                        generatedSolo = orig
                                    }
                                    hasGeneratedSolo = true
                                    isShowingBuiltinMelody = true
                                    soloVersion = UUID()
                                } else {
                                    isShowingBuiltinMelody = false
                                    hasGeneratedSolo = false
                                    generateEmptyRoadmap()
                                }
                                // [P2.1 20261009] 从目标组槽位恢复选中（用户批准版：Learning⇄Grammar 往返保留各自选中）：
                                //   Grammar：槽位仍在合并列表内且免费/已购 → 恢复；未购停在付费大师、或槽位不属于列表 → 回第一个免费基础（Chord+App）。
                                //   Learning：槽位为两模型之一 → 恢复，否则回 Combination；Guide 无算法列表不处理。
                                // [旧码封存 P2.1] 旧逻辑只认单一全局 selectedAlgorithm（切到 Learning 被覆盖后，再切回 Grammar 即丢失、回到 Chord+App）：
                                // if grp == .grammar {
                                //     let grammarList = currentAlgorithmList
                                //     if !grammarList.contains(selectedAlgorithm)
                                //         || (selectedAlgorithm.isPaidGrammar && !iapManager.isPurchased) {
                                //         selectedAlgorithm = grammarList.first ?? .chordExercise
                                //     }
                                // } else if grp == .learning {
                                //     if !currentAlgorithmList.contains(selectedAlgorithm) {
                                //         selectedAlgorithm = .combination
                                //     }
                                // }
                                switch grp {
                                case .grammar:
                                    let grammarList = currentAlgorithmList   // 此时已切到 Grammar
                                    if grammarList.contains(lastGrammarAlgorithm)
                                        && !(lastGrammarAlgorithm.isPaidGrammar && !iapManager.isPurchased) {
                                        selectedAlgorithm = lastGrammarAlgorithm
                                    } else {
                                        selectedAlgorithm = grammarList.first ?? .chordExercise
                                    }
                                case .learning:
                                    selectedAlgorithm =
                                        (lastLearningAlgorithm == .combination || lastLearningAlgorithm == .greatMoments)
                                        ? lastLearningAlgorithm : .combination
                                case .guide:
                                    break   // Guide 无算法列表：保留当前 selectedAlgorithm（旧行为一致）
                                case .trading:
                                    break   // [M2-10] Trading 无算法列表：参数在独立设置面板
                                }
                            } label: {
                                HStack {
                                    Text(grp.rawValue)
                                    if grp == selectedAlgorithmGroup { Image(systemName: "checkmark") }
                                }
                            }
                        }
                    } label: {
                        HStack(spacing: 4) {
                            Text(selectedAlgorithmGroup.rawValue)
                                .font(.system(size: labelFontSize, weight: .medium))
                                .lineLimit(1)
                                // [P2.2 R3 20261009] 关键修复：可截断 Text 在 Menu label 的 HStack 协商中会先被压小并锁定截断
                                //   （即使外层固定 86、Spacer 事后还反向空出 20pt，Text 也不恢复）。fixedSize 强制按 intrinsic
                                //   宽布局、永不接受水平压缩 → Grammar/Learning 绝不截断；系统用真机真实字宽，自动消化 iOS/macOS 度量差。
                                .fixedSize(horizontal: true, vertical: false)
                            Spacer(minLength: 0)   // [P2.2 R3] 保留 Spacer：chevron 各档始终靠右；fixedSize 后空间不足时 Spacer 缩 0，不再挤占 Text
                            // [P2.2 R2 20261009] chevron 由 .caption（mini 下约 13pt、比文字还大，挤占 Text 致 Grammar 截成 "Gra…"）
                            //   改为随文字档小 2pt 的显式字号（标准苹果 Menu 样式：箭头略小于文字），mini=9/11″=10/13″=13。
                            // [旧码封存] Image(systemName: "chevron.down").font(.caption)
                            Image(systemName: "chevron.down")
                                .font(.system(size: labelFontSize - 2, weight: .semibold))
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        // [P2.2 R3 20261009] 固定 width→minWidth：下限兜住整齐宽度（三组内容均≤86，切组不跳），
                        //   若真机 Grammar 比 86 大 1~2pt 则胶囊自适应长大、绝不裁字（mini 最坏 88，弹性余量 E 仍 ≥0）。
                        // [旧码封存 R2] .frame(width: segmentedControlMaxWidth)
                        .frame(minWidth: segmentedControlMaxWidth)
                    }
                    .background(Color.gray.opacity(0.15))
                    .cornerRadius(6)
                    // [旧码封存 R2] .frame(width: segmentedControlMaxWidth)   // 外层原固定，防止 Menu 整体被压缩
                    // [P2.2 R3] 外层同步 minWidth：父 HStack 压不穿下限，又允许内容略大时长大
                    .frame(minWidth: segmentedControlMaxWidth)
                    .layoutPriority(0)
                    
                    /* [旧码封存 P1 20261009] 第二下拉整块（Guide 四档预设 Menu / Basic-Master-Learning 语法 Menu，
                       含付费锁判定）；其职能已迁入 Settings 卡片：
                    if selectedAlgorithmGroup == .guide {
                        // Guide 组：第二控件=四档线条预设（免费，无锁；样式宽度与语法 Menu 一致）
                        Menu {
                            ForEach(GuideLinePreset.allCases, id: \.self) { preset in
                                Button {
                                    selectedGuidePreset = preset
                                } label: {
                                    HStack {
                                        Text(preset.fullDisplayName)
                                        if preset == selectedGuidePreset { Image(systemName: "checkmark") }
                                    }
                                }
                            }
                        } label: {
                            HStack(spacing:4) {
                                Text(selectedGuidePreset.shortName)
                                    .font(.system(size: isVerySmallScreen ? 12 : 13, weight: .medium))
                                    .lineLimit(1)
                                Spacer(minLength: 0)
                                Image(systemName:"chevron.down")
                                    .font(.caption)
                            }
                            .padding(.horizontal,8)
                            .padding(.vertical,6)
                            .frame(width: algorithmLabelWidth)
                            .background(Color.gray.opacity(0.12))
                            .cornerRadius(6)
                        }
                        .layoutPriority(0)
                    } else {
                    Menu {
                        ForEach(currentAlgorithmList, id: \.self) { algo in
                            Button {
                                if (selectedAlgorithmGroup == .master || selectedAlgorithmGroup == .learning) && !iapManager.isPurchased {
                                    pendingMasterAlgorithm = algo
                                    showPaywall = true
                                } else {
                                    selectedAlgorithm = algo
                                }
                            } label: {
                                HStack {
                                    Text(algo.rawValue)
                                    if (selectedAlgorithmGroup == .master || selectedAlgorithmGroup == .learning) && !iapManager.isPurchased {
                                        Image(systemName: "lock.fill").font(.caption2)
                                    }
                                    if algo == selectedAlgorithm {
                                        Image(systemName: "checkmark")
                                    }
                                }
                            }
                        }
                    } label: {
                        HStack(spacing:4) {
                            Text(selectedAlgorithm.rawValue)
                                .font(.system(size: isVerySmallScreen ? 12 : 13, weight: .medium))
                                .lineLimit(1)
                            Spacer(minLength: 0)
                            Image(systemName:"chevron.down")
                                .font(.caption)
                        }
                        .padding(.horizontal,8)
                        .padding(.vertical,6)
                        .frame(width: algorithmLabelWidth)
                        .background(Color.gray.opacity(0.12))
                        .cornerRadius(6)
                    }
                    .layoutPriority(0)
                    } // 第二控件按组切换（Guide 预设 / Basic-Master 语法）
                    */
                    // [P1] 第二控件统一为 Settings 按钮（顶栏控件总数不增；不付费、不 gating）
                    // [P2.2 20261009] Settings 图标化：灰底文字胶囊（95/105/115）→ 44×44 纯图标键；
                    //   与 sidebar/播放/生成键统一 PressableButtonStyle（无灰底）；点击行为不变（showModeSettings=true）。
                    // [旧码封存 P2.2] Button {
                    //     showModeSettings = true
                    // } label: {
                    //     HStack(spacing:5) {
                    //         Image(systemName: "slider.horizontal.3")
                    //             .font(.system(size: isVerySmallScreen ? 11 : 12, weight: .semibold))
                    //         Text("Settings")
                    //             .font(.system(size: isVerySmallScreen ? 12 : 13, weight: .medium))
                    //             .lineLimit(1)
                    //         Spacer(minLength: 0)
                    //         Image(systemName:"chevron.down").font(.caption)
                    //     }
                    //     .padding(.horizontal,8)
                    //     .padding(.vertical,6)
                    //     .frame(width: algorithmLabelWidth)
                    //     .background(Color.gray.opacity(0.12))
                    //     .cornerRadius(6)
                    // }
                    // .buttonStyle(.plain)
                    // .layoutPriority(0)
                    Button {
                        showModeSettings = true
                    } label: {
                        Image(systemName: "slider.horizontal.3")
                            .font(.system(size: 18, weight: .medium))
                            .foregroundColor(.primary)
                            .frame(width: 44, height: 44)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(PressableButtonStyle())
                    .layoutPriority(0)
                    // P2：保留算法组弹性（窄屏时保护算法 Menu 不被压缩截断），其宽度由收窄歌名+生成键右边距腾出
                    }.frame(maxWidth: .infinity)
                    
                    // [TopBar] 外层 HStack：包着调号、分隔线、BPM、拍号
                    HStack(spacing: isVerySmallScreen ? 3 : 6) {
                    
                    // [TopBar] 调号：点弹出 15 调网格卡片（像 iRealPro）
                    Button { showKeyCard = true } label: {
                        VStack(spacing: 0) {
                            Text(selectedKey)
                                .font(.system(size: isVerySmallScreen ? 12 : 13, weight: .medium))
                        }
                        .frame(width: isVerySmallScreen ? 36 : 44)
                        .overlay(
                            Color.clear
                                .frame(width: 44, height: 44)
                                .contentShape(Rectangle())
                        )
                    }
                    .buttonStyle(.plain)
                    .popover(isPresented: $showKeyCard) {
                        KeyPopoverCard(selectedKey: $selectedKey)
                            .frame(width: 280, height: 180)
                    }
                    // [方案19] 不再因"正在看内置原旋律"禁用转调：原旋律/即兴均跟随 selectedKey
                    // （Melody 走 pipeline 转原旋律或重加花；Guide/Basic/Master 未生成时转原旋律，见 onChange(selectedKey)）

                    // [P2.2] 分隔线留白 3 → 紧凑竖屏 5 / 其余 8（放松调号-BPM 点选间距）
                    // [旧码封存 P2.2] Rectangle().fill(Color.gray.opacity(0.2)).frame(width: 1, height: 22).padding(.horizontal, 3)
                    Rectangle().fill(Color.gray.opacity(0.2)).frame(width: 1, height: 22)
                        .padding(.horizontal, isCompactPortrait ? 5 : 8)

                    // BPM
                    // [TopBar] BPM：点数字弹出 popover 卡片（省掉 +/- 按钮，空间更宽松）
                    Button { showTempoCard = true } label: {
                        VStack(spacing: 0) {
                            Text("\(tempo)").font(.system(size: isVerySmallScreen ? 12 : 13, weight: .medium))
                        }
                        .frame(width: isVerySmallScreen ? 36 : 44)
                        .overlay(
                            Color.clear.frame(width: 44, height: 44).contentShape(Rectangle())
                        )
                    }
                    .buttonStyle(.plain)
                    .disabled(tradingCoordinator.isRunning)
                    .popover(isPresented: $showTempoCard) {
                        TempoPopoverCard(
                            tempo: $tempo,
                            metronomeOn: Binding(
                                get: { metronome.isOn },
                                set: { on in
                                    guard on else {
                                        metronome.stop()
                                        return
                                    }
                                    let parsed = MetronomeMeter.parseWithInvalidRaw(selectedSong?.timeSignature)
                                    if let invalid = parsed.invalidRaw {
                                        dprint("⚠️ MET 拍号无法识别，回退 4/4: \(invalid)")
                                    }
                                    // [MET-1b-b1] 按 paused 优先的传输相位选择空闲 free 或播放 synced。
                                    let phase = MetronomeSyncClock.phase(isPlaying: isPlaying, isPaused: isPaused)
                                    switch phase {
                                    case .playing:
                                        metronome.requestSynced(meter: parsed.meter, phase: .playing)
                                    case .paused:
                                        // 暂停中点亮：建立相位并 freeze，恢复后续拍。
                                        metronome.requestSynced(meter: parsed.meter, phase: .paused)
                                    case .stopped:
                                        metronome.start(bpm: tempo, meter: parsed.meter)
                                    }
                                }
                            )
                        )
                        .frame(width: 280, height: 200)
                    }
                    
                    // [P2.2] 分隔线留白 3 → 紧凑竖屏 5 / 其余 8（放松 BPM-拍号间距）
                    // [旧码封存 P2.2] Rectangle().fill(Color.gray.opacity(0.2)).frame(width: 1, height: 22).padding(.horizontal, 3)
                    Rectangle().fill(Color.gray.opacity(0.2)).frame(width: 1, height: 22)
                        .padding(.horizontal, isCompactPortrait ? 5 : 8)

                    // [UI] 重复次数键（原拍号位；拍号已在歌曲列表显示）。复用 RepeatPopoverCard，绑定同一 repeatCount
                    Button {
                        showRepeatCard = true
                    } label: {
                        Text("\(repeatCount)X")
                            .font(.system(size: 13, weight: .bold, design: .rounded))
                            .foregroundColor(repeatCount > 1 ? .accentColor : .secondary)
                            .frame(width: 30, height: 30)
                            .background(.ultraThinMaterial)
                            .clipShape(Circle())
                            .frame(width: 44, height: 44)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(PressableButtonStyle())
                    .popover(isPresented: $showRepeatCard) {
                        RepeatPopoverCard(repeatCount: $repeatCount)
                            .frame(width: 200, height: 180)
                    }
                    }
                    .layoutPriority(0.5)
                } else {
                    Spacer()
                }
            }
            .frame(maxHeight: .infinity)
            .padding(.horizontal, 4)
            .frame(maxWidth: .infinity, alignment: .leading)
            
            
                
                Rectangle().fill(Color.gray.opacity(0.2)).frame(width: 1, height: 22).padding(.horizontal, 12)
                
                // 播放控制——常驻（P2b：三键间距 12→16，略微松开、降低相邻误触）
                // [P2.2 20261009] 三键各套 44 命中框后 spacing 同步回收：紧凑竖屏 0 / 其余 4；
                //   图标在 44 框内居中，视觉边缘间距仍 20–32pt（≥旧 16pt）。若维持 16，紧凑竖屏会反向截断。
                // [旧码封存 P2.2] HStack(spacing: 16) {
                HStack(spacing: isCompactPortrait ? 0 : 4) {
                    // [UI] 播放/暂停合一：发声时走暂停分支并 return；未发声时落到下方原播放逻辑（零改动）
                    Button(action: {
                        triggerImpactHaptic(.light)   // 🌟 P0-2
                        if transportAudible {
                            // —— 暂停分支（原独立暂停键逻辑整体迁移，未改算法）——
                            if isTradingGroup {
                                if tradingCoordinator.isRunning {
                                    tradingCoordinator.pause()
                                    // [M3-a2] 冻结卷帘播放头/活动高亮（独立于 Pad isPlaying）。
                                    pianoRollStore.setTradingPaused(true)
                                } else {
                                    JazzMidiPlayer.shared.pause()
                                    isPaused = true
                                    isPlaying = false
                                }
                            } else {
                                JazzMidiPlayer.shared.pause()
                                isPaused = true
                                isPlaying = false
                            }
                            return
                        }
                        // —— 播放分支（原播放键逻辑，保持原样）——
                        if isTradingGroup {
                            // [fix157] 播放键按"活动源"分流，结束态不再误开新会话：
                            if tradingCoordinator.isPaused {
                                // 会话暂停 → 恢复会话
                                tradingCoordinator.resume()
                                // [M3-a2] 解冻卷帘，继续由会话时钟驱动。
                                pianoRollStore.setTradingPaused(false)
                            } else if tradingCoordinator.isRunning {
                                // 会话运行中（播放键此时本应禁用，兜底直接返回）
                                return
                            } else if isPaused && canResumeSuspendedTask {
                                // 结束态普通回放被暂停、且播放源未切 → 恢复普通回放；标签已切则落到下方分支重新播放
                                JazzMidiPlayer.shared.resume()
                                isPaused = false
                                isPlaying = true
                            } else if isPlaying {
                                // 普通回放进行中（兜底）
                                return
                            } else if !displayedMeasures.isEmpty {
                                // 自然结束、保留累积谱：从选中音符位置普通回放，不清谱、不重开会话
                                // [Repeat] 结束态回放 N 遍：累积谱复制 N 遍拼接，高亮按全局→局部换算
                                let endingPerRepeat = displayedMeasures.count
                                let endingSolo: [GeneratedMeasure] = (0..<max(1, repeatCount)).flatMap { _ in displayedMeasures }
                                JazzMidiPlayer.shared.onNotePlay = { noteId in
                                // [PianoRoll M1] 必须转发播放器原始 id；不得转发下方 localNoteId 换算结果。
                                Task { @MainActor in
                                    self.pianoRollStore.receiveRawNoteID(noteId)
                                    // [M2-b] 自然曲终确定性清灯（与 receiveRawNoteID 同主线程顺序）。
                                    if noteId.isEmpty { self.liveKeyStore.reset() }
                                }
                                    if noteId.isEmpty {
                                        TradingDisplay.shared.clearHighlight()
                                        self.playingNoteId = ""
                                        self.isPlaying = false
                                        self.isPaused = false
                                        self.activeMidiNotes = []
                                        return
                                    }
                                    guard noteId.hasPrefix("note-") else {
                                        TradingDisplay.shared.setHighlight(noteId)
                                        self.playingNoteId = noteId
                                        return
                                    }
                                    let parts = noteId.dropFirst(5).split(separator: "-")
                                    guard parts.count == 2,
                                          let globalM = Int(parts[0]),
                                          let noteIdx = Int(parts[1]) else {
                                        self.playingNoteId = noteId
                                        return
                                    }
                                    let localM = (self.repeatCount > 1 && endingPerRepeat > 0)
                                        ? globalM % endingPerRepeat : globalM
                                    let localNoteId = "note-\(localM)-\(noteIdx)"
                                    TradingDisplay.shared.setHighlight(localNoteId)
                                    // [G8] Original 标签：展开高亮经 measureMap+noteIndexMap 换算回原始小节（与非Trading H23 同源）；Solo 保持展开
                                    self.playingNoteId = self.showOriginalMelody
                                        ? self.tradingHighlightToOriginal(localNoteId)
                                        : localNoteId
                                }
                                // [PianoRoll M1] 镜像实际送入播放器的整段数组（worker 多遍/复制 N 遍均天然对齐），同 start/token。
                                let rollToken = UUID()
                                let rollStart = max(0, min(startMeasureIndex, max(0, endingSolo.count - 1)))
                                pianoRollStore.configureSolo(solo: endingSolo, startIndex: rollStart, bpm: Double(tempo), token: rollToken)
                                JazzMidiPlayer.shared.playWithAccompaniment(
                                    solo: endingSolo,
                                    bpm: Double(tempo),
                                    style: selectedStyle.rawValue,
                                    startMeasure: rollStart,
                                    mirrorToken: rollToken)
                                taskSourceIsOriginal = showOriginalMelody
                                isPlaying = true
                                isPaused = false
                                // [C2a] latch 本次播放 descriptor（实际数组/起点/遍数/session）。
                                latchChordFollow(start: rollStart, playedCount: endingSolo.count,
                                                 passes: max(1, repeatCount), source: .generatedEnding)
                            }
                            // displayedMeasures 为空时播放键整体 disabled，无需处理
                        } else if isPaused && canResumeSuspendedTask {
                            JazzMidiPlayer.shared.resume()
                            isPaused = false
                            isPlaying = true
                        } else {
                            JazzMidiPlayer.shared.onNotePlay = { noteId in
                            // [PianoRoll M1] 原始 id 先入库；下方 repeat/H23 的 displayNoteId 换算与卷帘无关。
                            Task { @MainActor in
                                self.pianoRollStore.receiveRawNoteID(noteId)
                                // [M2-b] 自然曲终确定性清灯（与 receiveRawNoteID 同主线程顺序）。
                                if noteId.isEmpty { self.liveKeyStore.reset() }
                            }
                                DispatchQueue.main.async {
                                    if noteId.isEmpty {
                                        self.playingNoteId = ""
                                        self.isPlaying = false
                                        self.isPaused = false
                                        self.activeMidiNotes = []
                                        return
                                    }

                                    // [Repeat] 多遍时：全局 noteId → 局部，跨遍才刷新显示（N-1 次）
                                    var displayNoteId = noteId
                                    if self.playbackMeasures.count > self.displayedMeasures.count,
                                       noteId.hasPrefix("note-") {
                                        let parts = noteId.dropFirst(5).split(separator: "-")
                                        guard parts.count == 2,
                                              let globalM = Int(parts[0]),
                                              let noteIdx = Int(parts[1]),
                                              self.measuresPerRepeat > 0 else {
                                            self.playingNoteId = noteId   // 解析失败兜底
                                            return
                                        }
                                        let passIdx = globalM / self.measuresPerRepeat
                                        let localM = globalM % self.measuresPerRepeat

                                        if passIdx != self.currentRepeatIndex {
                                            self.currentRepeatIndex = passIdx
                                            if !self.showOriginalMelody, passIdx < self.generatedSoloRepeats.count {
                                                self.generatedSolo = self.generatedSoloRepeats[passIdx]
                                                self.soloVersion = UUID()   // [Repeat fix] 触发 WebView updateSheetMusic 重绘，否则数据变画面不变
                                            }
                                        }
                                        displayNoteId = "note-\(localM)-\(noteIdx)"
                                    }

                                    // [反复展开 v4] 1) 发声/activeMidi：按展开（displayedMeasures）下标，真实发声的音
                                    let soundParts = displayNoteId.split(separator: "-")
                                    if soundParts.count == 3,
                                       let soundMeasure = Int(soundParts[1]),
                                       let soundNoteIdx = Int(soundParts[2]),
                                       soundMeasure < self.displayedMeasures.count,
                                       soundNoteIdx < self.displayedMeasures[soundMeasure].notes.count {
                                        let soundNote = self.displayedMeasures[soundMeasure].notes[soundNoteIdx]
                                        if !soundNote.isRest, let midi = self.midiNumber(from: soundNote.pitch) {
                                            self.activeMidiNotes = [midi]
                                        } else {
                                            self.activeMidiNotes = []
                                        }
                                    }

                                    // [H23 fix] 2) 原始谱视图：展开小节 + note 下标 → 原始小节 + note 下标（弱起对齐）
                                    if self.showOriginalMelody,
                                       let s = self.selectedSong,
                                       let mmap = self.measureMap(for: s),
                                       let rawMel = self.rawMelody(for: s),
                                       displayNoteId.hasPrefix("note-") {
                                        let rawParts = displayNoteId.dropFirst(5).split(separator: "-")
                                        if rawParts.count == 2,
                                           let expM = Int(rawParts[0]),
                                           let nIdx = Int(rawParts[1]),
                                           expM < mmap.count {
                                            let rawM = mmap[expM]
                                            if expM < self.displayedMeasures.count,
                                               rawM < rawMel.count {
                                                let expMeasure = self.displayedMeasures[expM]
                                                let rawMeasure = rawMel[rawM]
                                                let align = self.noteIndexMap(expanded: expMeasure, raw: rawMeasure)
                                                if let rawNIdx = align[nIdx] {
                                                    displayNoteId = "note-\(rawM)-\(rawNIdx)"
                                                } else {
                                                    // [H23] 找不到可靠对齐 → 不高亮（不可错高亮）
                                                    displayNoteId = ""
                                                }
                                            }
                                        }
                                    }

                                    self.playingNoteId = displayNoteId
                                }
                            }
                            // [Repeat #128] 按当前 repeatCount 权威构造播放源（1X 原路径 / worker 多遍 / 纯伴奏复制 N 遍）
                            let playSolo = makeRepeatPlayback()
                            // [PianoRoll M1] 镜像实际送入播放器的整段数组（worker 多遍/复制 N 遍均天然对齐），同 start/token。
                            let rollToken = UUID()
                            let rollStart = max(0, min(startMeasureIndex, max(0, playSolo.count - 1)))
                            // [C7-r1] 起播网格证据：每小节等长且起点前缀累计 slots 与 k*barSlots 一致，
                            // 才允许非 0 起播做固定偏移；barSlots 与 latchChordFollow 内拍号口径一致。
                            let seekBarSlots = ChordFollowTimeline.slotsPerMeasure(
                                timeSignature: selectedSong?.timeSignature ?? "") ?? 480
                            let seekGridAligned = playSolo.allSatisfy { $0.slotsPerMeasure == seekBarSlots }
                            let seekPrefixSlots = playSolo.prefix(rollStart)
                                .reduce(0) { $0 + $1.slotsPerMeasure }
                            pianoRollStore.configureSolo(solo: playSolo, startIndex: rollStart, bpm: Double(tempo), token: rollToken)
                            JazzMidiPlayer.shared.playWithAccompaniment(
                                solo: playSolo,   // [方案19] 播放跟随当前显示源（原旋律/即兴）
                                bpm: Double(tempo),
                                style: selectedStyle.rawValue,
                                startMeasure: rollStart,
                                mirrorToken: rollToken
                            )
                            taskSourceIsOriginal = showOriginalMelody
                            isPlaying = true
                            isPaused = false
                            // [C2a] 多遍复制后 playSolo.count 大于单遍，门控会保守降级为不跟随。
                            latchChordFollow(start: rollStart, playedCount: playSolo.count,
                                             passes: max(1, repeatCount), source: .normalRepeat,
                                             playbackGridAligned: seekGridAligned,
                                             prefixStartSlot: seekPrefixSlots)
                        }
                    }) {
                        Image(systemName: transportAudible ? "pause.fill" : "play.fill")
                            .font(.title3)
                            .foregroundColor(
                                !displayedMeasures.isEmpty
                                ? .accentColor : .gray)
                            .frame(width: 44, height: 44)   // [P2.2] 44pt 命中框
                            .contentShape(Rectangle())      // [P2.2]
                    }
                    .buttonStyle(PressableButtonStyle())
                    // [UI] 合并 play/pause 禁用条件：仅无谱时禁用，其余按状态正常切换
                    .disabled(displayedMeasures.isEmpty)

                    Button(action: {
                        triggerImpactHaptic(.light)   // 🌟 P0-2
                        if isTradingGroup {
                            // [fix157] 会话在跑：停会话并清回原谱；普通回放：停播放器、保留累积谱
                            if tradingCoordinator.isRunning {
                                tradingCoordinator.stop()
                            } else {
                                JazzMidiPlayer.shared.stop()
                                TradingDisplay.shared.clearHighlight()
                                // [M3-a2] 自然结束后卷帘保留在末位；用户再点停止即按手动停止归零。
                                // 非 Trading 代际为 no-op，普通回放仍由 isPlaying 裁决处理。
                                pianoRollStore.stopTradingPlayback(resetHead: true)
                            }
                        } else {
                            JazzMidiPlayer.shared.stop()
                        }
                        isPlaying = false
                        isPaused = false
                        playingNoteId = ""
                        startMeasureIndex = 0
                        activeMidiNotes = []
                        currentRepeatIndex = 0   // [Repeat] 停止后遍索引回 0
                    }) {
                        Image(systemName: "stop.fill")
                            .font(.title3)
                            .foregroundColor(
                                !displayedMeasures.isEmpty
                                && (isTradingGroup ? transportActive : transportActive)
                                ? .accentColor : .gray)
                            .frame(width: 44, height: 44)   // [P2.2] 44pt 命中框
                            .contentShape(Rectangle())      // [P2.2]
                    }
                    .buttonStyle(PressableButtonStyle())
                    .disabled(
                        displayedMeasures.isEmpty
                        || (isTradingGroup
                            ? !transportActive
                            : !transportActive))
                }

            // 🌟 P0-2: 分隔线左右留白 12→8，为生成键 44pt 热区腾水平空间（纯装饰，不影响信息控件）
            Rectangle().fill(Color.gray.opacity(0.2)).frame(width: 1, height: 22).padding(.horizontal, 8)

            // [M-E1b] 导出格式菜单（MIDI / MusicXML）：替换 M-E1a 单按钮。
            // label 仍是同一 44pt 框、同一图标与 -1pt 光学偏移，不新增顶栏宽度、
            // 不改魔法棒 trailing 常量；宽度由模式胶囊弹性 Spacer 让位，全尺寸/分屏截图为验收门。
            ExportFormatMenu(
                enabled: exportActionsAllowed,
                midiBusy: isExportingMIDI,
                xmlBusy: isExportingXML,
                onMIDI: {
                    triggerImpactHaptic(.light)
                    performMIDIExport()
                },
                onMusicXML: {
                    triggerImpactHaptic(.light)
                    performMusicXMLExport()
                }
            )

            Button(action: {
                triggerImpactHaptic(.medium)   // 🌟 P0-2
                // [M2-10] Trading：魔法棒＝直接启动会话（不跑离线生成管线），启动前先清旧累积谱
                if isTradingGroup {
                    // [fix157] 先取当前显示源，再把旋律剥离为纯休止骨架，
                    // 杜绝其他链路（如 Grammar）残留在 generatedSolo 的旧旋律被播放。
                    let source = displayedMeasures
                    guard !source.isEmpty else { return }   // 防御：无谱不开会话，避免空白卡死
                    let slotsPerBar = source.first?.slotsPerMeasure ?? 480
                    let skeleton = source.map { m in
                        TradingChordSkeleton.skeletonRestMeasure(
                            chord: m.chord,
                            chordSlots: m.chordSlots,
                            sectionName: m.sectionName,
                            slotsPerMeasure: m.slotsPerMeasure)
                    }
                    // [C2c-2] 指纹必须从与 start 同一 skeleton 数组提取（map 之后），
                    // 过滤复用 Trading 精确 NC/空判定；非标准 NC 不在此归一，不符即保守降级。
                    let chordFingerprint = TradingRoadmapFingerprint(
                        measures: skeleton.map {
                            (slotsPerBar: $0.slotsPerMeasure, chordSlots: $0.chordSlots)
                        },
                        isSilence: TradingChordSkeleton.isSilence)
                    TradingDisplay.shared.clear()
                    isPlaying = false   // 复位可能仍在进行的普通回放
                    isPaused = false
                    showOriginalMelody = false   // [G5] 进入 Trading 瞬间切到展开 Solo 视图
                    // [C2b-r1] 不再强制回五线谱：从 chord 发起 Trading 就留在 chord；
                    // Trading 轮询门控由 isRunning onChange -> setTradingActive 处理。
                    tradingCoordinator.repeatCount = repeatCount   // [Repeat] 启动前同步
                    // [M3-a1] 卷帘 Trading 单遍数据代际：token 必须在播放器 backing 快照
                    // （start 内同步触发 onBackingPrepared）之前绑定，否则被 applyBacking token 门拒绝。
                    let rollToken = UUID()
                    // [M3-a2.1] 会话时钟桥与 token 同批显式注入（在 coordinator.start 之前），
                    // 避免 configureSolo/stop/reset 已清空旧桥导致 tick 缺源、播放头钉在起始位。
                    let rollCoordinator = tradingCoordinator
                    pianoRollStore.beginTrading(
                        token: rollToken,
                        measures: skeleton,
                        bpm: Double(tempo),
                        slotProvider: { [weak rollCoordinator] in
                            rollCoordinator?.tradingTransportSlot()
                        })
                    // [MET-1a] 进 Trading 前停 free 节拍器，避免与其 count-in 重叠。
                    metronome.stop()
                    // [MIDI Passthrough] 先同步关直通（同一主线程闭包），再开会话，杜绝重叠窗口双响
                    MIDIPassthrough.engine.suspend()
                    tradingCoordinator.start(roadmap: skeleton,
                                             bpm: tempo,
                                             slotsPerBar: slotsPerBar,
                                             style: selectedStyle.rawValue,
                                             chordFingerprint: chordFingerprint,
                                             mirrorToken: rollToken)
                    return
                }
                // [P2] 生成按钮付费门：Grammar 付费大师文法 或 Learning，未购拦截
                // [旧码封存 P2] if (selectedAlgorithmGroup == .master || selectedAlgorithmGroup == .learning) && !iapManager.isPurchased {
                if currentSelectionRequiresPurchase && !iapManager.isPurchased {
                    pendingMasterAlgorithm = selectedAlgorithm
                    showPaywall = true
                    return
                }
                generatedSolo.removeAll()
                // [C2b-r1] 不再强制回五线谱：生成在后台管线完成，用户可留在 chord；
                // chord 不展示新生成 Solo 音符，需手动切回五线谱查看（预期行为）。
                JazzMidiPlayer.shared.stop()
                self.playingNoteId = ""
                self.startMeasureIndex = 0
                self.isPlaying = false
                self.isPaused = false
                self.hasGeneratedSolo = true
                self.didGenerateInCurrentGroup = true   // [方案19] 标记本组已生成（转调时据此决定重跑算法 vs 转原旋律）
                self.isShowingBuiltinMelody = false   // 进入即兴态，解除原曲态的转调禁用
                self.runJazzGenerationPipeline()
            }) {
                Image(systemName: "wand.and.stars")
                    .font(.title3)
                    .foregroundColor(selectedSong == nil ? .gray : .orange)
                    // [M-E1a 对齐微调] 与左侧导出键同组：线性魔法棒视觉重心略低于 play/stop 实心图标，
                    // 做 1pt 光学上移；仅移动 glyph 像素，外层 44pt 框、热区与 trailing 常量不变。
                    .offset(y: -1)
            }
            .buttonStyle(PressableButtonStyle())
            .disabled(
                selectedSong == nil
                || (isTradingGroup
                    ? (displayedMeasures.isEmpty || tradingCoordinator.isRunning)
                    : isGenerating))
            .frame(width: 44, height: 44)
            .contentShape(Rectangle())
            // P2b：竖屏生成键离右边缘 16pt（在 P2 的 20 基础上向右回移一点点，仍不贴边），横屏维持 8
            // [旧码封存 P2.2a 20261009] mini 竖生成键 trailing 原 16（为 GuideTone 菜单回收 2pt，仅此档）：
            // .padding(.trailing, toolbarSize.height > toolbarSize.width ? 16 : 8)
            .padding(.trailing, toolbarSize.height > toolbarSize.width ? (showCompactLabels ? 14 : 16) : 8)   // [P2.2a] mini 竖 14（再腾 2pt，与 spacing0 合计回收 8pt、菜单弹性余约 2）；其余竖屏 16、横屏 8 不变
            }
            .padding(.vertical, 8)
            
            Divider()
        }
        .frame(height: 56)
        .background(.ultraThinMaterial)
        // [M-E1a] 系统“存到文件”面板（规避 iPad 分享 popover 锚点）；取消不弹错误。
        .fileExporter(
            isPresented: $showMIDIExporter,
            document: midiExportDocument,
            contentType: ExportMIDIDocument.midiType,
            defaultFilename: midiExportBaseName
        ) { result in
            if case .failure(let error) = result {
                let nsError = error as NSError
                if nsError.domain == NSCocoaErrorDomain && nsError.code == NSUserCancelledError {
                    return
                }
                midiExportErrorMessage = error.localizedDescription
                showMIDIExportError = true
            }
        }
        .alert("Export Failed", isPresented: $showMIDIExportError) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(midiExportErrorMessage)
        }
        // [M-E1b] MusicXML 系统“存到文件”面板；取消不弹错误。
        .fileExporter(
            isPresented: $showXMLExporter,
            document: xmlExportDocument,
            contentType: ExportFileTypes.musicXML,
            defaultFilename: xmlExportBaseName
        ) { result in
            if case .failure(let error) = result {
                let nsError = error as NSError
                if nsError.domain == NSCocoaErrorDomain && nsError.code == NSUserCancelledError {
                    return
                }
                xmlExportErrorMessage = error.localizedDescription
                showXMLExportError = true
            }
        }
        .alert("Export Failed", isPresented: $showXMLExportError) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(xmlExportErrorMessage)
        }
    }
    
    // MARK: - 五线谱视图
    private var sheetMusicView: some View {
        SheetMusicView(
            solo: displayNotationMeasures,   // [反复展开 v3] 只喂画面，播放/Repeat仍用displayedMeasures
            playingNoteId: effectivePlayingNoteId,   // [M2-8f] Trading 时走累积谱逐音高亮
            soloVersion: soloVersion,
            key: selectedKey,
            timeSignature: selectedSong?.timeSignature ?? "4/4",
            grammarFileName: selectedAlgorithm.grammarFileName,
            showAnalysis: showAnalysis,
            analysis: currentAnalysis,
            pickupMeasureCount: SongMeasureMap.leadingPickupCount(selectedSong?.measures ?? []),
            analysisMode: analysisMode,
            keySections: currentKeySections,
            tradingScrollBar: tradingDisplay.measures != nil ? tradingDisplay.activeBar : nil,   // [M2-8f2] 视图跟随当前轮
            repeatAnnotations: showOriginalMelody ? selectedSong.flatMap { annotations(for: $0) } : nil,   // [G5] Solo 展开谱不画记号，Original 才画
            onNoteClick: { noteId in
                let parts = noteId.split(separator: "-")
                var measureIndex: Int? = nil
                if parts.count == 3 { measureIndex = Int(parts[1]) }
                if var mIndex = measureIndex {
                    // [反复展开 v4] Original 模式：raw 小节号 → 第一个对应的展开下标
                    if self.showOriginalMelody,
                       let s = self.selectedSong,
                       let mmap = self.measureMap(for: s),
                       let firstExp = mmap.firstIndex(of: mIndex) {
                        mIndex = firstExp
                    }
                    self.startMeasureIndex = mIndex
                }
                // [fix157] 会话运行中：只记录选中位置（供结束后回放），不打断伴奏/逐音高亮、不停止会话
                if self.tradingCoordinator.isRunning { return }
                // 非会话（普通播放/结束态回放）：解绑回调并停止当前播放，沿用原逻辑
                // 🌟 核心修复：先解除播放器的回调绑定！
                // 彻底断绝 stop() 异步发出的空字符串清理信号，防止它误伤和覆盖我们刚刚手动点选的高亮 ID！
                JazzMidiPlayer.shared.onNotePlay = nil
                self.playingNoteId = noteId
                if measureIndex != nil {
                    // 每次用户手动点选新位置时，重置并停止旧的播放进度
                    JazzMidiPlayer.shared.stop()
                    // [PianoRoll M1-r1] 仅在 measureIndex != nil 的真实 stop() 后结束卷帘；
                    // measureIndex == nil 时既有逻辑不停音频、不解绑播放推进，不得提前冻结。
                    pianoRollStore.endPlayback(resetHead: true)
                    liveKeyStore.reset()   // [M2-b] 点谱跳转真实 stop 后清灯
                    self.isPlaying = false
                    self.isPaused = false
                    self.activeMidiNotes = []
                }
            },
            onTermClick: { termName in
                let entry = TermGlossaryData.lookup(termName)
                selectedTermEntry = entry
                showTermCard = true
            },
            systemSpacing: 160   // [平台间距分流] 大屏回到接近原 170 的宽松（略小一点），避免过密
        )
        // [M2-6b] Trading 每推一次新谱就换版本号，强制 WKWebView 重绘
        .onChange(of: tradingDisplay.version) { _ in soloVersion = UUID() }
    }
    
    
    // MARK: - 主内容区
    /// 当前选中歌是否来自内置 Classic Jazz 分组（按"所在组名 + 歌对象 ID"判断，不按歌名）。
    /// 用途：内置歌隐藏级数分析(#)按钮 —— 分析引擎 PostProcessorFull 不识增三/slash/11，而这些和弦在 solo/演奏侧已正确处理。
    /// 用户自己导入的同名 iRealPro 曲是另一个对象/另一个 ID，在导入组里，不会被误伤。
    private var selectedSongIsFromBuiltin: Bool {
        guard let song = selectedSong, let lib = builtinLibrary else { return false }
        return playlists.contains { $0.name == lib.name && $0.songs.contains { $0.id == song.id } }
    }

    // [C1 和弦谱] 展示模型：元数据（段落/时值/拍号）全部取自原 selectedSong，
    // 仅在 Formatter 内做展示层 slash-aware 转调；不调用会丢 sectionMarkers 的 transposeSong。
    private var chordChartSong: ChordChartSong? {
        guard let s = selectedSong else { return nil }
        let semitones = Self.semitoneDifference(from: s.key, to: selectedKey)
        let preferSharps = Self.isSharpKey(selectedKey)
        return ChordChartFormatter.makeSong(
            title: s.title,
            composer: s.composer,
            style: s.style,
            tempo: s.tempo,
            keyName: selectedKey,
            timeSignature: s.timeSignature,
            measures: s.measures,
            measureDurations: s.measureDurations,
            sectionMarkers: s.sectionMarkers,
            transposeSemitones: semitones,
            preferSharps: preferSharps
        )
    }

    // [C1b 和弦谱 Roadmap] 复用五线谱同一套 currentAnalysis/currentKeySections；
    // 内置曲或关闭分析时返回空 overlay。Mapper 内部做数量+身份双门降级，不改分析引擎。
    private func chordAnalysisResult(for chart: ChordChartSong) -> ChordChartAnalysisMapper.Result {
        let empty = ChordChartAnalysisMapper.Result(overlays: [:], report: .init())
        guard showAnalysis, !selectedSongIsFromBuiltin else { return empty }
        let pickup = SongMeasureMap.leadingPickupCount(selectedSong?.measures ?? [])
        let timeSig = selectedSong?.timeSignature ?? "4/4"
        let numerator = timeSig.split(separator: "/").first
            .flatMap { Int($0) } ?? 4
        return ChordChartAnalysisMapper.overlays(
            song: chart,
            pickupCount: pickup,
            beatsPerMeasureNumerator: numerator,
            analysis: currentAnalysis,
            keySections: currentKeySections
        )
    }

    // [C2a] 由原始 token/duration 构建播放时间轴；chart 仅用于可见数量与 NC 身份校验。
    // 转调只改音高、不改空串/NC/数量，故时间轴不含 semitones，转调不重建播放位置。
    private func chordFollowBuild(for chart: ChordChartSong) -> ChordFollowBuildResult {
        guard let s = selectedSong else {
            return .unavailable(.incompleteDurations, "no selected song")
        }
        let pickup = SongMeasureMap.leadingPickupCount(s.measures)
        let counts = chart.measures.map { $0.chords.count }
        let ncSequences = chart.measures.map { $0.chords.map(\.isNC) }
        // [C6a-r1] 仅 Classic 开启“零长度播放对齐”：内置数据存在同起点重复 startSlot
        // 产生的 0 时长前缀和弦（如 G(0) -> C7(480)），播放器以 max(0,next-start) 处理，
        // 零段不占发声时间；时间轴保留这些 onset（同起点高亮由二分落到末位和弦），
        // 但不把它们误判为整曲不可用。导入曲/Jazz 仍走默认严格模式。
        let allowsZeroSegments = selectedSongIsFromBuiltin
        #if DEBUG
        if allowsZeroSegments {
            let zeroBars = s.measureDurations.enumerated().compactMap { idx, ds -> Int? in
                ds.contains { $0 == 0 } ? (idx + 1) : nil
            }
            if !zeroBars.isEmpty {
                print("[C2Follow] classic zero-duration aligned title=\(s.title) bars=\(zeroBars)")
            }
        }
        #endif
        return ChordFollowTimelineBuilder.build(
            measures: s.measures,
            durations: s.measureDurations,
            timeSignature: s.timeSignature,
            pickupCount: pickup,
            chartVisibleCounts: counts,
            chartNCSequences: ncSequences,
            allowsZeroDurationSegments: allowsZeroSegments
        )
    }

    // [C2a] 三个 live 播放入口统一 latch：调用时 playWithAccompaniment 已同步建立新时钟会话，
    // 此处读取的 sessionID 即本次播放；start/playedCount/passes 全部使用实际入参，不读会被异步改写的状态。
    private func latchChordFollow(start: Int,
                                  playedCount: Int,
                                  passes: Int,
                                  source: ChordFollowDescriptor.Source,
                                  // [C7-r1] 仅普通单遍播放传入真实播放网格证据；ending/热重载传 nil 不授权 seek。
                                  playbackGridAligned: Bool? = nil,
                                  prefixStartSlot: Int? = nil) {
        guard let s = selectedSong else { return }
        let barSlots = ChordFollowTimeline.slotsPerMeasure(timeSignature: s.timeSignature) ?? 480
        // pickup（开头无和弦占位小节）仅诊断：是否真的发生数组跳过/短小节位移，
        // 由 count/前缀 slots/等长网格裁决（C7-r1 R2），不按 pickup 标签一刀切拒绝。
        let pickupCount = SongMeasureMap.leadingPickupCount(s.measures)
        var originalMappingLinear = true
        var mapIdentityLog = "na"
        if showOriginalMelody {
            // 仅 Original 源校验 raw↔展开映射恒等；Solo 走 generatedSolo 线性数组，不套用该映射。
            if let mmap = measureMap(for: s) {
                let isIdentity = mmap.count == s.measures.count
                    && mmap.enumerated().allSatisfy { $0.element == $0.offset }
                originalMappingLinear = isIdentity
                mapIdentityLog = isIdentity ? "identity" : "expanded"
            } else {
                mapIdentityLog = "none"
            }
        }
        // [C6b] 0 起播“整曲等长线性重复 + normalRepeat + 曲式已物化”授权周期折叠；
        // [C6b.2] k>0 多遍（截断首遍）额外要求等长网格/前缀 slots/Original 线性证据。
        // ending/热重载/未展开反复导航/数量不符/证据缺失一律 nil，Gate 维持保守降级。
        let loop = ChordRepeatMapper.makeLoop(
            passes: passes,
            startMeasure: start,
            source: source,
            playedMeasureCount: playedCount,
            chartMeasureCount: s.measures.count,
            barSlots: barSlots,
            repeatsNotExpanded: s.repeatsNotExpanded,
            navigationNotExpanded: s.navigationNotExpanded,
            playbackGridAligned: playbackGridAligned,
            prefixStartSlot: prefixStartSlot,
            originalMappingLinear: originalMappingLinear
        )
        // [C7-r1] 非 0 起播单遍偏移授权（passes==1）；多遍非 0 起播由上面的 loop 起始相位承载。
        let seek = ChordSeekMapper.makeOffset(
            startMeasure: start,
            source: source,
            passes: passes,
            playedMeasureCount: playedCount,
            chartMeasureCount: s.measures.count,
            barSlots: barSlots,
            playbackGridAligned: playbackGridAligned ?? false,
            prefixStartSlot: prefixStartSlot ?? -1,
            originalMappingLinear: originalMappingLinear,
            repeatsNotExpanded: s.repeatsNotExpanded,
            navigationNotExpanded: s.navigationNotExpanded
        )
        #if DEBUG
        let gridLog = playbackGridAligned.map { $0 ? "1" : "0" } ?? "na"
        let prefixLog = prefixStartSlot.map { String($0) } ?? "na"
        if let loop {
            print("[C2Follow] loop-allow passes=\(loop.passes) measures=\(loop.loopMeasures) " +
                  "slots=\(loop.loopSlots) start=\(loop.startMeasure) startSlot=\(loop.startSlot) " +
                  "source=\(source.rawValue)")
        } else if passes > 1 {
            print("[C2Follow] loop-deny source=\(source.rawValue) start=\(start) " +
                  "played=\(playedCount) expected=\(passes * s.measures.count) passes=\(passes) " +
                  "gridAligned=\(gridLog) prefix=\(prefixLog) map=\(mapIdentityLog) " +
                  "repeatsExpanded=\(!s.repeatsNotExpanded) " +
                  "navigationExpanded=\(!s.navigationNotExpanded)")
        }
        if start != 0 {
            if let seek {
                print("[C2Follow] seek-allow start=\(seek.startMeasure) slot=\(seek.startSlot) " +
                      "rem=\(seek.remainingMeasures) source=\(source.rawValue) " +
                      "pickup=\(pickupCount) map=\(mapIdentityLog)")
            } else if loop == nil {
                // 多遍非 0 起播若已由 loop 起始相位授权，不再打 seek-deny（seek 按设计仅单遍）。
                print("[C2Follow] seek-deny source=\(source.rawValue) start=\(start) passes=\(passes) " +
                      "played=\(playedCount) chart=\(s.measures.count) bar=\(barSlots) " +
                      "gridAligned=\(gridLog) prefix=\(prefixLog) pickup=\(pickupCount) " +
                      "map=\(mapIdentityLog) repeatsExpanded=\(!s.repeatsNotExpanded) " +
                      "navigationExpanded=\(!s.navigationNotExpanded)")
            }
        }
        #endif
        let sessionID = JazzMidiPlayer.shared.playbackClockSnapshot().sessionID
        chordFollow.latch(ChordFollowDescriptor(
            songID: s.id,
            sessionID: sessionID,
            startMeasure: start,
            playedMeasureCount: playedCount,
            chartMeasureCount: s.measures.count,
            repeatPasses: passes,
            isTrading: tradingCoordinator.isRunning,
            barSlots: barSlots,
            source: source,
            loop: loop,
            seek: seek
        ))
        chordFollow.setTransport(playing: true, paused: false)
        // [C2a-r1] 播放发生在 chord 页时幂等兜底启动轮询，覆盖 onAppear/configure 时序边界；
        // chord 不可见（五线谱播放）时不启动，等切回 chord 的 onAppear 再 start。
        if chordScoreMode == .chordChart { chordFollow.startPolling() }
    }

    // [C1 和弦谱] 左上角谱式切换键；Trading 运行中禁用。与原 #/pencil 同为 30pt 视觉 + 44pt 热区。
    private var chordModeToggleButton: some View {
        Button {
            triggerImpactHaptic(.light)
            // [C2b-r1] Trading 中也允许随时切换；r1 不做保活，切换会真实触发
            // chord onDisappear/onAppear，轮询可见性由生命周期统一裁决。
            chordScoreMode = (chordScoreMode == .chordChart) ? .notation : .chordChart
        } label: {
            Image(systemName: chordScoreMode == .chordChart ? "music.note" : "square.grid.3x2")
                .font(.system(size: 18))
                .foregroundColor(.gray)
                .frame(width: 30, height: 30)
                .background(.ultraThinMaterial)
                .clipShape(Circle())
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(chordScoreMode == .chordChart ? "Show notation" : "Show chord chart")
        .help(chordScoreMode == .chordChart ? "Show notation" : "Show chord chart")
        .padding(.top, 8)
        .padding(.leading, 12)
    }
    // [C1b] 五线谱与和弦谱共用的 # 分析菜单（自 sheetMusicView overlay 原样抽出；动作不变）。
    private var analysisMenuButton: some View {
            Menu {
                Button {
                    triggerImpactHaptic(.light)
                    if analysisMode == .chordDegrees && showAnalysis {
                        showAnalysis = false
                    } else {
                        analysisModeRaw = AnalysisDisplayMode.chordDegrees.rawValue
                        showAnalysis = true
                    }
                    soloVersion = UUID()
                } label: {
                    Label(analysisMode == .chordDegrees ? "✓ Chord Degrees" : "Chord Degrees",
                          systemImage: "number")
                }
                Button {
                    triggerImpactHaptic(.light)
                    if analysisMode == .keySections && showAnalysis {
                        showAnalysis = false
                    } else {
                        analysisModeRaw = AnalysisDisplayMode.keySections.rawValue
                        showAnalysis = true
                    }
                    soloVersion = UUID()
                } label: {
                    Label(analysisMode == .keySections ? "✓ Key Sections" : "Key Sections",
                          systemImage: "rectangle.3.group")
                }
                Divider()
                Button {
                    triggerImpactHaptic(.light)
                    showAnalysis = false
                    soloVersion = UUID()
                } label: {
                    Label(NSLocalizedString("隐藏分析", comment: ""),
                          systemImage: "eye.slash")
                }
                Button {
                    triggerImpactHaptic(.light)
                    glossaryHighlight = nil
                    showGlossary = true
                } label: {
                    Label("Glossary", systemImage: "questionmark.circle")
                }
            } label: {
                Image(systemName: showAnalysis ? "number.circle.fill" : "number.circle")
                    .font(.system(size: 18))
                    .foregroundColor(showAnalysis ? .accentColor : .gray)
                    .frame(width: 30, height: 30)
                    .background(.ultraThinMaterial)
                    .clipShape(Circle())
                    .frame(width: 44, height: 44)   // 保留 44pt 透明热区，视觉圆保持 30pt
                    .contentShape(Rectangle())
            }
            .help(NSLocalizedString("显示/隐藏级数分析", comment: ""))
    }


    @ViewBuilder
    private var mainContent: some View {
        ZStack(alignment: .leading) {
            // 主内容
            if let song = selectedSong {
                VStack(spacing: 0) {
                    // 乐谱展示区（🌟 移除外层 SwiftUI ScrollView，让 WebView 接管全面积原生滚动，打通高精度自适应视口）
                    ZStack {
                        // [C1 和弦谱] 优先展示静态和弦谱；其余分支与原五线谱/空态完全一致。
                        if chordScoreMode == .chordChart, let chart = chordChartSong {
                            // [C1b] 级数/Key Sections 叠加；Mapper 内部按小节安全降级。
                            let analysisResult = chordAnalysisResult(for: chart)
                            ChordChartView(
                                song: chart,
                                overlays: analysisResult.overlays,
                                showsDegrees: showAnalysis && analysisMode == .chordDegrees,
                                showsKeySections: showAnalysis && analysisMode == .keySections,
                                highlightMeasureID: chordFollow.highlightMeasureID,
                                highlightChordIndex: chordFollow.highlightChordIndex,
                                scrollTargetMeasureID: chordFollow.scrollTargetMeasureID,
                                scrollToken: chordFollow.scrollToken,
                                scrollAnimated: chordFollow.scrollAnimated,
                                onUserBeginScroll: { chordFollow.suspendUserScroll() },
                                // [C2c-1] Trading 回合 HUD/头像走带；非 Trading 或无 latch 时为 nil。
                                tradingPlayhead: makeChordTradingPlayhead(chart: chart)
                            )
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                            .overlay(alignment: .topLeading) {
                                // [C1b] 复用五线谱同一个 # 菜单；chord 不依赖生成骨架，
                                // 门控仅“非内置”。不迁移 Lick pencil（仍只在五线谱 overlay）。
                                if !selectedSongIsFromBuiltin {
                                    analysisMenuButton
                                        .padding(.top, 8)
                                        .padding(.leading, 64)
                                }
                            }
                            .onAppear {
                                // [C2b-r1] 可见性 + Trading 门控统一裁决；Trading 中不启动 C2a 轮询。
                                chordFollow.setChartVisible(true)
                                // [C1b] 真机降级比例取证（外审 P2）：仅 DEBUG、仅进入和弦谱时打印一次。
                                // 比例口径 = 降级小节数 / 总小节数；KS 整小节降级会比五线谱更保守。
                                #if DEBUG
                                let r = analysisResult.report
                                print("[C1bMapper] active=\(showAnalysis) " +
                                    "mode=\(analysisModeRaw) measures=\(chart.measures.count) " +
                                    "degreeMismatch=\(r.totalDegreeMismatch) " +
                                    "(count=\(r.degreeCountMismatch),identity=\(r.degreeIdentityMismatch)) " +
                                    "ksMismatch=\(r.totalKSMismatch) " +
                                    "(count=\(r.ksCountMismatch),identity=\(r.ksIdentityMismatch))")
                                #endif
                            }
                            .onDisappear {
                                // [C2b-r1] 离开和弦谱（切回五线谱/切歌）标记不可见，
                                // 由 reevaluate 停轮询；r1 互斥分支下切走即触发。
                                chordFollow.setChartVisible(false)
                            }
                            .task(id: selectedSong?.id) {
                                // [C2a] 配置纯时间轴；转调不改 selectedSong.id，不会重建播放轴。
                                guard let song = selectedSong else { return }
                                // [C6a-r1] 仅 Classic 授权内置跟随门；时间轴仍不可用或撞
                                // 反复/起播/计数会话门时，gate 依旧返回真实原因，不会硬亮。
                                let isClassicLibrary = selectedSongIsFromBuiltin
                                chordFollow.configure(
                                    songID: song.id,
                                    isBuiltin: isClassicLibrary,
                                    hasMixedTimeSignature: song.hasMixedTimeSignature,
                                    build: chordFollowBuild(for: chart),
                                    allowsLibraryFollow: isClassicLibrary
                                )
                                // [C2c-2] chord 视图晚于 Trading 出现 / build 由 unavailable 变
                                // success 时，在配置完成后补偿注入；onAppear 只负责可见性恢复，
                                // 不在每次出现时清空高亮（终审约束 2）。token 不变，重复注入幂等。
                                if tradingCoordinator.isRunning {
                                    syncChordTradingHighlight()
                                }
                            }
                        } else if displayedMeasures.isEmpty {
                            Color.clear
                        } else {
                            sheetMusicView
                                .frame(maxWidth: .infinity, maxHeight: .infinity)
                                .background(Color.white)
                                .cornerRadius(12)
                                .overlay(alignment: .topLeading) {
                                    // 级数分析开关（左上角，独立模块，不影响现有布局）
                                    // 内置 Classic Jazz 歌不显示：分析引擎不识增三/slash/11，按分组归属判断
                                    if !displayedMeasures.isEmpty && !selectedSongIsFromBuiltin {
                                        // 【UI 优化】单击即弹出下拉菜单（原为长按 contextMenu，用户难以发现）。
                                        // 选择逻辑：点未选中的模式 → 切换并显示；点当前已显示的模式 → 关闭；
                                        // 另提供显式「隐藏分析」入口。
                                        HStack(spacing: 8) {
                                        analysisMenuButton

                                            // Lick 回编入口：仅可回编 Lick（带 lickDocumentID）显示；复用既有 editLickSong 链路
                                            if let sel = selectedSong, sel.lickDocumentID != nil {
                                                Button {
                                                    triggerImpactHaptic(.light)
                                                    editLickSong(sel)
                                                } label: {
                                                    Image(systemName: "pencil")
                                                        .font(.system(size: 18))
                                                        .foregroundColor(.gray)
                                                        .frame(width: 30, height: 30)
                                                        .background(.ultraThinMaterial)
                                                        .clipShape(Circle())
                                                        .frame(width: 44, height: 44)
                                                        .contentShape(Rectangle())
                                                }
                                                .buttonStyle(.plain)
                                                .help(NSLocalizedString("编辑 Lick", comment: ""))
                                                .accessibilityLabel(NSLocalizedString("编辑 Lick", comment: ""))
                                            }
                                        }
                                        .padding(.top, 8)
                                        // [C1 和弦谱] leading 12 -> 64：为常驻谱式切换键（12+44+8）让位；
                                        // # 菜单与 pencil 的显示条件、动作、44pt 热区均未改变。
                                        .padding(.leading, 64)
                                    }
                                }
                                .overlay(alignment: .topTrailing) {
                                    if !displayedMeasures.isEmpty {
                                        NoteColorLegendView()
                                    }
                                }
                                // [方案21] 原旋律 ⇄ 即兴 Solo 对照：当前曲自带旋律、且已生成过即兴才出现（与算法组无关）；
                                // 只换显示源、不重新随机。浮于乐谱顶部居中，不占底部播放工具栏（避开 top-leading 分析钮/top-trailing 图例）。
                                .overlay(alignment: .top) {
                                    if hasMelodyForCurrentSong && (hasGeneratedImprovisation || tradingDisplay.measures != nil) {
                                        Picker("", selection: $showOriginalMelody) {
                                            Text(NSLocalizedString("Original", comment: "")).tag(true)
                                            Text(NSLocalizedString("Solo", comment: "")).tag(false)
                                        }
                                        .pickerStyle(.segmented)
                                        .frame(width: 168)
                                        .padding(.top, 8)
                                        .onChange(of: showOriginalMelody) { _ in
                                            JazzMidiPlayer.shared.stop()
                                            playingNoteId = ""
                                            isPlaying = false
                                            isPaused = false
                                            soloVersion = UUID()   // 只刷新渲染，不触发生成
                                        }
                                    }
                                }
                                // [反复展开 v2] 导入警告横幅：反复/导航未展开时显示
                                .overlay(alignment: .topLeading) {
                                    if let msg = importWarningMessage {
                                        Text(msg)
                                            .font(.caption2)
                                            .foregroundColor(.white)
                                            .padding(.horizontal, 8)
                                            .padding(.vertical, 4)
                                            .background(Color.orange.opacity(0.9))
                                            .cornerRadius(4)
                                            .padding(.top, 40)
                                            .padding(.leading, 8)
                                    }
                                }
                                .shadow(color: Color.black.opacity(0.08), radius: 5, x: 0, y: 3)
                                // 切到内置 Classic Jazz 歌时自动关掉级数分析（按钮已隐藏，避免色块残留）
                                .onChange(of: selectedSong?.id) { _ in
                                    if selectedSongIsFromBuiltin { showAnalysis = false }
                                }
                                .onChange(of: analysisModeRaw) { _ in
                                    if showAnalysis { soloVersion = UUID() } // [J3] Key Sections 已开时切模式即时重渲染；关态无动作
                                }
                        }
                        // 🌟 P0-1: 生成中转圈遮罩（仅 ProgressView，无文字/无按钮，乐谱区中央）
                        if isGenerating {
                            ProgressView()
                                .scaleEffect(1.3)
                                .padding(28)
                                .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 14))
                        }
                    }
                    // [C1 和弦谱] 常驻左上角谱式切换键（空谱/内置曲/chord 模式均可见）；
                    // 不随 sheetMusicView 分支销毁，切换只换视图，不调用 stop()、不改播放状态。
                    .overlay(alignment: .topLeading) {
                        chordModeToggleButton
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .padding(.horizontal, contentHorizontalMargin)
                    .padding(.top, 12)

                    // 底部：乐队混音总控台 / [PianoRoll M1] 同尺寸卷帘分页（PadMixerView 零改动）
                    PianoRollMixerContainer(
                        isMixerExpanded: $showMixer,
                        showRoll: $showPianoRoll,
                        mixer: {
                            PadMixerView(
                                saxVolume: $saxVolume, pianoVolume: $pianoVolume,
                                bassVolume: $bassVolume, drumVolume: $drumVolume,
                                saxMuted: $saxMuted, pianoMuted: $pianoMuted,
                                bassMuted: $bassMuted, drumMuted: $drumMuted,
                                selectedStyle: $selectedStyle,
                                isExpanded: $showMixer,
                                enableTransform: $enableTransform,
                                selectedTransformMusician: $selectedTransformMusician,
                                guideColorEnabled: $guideColorEnabled,
                                guideLineColorEnabled: $guideLineColorEnabled,
                                grammarColorEnabled: $grammarColorEnabled,
                                lstmColorEnabled: $lstmColorEnabled,
                                group: selectedAlgorithmGroup,
                                isPlaying: isPlaying,
                                soloInstrument: $soloInstrument,
                                isSessionRunning: tradingCoordinator.isRunning
                            )
                        },
                        roll: {
                            // [M2-b] 统一可视化入口：KEYS（默认）/ ROLL β 分段切换；容器零改动。
                            VisualizerSwitcher(
                                rollStore: pianoRollStore,
                                keyStore: liveKeyStore,
                                onClose: {
                                    withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) {
                                        showPianoRoll = false
                                    }
                                }
                            )
                        }
                    )
                    .padding(.horizontal, contentHorizontalMargin)
                    .padding(.top, 12)
                    .padding(.bottom, 12)
                }
                // [专题13] 单一执行点：soloInstrument 变化 → 切换主采样器与回听（失败保留旧音色、仅日志）。
                .onChange(of: soloInstrument) { t in
                    do {
                        try JazzMidiPlayer.shared.switchSoloInstrument(t)
                    } catch {
                        #if DEBUG
                        dprint("⚠️ Solo 乐器切换失败: \(error.localizedDescription)")
                        #endif
                    }
                }
                // [PianoRoll M1-r1] 传输态合并裁决：延迟到本轮 isPlaying/isPaused 写入完成后读最终值，
                // 覆盖手动暂停/恢复/停止、风格暂停分支、重新生成、切链路、系统中断等全部出口；
                // 恢复瞬间的 (false,false) 中间态不会误清零（resolveTransport 内 paused/playing 优先）。
                .onChange(of: isPlaying) { _ in
                    // [MET-1b-b1] 节拍器传输裁决与 resolveTransport 一样延迟到本轮
                    // isPlaying/isPaused 同轮写完后的 deferred Task，避免把暂停中间态误判成曲终。
                    Task { @MainActor in
                        self.pianoRollStore.resolveTransport(playing: self.isPlaying, paused: self.isPaused)
                        self.metronome.applyTransport(isPlaying: self.isPlaying, isPaused: self.isPaused)
                        // [C2a] 同一 deferred 传输裁决驱动和弦谱跟随；false/false 幂等清高亮。
                        self.chordFollow.setTransport(playing: self.isPlaying, paused: self.isPaused)
                        // [M2-b] Keys 不保留冻结长音：暂停或最终非播放即清；恢复瞬态多清一次幂等无害
                        //（暂停时真实止音已发生）。需保护播放头不被误归零的是 Roll，由 resolveTransport 负责。
                        if self.isPaused || !self.isPlaying { self.liveKeyStore.reset() }
                    }
                }
                .onChange(of: isPaused) { _ in
                    Task { @MainActor in
                        self.pianoRollStore.resolveTransport(playing: self.isPlaying, paused: self.isPaused)
                        self.metronome.applyTransport(isPlaying: self.isPlaying, isPaused: self.isPaused)
                        // [C2a] 同一 deferred 传输裁决驱动和弦谱跟随；false/false 幂等清高亮。
                        self.chordFollow.setTransport(playing: self.isPlaying, paused: self.isPaused)
                        // [M2-b] Keys 不保留冻结长音：暂停或最终非播放即清；恢复瞬态多清一次幂等无害
                        //（暂停时真实止音已发生）。需保护播放头不被误归零的是 Roll，由 resolveTransport 负责。
                        if self.isPaused || !self.isPlaying { self.liveKeyStore.reset() }
                    }
                }
                // [MIDI Passthrough] 会话结束兜底：isRunning 变 false（自然结束/手动停止）→ 恢复直通
                .onChange(of: tradingCoordinator.isRunning) { running in
                    // [MET-1a] Trading 运行态双保险：启动动作处已停，这里覆盖其它置位路径。
                    if running {
                        metronome.stop()
                        // [M3-a2] 卷帘进入 Trading 运行态：放行 tick 与自动滚动门（Panel 无需改）。
                        pianoRollStore.setTradingRunning()
                        // [C2b-r1] Trading 走独立时间轴：门控 C2a 整曲轮询并清残留高亮。
                        chordFollow.setTradingActive(true)
                        // [C2c-2] config/fingerprint 已在 start 内 latch，注入逐和弦 provider；
                        // 仅在 isRunning 生命周期点调用，不随 body 重算清空高亮。
                        syncChordTradingHighlight()
                    } else {
                        MIDIPassthrough.engine.resume()
                        // [C2b-r1] 会话结束：按 chord 当前可见性恢复轮询裁决（在五线谱则不启动）。
                        chordFollow.setTradingActive(false)
                        // [C2c-2] 显式移除 Trading provider；迟到的切歌 reset 清理幂等。
                        chordFollow.setTradingHighlight(nil)
                        // [M3-a2] 不在此重置卷帘播放头：自然结束由 onTradingNaturalFinish 保留末位，
                        // 手动 stop 由 onTradingManualStop 归零；此处只做与谱面无关的旁路恢复。
                    }
                }
                // [M3-a1] Trading 累积谱版本（reset/overlay/live notation/遍间 skeleton）→
                // 只替换卷帘 SOLO 块，保留伴奏/和弦/播放头/token；clear() 发布 nil 时忽略。
                .onChange(of: tradingDisplay.version) { _ in
                    guard tradingCoordinator.isRunning,
                          let measures = tradingDisplay.measures else { return }
                    pianoRollStore.replaceTradingSoloMeasures(measures)
                }
                // [M3-a2] Trading 逐音高亮 → 卷帘 SOLO 活动块。段末/结束的空串只清活动音，
                // 不触发普通 receiveRawNoteID 的 endPlayback/resetHead。
                .onChange(of: tradingDisplay.highlightedNoteId) { noteID in
                    pianoRollStore.setTradingHighlight(noteID)
                }
                // [MET-1a] App 进后台或被系统中断（inactive：来电/控制中心等）时停拍。
                .onChange(of: metronomeScenePhase) { phase in
                    if phase == .background || phase == .inactive {
                        metronome.stop()
                    }
                }
                // 自动联动①：Grammar 卡 Grammar File（selectedAlgorithm）→ 覆盖 soloInstrument。
                .onChange(of: selectedAlgorithm) { algo in
                    soloInstrument = algo.soloInstrument
                    // [C13-Restore] 仅记忆 Grammar 算法（无 IO 谓词排除 Learning）；所有选中落地入口都经此回调。
                    if SoloInstrumentStartup.isPersistableGrammar(algo) {
                        UserDefaults.standard.set(algo.rawValue,
                                                  forKey: SoloInstrumentStartup.grammarAlgorithmKey)
                    }
                }
                // 自动联动②：Trading 卡 Grammar File（grammarFile 文件名）→ 反查算法 → 覆盖。
                .onChange(of: tradingCoordinator.grammarFile) { file in
                    if let algo = TradingSettingsCard.grammarAlgos.first(where: { $0.grammarFileName == file }) {
                        soloInstrument = algo.soloInstrument
                    }
                }
                // 自动联动③：Soloist 大师（selectedSoloistResource）→ 经回退算法 → 覆盖 soloInstrument。
                // 对齐 grammar 联动：选 BillEvans 自动换钢琴、JoePass 换吉他、Clifford/Chet 换小号等。
                .onChange(of: selectedSoloistResource) { resource in
                    if let descriptor = SoloistResourceDirectory.descriptor(for: resource) {
                        soloInstrument = descriptor.fallbackAlgorithm.soloInstrument
                    }
                }
                // 自动联动④：Use Soloist 开关 → 进入按当前 Soloist 资源换乐器、退出按当前 Grammar 算法恢复。
                // 覆盖"同一首歌内切到 Use Soloist"场景（此时资源未变、联动③不触发），保证各歌单行为一致。
                .onChange(of: useSoloistEnabled) { enabled in
                    if enabled {
                        if let descriptor = SoloistResourceDirectory.descriptor(for: selectedSoloistResource) {
                            soloInstrument = descriptor.fallbackAlgorithm.soloInstrument
                        }
                    } else {
                        soloInstrument = selectedAlgorithm.soloInstrument
                    }
                }
                .onChange(of: saxVolume)   { v in JazzMidiPlayer.shared.updateTrackVolume(track: 0, volume: v, isMuted: saxMuted) }
                .onChange(of: pianoVolume) { v in JazzMidiPlayer.shared.updateTrackVolume(track: 1, volume: v, isMuted: pianoMuted) }
                .onChange(of: bassVolume)  { v in JazzMidiPlayer.shared.updateTrackVolume(track: 2, volume: v, isMuted: bassMuted) }
                .onChange(of: drumVolume)  { v in JazzMidiPlayer.shared.updateTrackVolume(track: 3, volume: v, isMuted: drumMuted) }
                .onChange(of: saxMuted)    { m in JazzMidiPlayer.shared.updateTrackVolume(track: 0, volume: saxVolume, isMuted: m) }
                .onChange(of: pianoMuted)  { m in JazzMidiPlayer.shared.updateTrackVolume(track: 1, volume: pianoVolume, isMuted: m) }
                .onChange(of: bassMuted)   { m in JazzMidiPlayer.shared.updateTrackVolume(track: 2, volume: bassVolume, isMuted: m) }
                .onChange(of: drumMuted)   { m in JazzMidiPlayer.shared.updateTrackVolume(track: 3, volume: drumVolume, isMuted: m) }
               // 🌟 新增：监听伴奏风格切换，实现无缝热重载
                .onChange(of: selectedStyle) { newStyle in
                    #if DEBUG
                    dprint("🔍 [PadRootView] 风格切换: \(newStyle.rawValue)")
                    #endif
                    guard hasGeneratedSolo, (isPlaying || isPaused) else { return }
                    
                    var currentMeasure = startMeasureIndex
                    if !playingNoteId.isEmpty {
                        let parts = playingNoteId.split(separator: "-")
                        if parts.count >= 2, let m = Int(parts[1]) {
                            currentMeasure = m
                        }
                    }
                    
                    if isPaused {
                        // 🌟 核心修复：如果是暂停状态，绝不自动发声！
                        // 悄悄停止底层旧引擎，但保留 UI 上的高亮位置
                        JazzMidiPlayer.shared.stop()
                        
                        // 把下次点击播放的起点，对齐到当前暂停的小节
                        self.startMeasureIndex = currentMeasure
                        
                        // 状态重置为“未播放”，等待用户手动点击播放按钮
                        self.isPaused = false
                        self.isPlaying = false
                    } else {
                        // 🌟 如果当前正在热烈播放中，则直接无缝热重载新风格！
                        // 必须使用 tempo，保留用户手动调节的实时速度
                        // [PianoRoll M1] 镜像实际送入播放器的整段数组（worker 多遍/复制 N 遍均天然对齐），同 start/token。
                        let rollToken = UUID()
                        let rollStart = max(0, min(currentMeasure, max(0, displayedMeasures.count - 1)))
                        pianoRollStore.configureSolo(solo: displayedMeasures, startIndex: rollStart, bpm: Double(tempo), token: rollToken)
                        JazzMidiPlayer.shared.playWithAccompaniment(
                            solo: displayedMeasures,   // [方案19] 热重载播放跟随当前显示源
                            bpm: Double(tempo),
                            style: newStyle.rawValue,
                            startMeasure: rollStart,
                            mirrorToken: rollToken
                        )
                        self.taskSourceIsOriginal = showOriginalMelody   // 防御性记录：热重载新建 playTask，同步其源身份
                        self.isPlaying = true
                        self.isPaused = false
                        // [C2a] 风格热重载是新会话；若从非 0 小节起播，门控按 nonZeroStart 降级。
                        latchChordFollow(start: rollStart, playedCount: displayedMeasures.count,
                                         passes: 1, source: .styleReload)
                    }
                }
            } else {
                VStack {
                    Spacer()
                    Text(NSLocalizedString("请从左侧选择一首歌曲", comment: ""))
                        .foregroundColor(.secondary)
                    Spacer()
                }
            }
            
            // 侧边栏隐藏时，左侧边缘的呼出按钮（仅 compact 模式显示）
            if !showSidebar && horizontalSizeClass == .compact {
                Button(action: {
                    withAnimation(.easeInOut(duration: 0.2)) {
                        showSidebar = true
                    }
                }) {
                    Image(systemName: "chevron.right")
                        .font(.headline)
                        .foregroundColor(.white)
                        .frame(width: 20, height: 60)
                        .background(Color.blue)
                        .cornerRadius(4)
                }
                .padding(.leading, 2)
                .transition(.opacity)
            }
        }
    }
    
    // MARK: - 和弦进行概览
    private func chordOverview(for song: JazzSong) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(Array(song.measures.enumerated()), id: \.offset) { _, measureChords in
                    // 每个小节的和弦用斜杠连起来显示
                    let chordText = measureChords.joined(separator: " / ")
                    Text(chordText)
                        .font(.caption)
                        .fontWeight(.medium)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4)
                        .background(Color.blue.opacity(0.1))
                        .foregroundColor(.blue)
                        .cornerRadius(4)
                }
            }
        }
    }
    
    // MARK: - 钢琴键盘辅助
    private func midiNumber(from pitch: String) -> Int? {
        // pitch 格式如 "C/4", "F#/4", "Bb/3"
        let cleaned = pitch.replacingOccurrences(of: " 前导", with: "")
        let parts = cleaned.split(separator: "/")
        guard parts.count == 2 else { return nil }
        
        var noteName = String(parts[0]).lowercased()
        let octave = Int(parts[1]) ?? 4
        
        // 统一音名格式
        noteName = noteName.replacingOccurrences(of: "b", with: "b")
        noteName = noteName.replacingOccurrences(of: "#", with: "#")
        
        let noteMap: [String: Int] = [
            "c": 0, "c#": 1, "db": 1,
            "d": 2, "d#": 3, "eb": 3,
            "e": 4,
            "f": 5, "f#": 6, "gb": 6,
            "g": 7, "g#": 8, "ab": 8,
            "a": 9, "a#": 10, "bb": 10,
            "b": 11
        ]
        
        guard let noteValue = noteMap[noteName] else { return nil }
        // MIDI 编号 = (八度 + 1) * 12 + 音名数值
        return (octave + 1) * 12 + noteValue
    }
    
    // MARK: - 播放控制
    // [专题31 死代码标注] 本视图全工程零引用、用户点不到。若未来启用，其内播放按钮必须先补
    // taskSourceIsOriginal = showOriginalMelody，否则会破坏播放源一致性闸门；删除/清理另立专项。
    private var playbackControls: some View {
        HStack(spacing: 12) {
            Button(action: {
                JazzMidiPlayer.shared.onNotePlay = { noteId in
                    DispatchQueue.main.async {
                        self.playingNoteId = noteId
                        
                        // 解析音符 ID，更新钢琴键盘高亮
                        let parts = noteId.split(separator: "-")
                        guard parts.count == 3,
                              let measureIndex = Int(parts[1]),
                              let noteIndex = Int(parts[2]),
                              measureIndex < self.displayedMeasures.count,
                              noteIndex < self.displayedMeasures[measureIndex].notes.count else {
                            return
                        }
                        
                        let note = self.displayedMeasures[measureIndex].notes[noteIndex]
                        if !note.isRest, let midi = self.midiNumber(from: note.pitch) {
                            self.activeMidiNotes = [midi]
                        } else {
                            self.activeMidiNotes = []
                        }
                    }
                }
                // 换成调用我们即将新增的全乐队播放方法
                JazzMidiPlayer.shared.playWithAccompaniment(solo: displayedMeasures, bpm: Double(selectedSong?.tempo ?? 120), style: selectedStyle.rawValue)  // [方案19] 跟随显示源
            }) {
                Label(NSLocalizedString("播放", comment: ""), systemImage: "play.fill")
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 10)
                    .background(Color.green)
                    .foregroundColor(.white)
                    .cornerRadius(8)
            }
            
            Button(action: {
                JazzMidiPlayer.shared.stop()
                self.playingNoteId = ""
            }) {
                Label(NSLocalizedString("停止", comment: ""), systemImage: "stop.fill")
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 10)
                    .background(Color.red)
                    .foregroundColor(.white)
                    .cornerRadius(8)
            }
        }
    }
}

// MARK: - 废纸篓条目（被删歌曲 + 原始所属组名，供恢复）
private extension PadRootView {
    
    /// 判断是否为升号调（决定和弦根音用升号还是降号拼写）
    static func isSharpKey(_ key: String) -> Bool {
        let flatKeys: Set<String> = [
            "F", "Bb", "Eb", "Ab", "Db", "Gb", "Cb",
            "Fm", "Bbm", "Ebm", "Abm", "Dbm", "Gbm", "Cbm"
        ]
        return !flatKeys.contains(key)
    }
    
    /// 调名 → pitch class（0=C, 1=C#/Db ... 11=B）
    static func keyToPitchClass(_ key: String) -> Int? {
        let rootName: String
        if key.hasSuffix("m") {
            rootName = String(key.dropLast())
        } else {
            rootName = key
        }
        
        let keyMap: [String: Int] = [
            "C": 0, "C#": 1, "Db": 1,
            "D": 2, "D#": 3, "Eb": 3,
            "E": 4,
            "F": 5, "F#": 6, "Gb": 6,
            "G": 7, "G#": 8, "Ab": 8,
            "A": 9, "A#": 10, "Bb": 10,
            "B": 11
        ]
        
        return keyMap[rootName]
    }
    
    /// 计算两个调之间的半音差（正数=升高，负数=降低，取最短路径）
    static func semitoneDifference(from fromKey: String, to toKey: String) -> Int {
        guard let fromPC = keyToPitchClass(fromKey),
              let toPC = keyToPitchClass(toKey) else {
            return 0
        }
        var diff = toPC - fromPC
        if diff > 6 { diff -= 12 }
        if diff < -6 { diff += 12 }
        return diff
    }
    
    /// 拆分和弦名 → (根音, 后缀)，例如 "F#m7b5" → ("F#", "m7b5")
    static func splitChord(_ chord: String) -> (root: String, suffix: String)? {
        let trimmed = chord.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        
        var rootEndIndex = trimmed.index(after: trimmed.startIndex)
        
        // 第二个字符如果是 # 或 b，说明根音带升降号
        if trimmed.count > 1 {
            let secondChar = trimmed[trimmed.index(after: trimmed.startIndex)]
            if secondChar == "#" || secondChar == "b" {
                rootEndIndex = trimmed.index(trimmed.startIndex, offsetBy: 2)
            }
        }
        
        let root = String(trimmed[..<rootEndIndex])
        let suffix = String(trimmed[rootEndIndex...])
        return (root, suffix)
    }
    
    /// 转调单个根音（根据目标调决定用升号还是降号）
    static func transposeRoot(_ root: String, by semitones: Int, preferSharps: Bool) -> String {
        let rootMap: [String: Int] = [
            "C": 0, "C#": 1, "Db": 1,
            "D": 2, "D#": 3, "Eb": 3,
            "E": 4,
            "F": 5, "F#": 6, "Gb": 6,
            "G": 7, "G#": 8, "Ab": 8,
            "A": 9, "A#": 10, "Bb": 10,
            "B": 11
        ]
        
        guard let pc = rootMap[root] else { return root }
        
        let newPC = (pc + semitones + 12) % 12
        
        let sharpNames = ["C", "C#", "D", "D#", "E", "F", "F#", "G", "G#", "A", "A#", "B"]
        let flatNames  = ["C", "Db", "D", "Eb", "E", "F", "Gb", "G", "Ab", "A", "Bb", "B"]
        
        return preferSharps ? sharpNames[newPC] : flatNames[newPC]
    }
    
    /// 转调单个和弦（根音移动，后缀不变）
    static func transposeChord(_ chord: String, by semitones: Int, preferSharps: Bool) -> String {
        guard let (root, suffix) = splitChord(chord) else { return chord }
        let newRoot = transposeRoot(root, by: semitones, preferSharps: preferSharps)
        return newRoot + suffix
    }
    
    /// 转调整首歌曲（所有和弦 + 调号，时值不变）
    static func transposeSong(_ song: JazzSong, to newKey: String) -> JazzSong {
        let semitones = semitoneDifference(from: song.key, to: newKey)
        let preferSharps = isSharpKey(newKey)
        
        let transposedMeasures = song.measures.map { measure in
            measure.map { chord in
                transposeChord(chord, by: semitones, preferSharps: preferSharps)
            }
        }
        
        return JazzSong(
            title: song.title,
            composer: song.composer,
            style: song.style,
            tempo: song.tempo,
            key: newKey,
            measures: transposedMeasures,
            measureDurations: song.measureDurations
        )
    }
}
// MARK: - 辅助：根据小节内和弦数量自动分配每个和弦的拍数（4/4拍）
/// 前短后长原则：前面的和弦变化快（时值短），后面的和弦稳定（时值长）
private func vexFlowTicks(for encodedDuration: String) -> Double {
    let parts = encodedDuration.components(separatedBy: "_t")
    // 1. 先剥离休止符标记
    let durWithDot = parts[0].replacingOccurrences(of: "r", with: "")
    // 2. 🌟 关键修复：剥离附点标记字母 'd'，获取纯净的基础时值用来做 switch 匹配
    let baseDur = durWithDot.replacingOccurrences(of: "d", with: "")
    let tupletVal = parts.count > 1 ? Int(parts[1]) ?? 0 : 0
    
    var baseTicks: Double = 4096
    // 3. 使用纯净的 baseDur 匹配，这样 "8d" 就能正确匹配到 "8" 了
    switch baseDur {
    case "w":  baseTicks = 4096
    case "h":  baseTicks = 2048
    case "q":  baseTicks = 1024
    case "8":  baseTicks = 512
    case "16": baseTicks = 256
    case "32": baseTicks = 128
    case "64": baseTicks = 64
    case "128":baseTicks = 32
    default:   baseTicks = 1024
    }
    
    // 4. 判断原始字符串是否包含附点
    if durWithDot.contains("d") { baseTicks *= 1.5 }
    
    // 5. 连音缩放
    if tupletVal == 3 { baseTicks *= 2.0/3.0 }
    else if tupletVal == 5 { baseTicks *= 4.0/5.0 }
    else if tupletVal == 7 { baseTicks *= 4.0/7.0 }
    
    return baseTicks
}

private extension PadRootView {
    // MARK: - terminalType → MusicTheoryTag 映射 (GrammarNoteConverter 透传链路)
    func tagFromTerminalType(_ raw: String?) -> MusicTheoryTag {
        guard let raw = raw else { return .colorTone }
        switch raw {
        case "C":                    return .chordTone
        case "A":                    return .approachNote
        case "L", "S", "H":          return .colorTone
        case "X", "Y":               return .foreignTone
        default:                     return .colorTone
        }
    }
    
    // MARK: [P1.5] 屏幕染色宽度：跟随最终实际听到的输出
    // Transform 开→✝+调音台宽度；关→各链路卡片自己的宽度。对应闸门未开时输出无色彩音，
    // 取 conservative 不影响可见音符的染色。
    private var effectiveDisplayPalette: ColorPaletteMode {
        if enableTransform {
            guard guideColorEnabled else { return .conservative }
            return ColorPaletteMode(rawValue: transformWidthRaw) ?? .conservative
        }
        switch selectedAlgorithmGroup {
        case .guide:
            guard guideLineColorEnabled else { return .conservative }
            return ColorPaletteMode(rawValue: guideSkeletonWidthRaw) ?? .conservative
        case .learning:
            guard lstmColorEnabled else { return .conservative }
            return ColorPaletteMode(rawValue: learningWidthRaw) ?? .conservative
        default:
            guard grammarColorEnabled else { return .conservative }
            return ColorPaletteMode(rawValue: grammarWidthRaw) ?? .conservative
        }
    }

    // MARK: - 乐理标签检测: 根据MIDI音高和和弦名判断音符类型
    func detectMusicTheoryTag(midiPitch: Int, chordName: String) -> MusicTheoryTag {
    guard !chordName.isEmpty, midiPitch >= 0 else { return .chordTone }
    let quality = ChordQuality(chordName: chordName)
    let rpc = chordRootPC(chordName)
    let pc = ((midiPitch % 12) + 12) % 12
    
    // 和弦音: root, 3rd, 5th, 7th (含alt如 b5, #5)
    let chordPCs = Set(ChordQualityAuthority.chordIntervals(forChordName: chordName, quality: quality).map { ($0 + rpc) % 12 })
    if chordPCs.contains(pc) { return .chordTone }
    // D4: 染色跟随用户选择的色彩档位（full 时 b9/#9 等全量变化音也归为绿色色彩音，做到看到=听到）
    // [旧码封存 P1.5] let viewPalette = ColorPaletteMode(rawValue: colorModeRaw) ?? .conservative
    let viewPalette = effectiveDisplayPalette
    let colorBase: [Int]
    if viewPalette == .full {
        // full：维持现状 = conservative ∪ 权威色 / Java 全量粗桶（R2 并集，只增不减）
        colorBase = quality.colorIntervals(for: chordName, palette: .full)
    } else {
        // Conservative（对齐 Coloration.classify R2）：保守池 ∪ 权威词条色；权威色为空则回保守池。
        // 修复 L34 遗漏：此前非 full 只取保守族池、未并权威色，裸小 m 键 b7=10 出骨干后被误标红外音。
        let authorityColor = ChordQualityAuthority.entry(forChordName: chordName)?.color ?? []
        let conservativeBase = quality.colorIntervals(for: chordName, palette: .conservative)
        colorBase = authorityColor.isEmpty
            ? conservativeBase
            : Array(Set(conservativeBase).union(Set(authorityColor))).sorted()
    }
    let colorPCs = Set(colorBase.map { ($0 + rpc) % 12 })
    if colorPCs.contains(pc) { return .colorTone }
    // 非和弦/色彩音不做事后推断 — 趋近音由 Grammar 终端类型唯一决定
    return .foreignTone
}

/// 验证趋近音与目标音是否构成半音级进关系（对齐Java原版: ±1半音, 不含全音）
func isStepwiseApproach(_ appPitch: Int, _ targetPitch: Int) -> Bool {
    guard appPitch >= 0, targetPitch >= 0 else { return false }
    return abs(appPitch - targetPitch) == 1
}

/// 解析和弦根音的pitch class
    func chordRootPC(_ name: String) -> Int {
    let normalized = name
        .replacingOccurrences(of: "♭", with: "b")
        .replacingOccurrences(of: "♯", with: "#")
    let c = Array(normalized); guard !c.isEmpty else { return 0 }
    var s = String(c[0]).uppercased()
    if c.count > 1, c[1] == "#" || c[1] == "b" { s.append(c[1]) }
    let m: [String:Int] = [
        "C": 0, "B#": 0,
        "C#": 1, "Db": 1,
        "D": 2,
        "D#": 3, "Eb": 3,
        "E": 4, "Fb": 4,
        "F": 5, "E#": 5,
        "F#": 6, "Gb": 6,
        "G": 7,
        "G#": 8, "Ab": 8,
        "A": 9,
        "A#": 10, "Bb": 10,
        "B": 11, "Cb": 11
    ]
    return m[s] ?? 0
    }
}

// MARK: - 🌟 倚音预处理专属数据结构
