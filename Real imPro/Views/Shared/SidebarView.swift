import SwiftUI
import os

struct TrashItem: Identifiable, Codable {
    var id = UUID()
    let song: JazzSong
    let sourcePlaylist: String
}

// MARK: - 📋 侧边栏视图
struct SidebarView: View {
    @Binding var playlists: [JazzPlaylist]
    @Binding var selectedPlaylistIndex: Int
    @Binding var selectedSong: JazzSong?
    var onImportFromFile: () -> Void
    var onImportFromLink: () -> Void
    /// iPad Lick Collection 第一版入口；nil 时（如 Phone）不显示“+”。
    var onNewBlankLick: (() -> Void)? = nil
    // 内置 Classic Melodies 分组相关（默认 nil = 没有内置库，行为与旧版完全一致）
    var builtinPlaylistName: String? = nil
    // 内置 For Soloist 分组名（默认 nil = 没有该库，行为与旧版完全一致）
    var forSoloistPlaylistName: String? = nil
    // 内置 Jazz Standards 分组名（默认 nil = 没有该库；固定不可隐藏/不可删，单曲不进废纸篓）
    var standardsPlaylistName: String? = nil
    // 内置 Exercises 练习曲集分组名（默认 nil = 没有该库；副标题不展示作曲家署名）
    var practicePlaylistName: String? = nil
    // For Soloist 歌曲 id → 大师友好名（区分同名版本；默认空，零影响）
    var forSoloistMaster: [UUID: String] = [:]
    var onDeleteBuiltinSong: ((JazzSong) -> Void)? = nil
    var onHideBuiltinPlaylist: ((String) -> Void)? = nil
    var onRestoreBuiltinPlaylist: (() -> Void)? = nil
    // 用户导入的命名分组（默认空 = 无；这些组支持整组删除）
    var importedPlaylistNames: Set<String> = []
    var onDeleteImportedGroup: ((String) -> Void)? = nil
    // 废纸篓（仅 My Songs / 导入组的单曲删除进入；内置组不进）
    var trashItems: [TrashItem] = []
    var onMoveSongToTrash: ((JazzSong, JazzPlaylist) -> Void)? = nil  // 单曲移入废纸篓
    var onClearMySongs: (() -> Void)? = nil                          // 清空 My Songs（保留 Demo）
    var onRestoreTrashItem: ((TrashItem) -> Void)? = nil             // 恢复废纸篓单曲
    var onDeleteTrashItem: ((TrashItem) -> Void)? = nil              // 废纸篓单曲永久删
    var onEmptyTrash: (() -> Void)? = nil                            // 清空废纸篓
    /// Lick 条目删除：直接删条目 + 源文档 + 内存键，不进废纸篓。
    var onDeleteLickSong: ((JazzSong) -> Void)? = nil
    /// 内置 Lick demo 文档 id 集合（默认空；这些条目不挂删除按钮，区别于用户自存 Lick）。
    var builtinLickDemoIDs: Set<UUID> = []

    // 待确认的删除动作（统一一个弹窗承载多种删除）
    private enum PendingDeletion {
        case userSong(JazzSong, JazzPlaylist)  // 用户组单曲（My Songs / 导入组）：移入废纸篓，带上所属分组
        case builtinSong(JazzSong)             // 内置单曲：持久化隐藏（不进废纸篓）
        case builtinGroup(String)              // 内置整组：持久化隐藏（可恢复）
        case importedGroup(String)             // 导入整组：直接彻底删除（不进废纸篓）
        case lickSong(JazzSong)                // Lick Collection 单曲：直接删，不进废纸篓
        case mySongsClear                      // 清空 My Songs（保留 Demo，其余进废纸篓）
        case trashSong(TrashItem)              // 废纸篓单曲：永久删除
        case emptyTrash                        // 清空废纸篓：永久删除
    }
    @State private var pendingDeletion: PendingDeletion? = nil
    @State private var showDeleteConfirm = false        // 删除确认弹窗
    @State private var pendingRestore: TrashItem? = nil // 待恢复的废纸篓条目（恢复确认弹窗）
    @State private var searchText = ""
    @State private var trashCollapsed = false           // 废纸篓分组折叠态
    // 用“折叠集合”：默认空 = 全部展开，新增分组也自动展开，无需额外同步
    @State private var collapsedPlaylists: Set<UUID> = []
    // 首次出现时把所有分组强制收起（重启后默认全收，不记忆上次展开态）
    @State private var didInitialCollapse = false

    var currentPlaylist: JazzPlaylist {
        playlists[selectedPlaylistIndex]
    }

    /// 组内按搜索词过滤（标题/作曲家）
    private func filteredSongs(in playlist: JazzPlaylist) -> [JazzSong] {
        guard !searchText.isEmpty else { return playlist.songs }
        return playlist.songs.filter {
            $0.title.localizedCaseInsensitiveContains(searchText) ||
            $0.composer.localizedCaseInsensitiveContains(searchText)
        }
    }

    /// 搜索时隐藏无匹配的分组
    private var visiblePlaylists: [JazzPlaylist] {
        playlists.filter { !filteredSongs(in: $0).isEmpty }
    }

    /// 内置组名集合（Classic Melodies + Jazz Standards）；For Soloist 维持现状不纳入
    private func builtinName(_ name: String?) -> Bool {
        name == builtinPlaylistName || name == standardsPlaylistName
    }

    private func isBuiltin(_ playlist: JazzPlaylist) -> Bool {
        builtinName(playlist.name)
    }

    /// 是否为 Jazz Standards 固定组（不可隐藏/不可删）
    private func isStandards(_ playlist: JazzPlaylist) -> Bool {
        playlist.name == standardsPlaylistName
    }

    /// 是否为 Exercises 内置练习曲集（副标题不展示作曲家署名）
    private func isPractice(_ playlist: JazzPlaylist) -> Bool {
        playlist.name == practicePlaylistName
    }

    /// My Songs 固定为 playlists[0]
    private func isMySongs(_ playlist: JazzPlaylist) -> Bool {
        playlists.firstIndex(where: { $0.id == playlist.id }) == 0
    }

    /// 当前行是否属于 Lick Collection（按 source 逻辑标识判定，不依赖本地化组名）。
    private func isLickSong(_ song: JazzSong) -> Bool {
        song.source == LickScoreToPlaylistMapper.lickSource
    }

    /// 当前行是否为内置 Lick demo（不可删）：属于 Lick 且文档 id 在内置集合内。
    private func isBuiltinDemoLick(_ song: JazzSong) -> Bool {
        isLickSong(song) && song.lickDocumentID.map { builtinLickDemoIDs.contains($0) } ?? false
    }

    /// Demo 固定为 My Songs 的第一首，写死不可删
    private func isDemo(_ song: JazzSong, in playlist: JazzPlaylist) -> Bool {
        isMySongs(playlist) && playlist.songs.first?.id == song.id
    }

    /// 废纸篓按搜索词过滤（标题/作曲家）
    private var filteredTrashItems: [TrashItem] {
        guard !searchText.isEmpty else { return trashItems }
        return trashItems.filter {
            $0.song.title.localizedCaseInsensitiveContains(searchText) ||
            $0.song.composer.localizedCaseInsensitiveContains(searchText)
        }
    }

    private func toggleCollapse(_ id: UUID) {
        if collapsedPlaylists.contains(id) { collapsedPlaylists.remove(id) }
        else { collapsedPlaylists.insert(id) }
    }

    private func confirmDeletion() {
        guard let pending = pendingDeletion else { return }
        switch pending {
        case .userSong(let song, let playlist):
            onMoveSongToTrash?(song, playlist)
        case .builtinSong(let song):
            onDeleteBuiltinSong?(song)
        case .builtinGroup(let name):
            onHideBuiltinPlaylist?(name)
        case .importedGroup(let name):
            onDeleteImportedGroup?(name)
        case .lickSong(let song):
            onDeleteLickSong?(song)
        case .mySongsClear:
            onClearMySongs?()
        case .trashSong(let item):
            onDeleteTrashItem?(item)
        case .emptyTrash:
            onEmptyTrash?()
        }
        pendingDeletion = nil
    }

    private var deleteMessage: String {
        switch pendingDeletion {
        case .userSong(let s, _):
            return String(format: NSLocalizedString("将「%@」移入废纸篓？", comment: ""), s.title)
        case .builtinSong(let s):
            return String(format: NSLocalizedString("确定要删除「%@」吗？", comment: ""), s.title)
        case .builtinGroup(let name):
            return String(format: NSLocalizedString("确定要隐藏整个「%@」列表吗？可在下方菜单恢复。", comment: ""), name)
        case .importedGroup(let name):
            return String(format: NSLocalizedString("确定删除整个「%@」歌单及其全部歌曲吗？此操作不可恢复。", comment: ""), name)
        case .lickSong(let s):
            return String(format: NSLocalizedString("确定删除「%@」吗？此操作将同时移除其编辑器文档，不可恢复。", comment: ""), s.title)
        case .mySongsClear:
            return NSLocalizedString("确定清空 My Songs 中除 Demo 外的全部歌曲吗？这些歌曲会移入废纸篓，可随时恢复。", comment: "")
        case .trashSong(let item):
            return String(format: NSLocalizedString("确定永久删除「%@」吗？此操作不可恢复。", comment: ""), item.song.title)
        case .emptyTrash:
            return NSLocalizedString("确定清空废纸篓吗？其中所有歌曲将被永久删除，此操作不可恢复。", comment: "")
        case .none:
            return ""
        }
    }

    /// 内置组当前是否被隐藏（隐藏后底部菜单显示“恢复”）
    private var builtinGroupHidden: Bool {
        guard let name = builtinPlaylistName else { return false }
        return !playlists.contains { $0.name == name }
    }

    var body: some View {
        VStack(spacing: 0) {

            // 搜索框
            HStack {
                Image(systemName: "magnifyingglass")
                    .foregroundColor(.secondary)
                TextField(NSLocalizedString("搜索歌曲", comment: ""), text: $searchText)
                    .textFieldStyle(.plain)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(Color.gray.opacity(0.1))
            .cornerRadius(8)
            .padding(.horizontal, 18)
            .padding(.bottom, 8)
            .onAppear {
                // 重启后默认全部收起，仅首次执行一次；运行中用户可自由展开/收起
                guard !didInitialCollapse else { return }
                didInitialCollapse = true
                collapsedPlaylists = Set(playlists.map { $0.id })
                trashCollapsed = true
            }

            Divider()

            // 分组歌曲列表：每个播放列表一个可折叠分组（组标题行 + 展开后的歌曲行）
            List(selection: $selectedSong) {
                ForEach(visiblePlaylists, id: \.id) { playlist in
                    PlaylistGroupHeader(
                        name: playlist.name,
                        count: playlist.songs.count,
                        isExpanded: !collapsedPlaylists.contains(playlist.id)
                    )
                    .listRowInsets(EdgeInsets(top: 0, leading: 0, bottom: 0, trailing: 0))
                    .contentShape(Rectangle())
                    .onTapGesture { toggleCollapse(playlist.id) }
                    .swipeActions(edge: .trailing) {
                        // 内置分组：左滑整组隐藏（可恢复）；
                        // My Songs：左滑清空除 Demo 外的全部歌曲（组与 Demo 保留，歌曲进废纸篓）；
                        // 用户导入分组：左滑整组彻底删除（不可恢复）。
                        if isBuiltin(playlist) && !isStandards(playlist) {
                            Button(role: .destructive) {
                                pendingDeletion = .builtinGroup(playlist.name)
                                showDeleteConfirm = true
                            } label: {
                                Label(NSLocalizedString("隐藏列表", comment: ""), systemImage: "eye.slash")
                            }
                        } else if isMySongs(playlist) {
                            if playlist.songs.count > 1 {
                                Button(role: .destructive) {
                                    pendingDeletion = .mySongsClear
                                    showDeleteConfirm = true
                                } label: {
                                    Label(NSLocalizedString("清空", comment: ""), systemImage: "trash")
                                }
                            }
                        } else if importedPlaylistNames.contains(playlist.name) {
                            Button(role: .destructive) {
                                pendingDeletion = .importedGroup(playlist.name)
                                showDeleteConfirm = true
                            } label: {
                                Label(NSLocalizedString("删除列表", comment: ""), systemImage: "trash")
                            }
                        }
                    }

                    if !collapsedPlaylists.contains(playlist.id) {
                        ForEach(filteredSongs(in: playlist), id: \.id) { song in
                            let isForSoloist = playlist.name == forSoloistPlaylistName
                            SongRow(song: song, isSelected: selectedSong?.id == song.id,
                                    badge: isForSoloist
                                        ? String(format: "%@ · %d %@",
                                                 NSLocalizedString("和声骨架", comment: ""),
                                                 song.measures.count,
                                                 NSLocalizedString("小节", comment: ""))
                                        : nil,
                                    masterTag: isForSoloist ? forSoloistMaster[song.id] : nil,
                                    isLick: isLickSong(song),
                                    hideComposer: isStandards(playlist) || isPractice(playlist))
                                .listRowInsets(EdgeInsets(top: 0, leading: 10, bottom: 0, trailing: 0))
                                .contentShape(Rectangle())
                                .onTapGesture {
                                    selectedSong = song
                                }
                                .swipeActions(edge: .trailing) {
                                    // Lick 单曲：直接删（不进废纸篓）；Standards 固定不可删；内置单曲：隐藏；Demo 无删除；其余用户单曲：移入废纸篓
                                    if isLickSong(song) && !isBuiltinDemoLick(song) {
                                        Button(role: .destructive) {
                                            pendingDeletion = .lickSong(song)
                                            showDeleteConfirm = true
                                        } label: {
                                            Label(NSLocalizedString("删除", comment: ""), systemImage: "trash")
                                        }
                                    } else if isStandards(playlist) {
                                        // Jazz Standards 固定组：单曲不可删，不挂操作按钮，也不进废纸篓
                                    } else if isBuiltin(playlist) {
                                        Button(role: .destructive) {
                                            pendingDeletion = .builtinSong(song)
                                            showDeleteConfirm = true
                                        } label: {
                                            Label(NSLocalizedString("删除", comment: ""), systemImage: "trash")
                                        }
                                    } else if !isDemo(song, in: playlist) {
                                        Button(role: .destructive) {
                                            pendingDeletion = .userSong(song, playlist)
                                            showDeleteConfirm = true
                                        } label: {
                                            Label(NSLocalizedString("删除", comment: ""), systemImage: "trash")
                                        }
                                    }
                                }
                        }
                    }
                }

                // 废纸篓分组（独立于 playlists：不参与播放/选中，点按弹恢复，可永久删或整篓清空）
                if !filteredTrashItems.isEmpty {
                    PlaylistGroupHeader(
                        name: NSLocalizedString("废纸篓", comment: ""),
                        count: trashItems.count,
                        isExpanded: !trashCollapsed
                    )
                    .listRowInsets(EdgeInsets(top: 0, leading: 0, bottom: 0, trailing: 0))
                    .contentShape(Rectangle())
                    .onTapGesture { trashCollapsed.toggle() }
                    .swipeActions(edge: .trailing) {
                        Button(role: .destructive) {
                            pendingDeletion = .emptyTrash
                            showDeleteConfirm = true
                        } label: {
                            Label(NSLocalizedString("清空", comment: ""), systemImage: "trash.slash")
                        }
                    }

                    if !trashCollapsed {
                        ForEach(filteredTrashItems) { item in
                            SongRow(song: item.song, isSelected: false)
                                .listRowInsets(EdgeInsets(top: 0, leading: 10, bottom: 0, trailing: 0))
                                .contentShape(Rectangle())
                                .opacity(0.65)
                                .onTapGesture {
                                    pendingRestore = item
                                }
                                .swipeActions(edge: .trailing) {
                                    Button(role: .destructive) {
                                        pendingDeletion = .trashSong(item)
                                        showDeleteConfirm = true
                                    } label: {
                                        Label(NSLocalizedString("永久删除", comment: ""), systemImage: "trash")
                                    }
                                }
                        }
                    }
                }
            }
            .listStyle(.plain)
            .alert(
                NSLocalizedString("删除", comment: ""),
                isPresented: $showDeleteConfirm
            ) {
                Button(NSLocalizedString("取消", comment: ""), role: .cancel) {
                    pendingDeletion = nil
                }
                Button(NSLocalizedString("删除", comment: ""), role: .destructive) {
                    confirmDeletion()
                }
            } message: {
                Text(deleteMessage)
            }
            // 废纸篓单曲：点按弹“恢复到初始列表”确认
            .alert(
                NSLocalizedString("恢复", comment: ""),
                isPresented: Binding(
                    get: { pendingRestore != nil },
                    set: { if !$0 { pendingRestore = nil } }
                )
            ) {
                Button(NSLocalizedString("取消", comment: ""), role: .cancel) {
                    pendingRestore = nil
                }
                Button(NSLocalizedString("恢复", comment: "")) {
                    if let item = pendingRestore { onRestoreTrashItem?(item) }
                    pendingRestore = nil
                }
            } message: {
                Text(NSLocalizedString("您想将它恢复到初始播放列表吗？", comment: ""))
            }

            Divider()

            // 底部操作栏（用原生 Menu：无需维护 isPresented 开关，每次点击都由系统直接弹出，
            // 规避 confirmationDialog 在导入引发重绘后开关/锚点失效、第二次点击无反应的问题）
            HStack {
                Menu {
                    Button {
                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                        onImportFromFile()
                    } label: {
                        Label(NSLocalizedString("从文件导入", comment: ""), systemImage: "folder")
                    }
                    Button {
                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                        onImportFromLink()
                    } label: {
                        Label(NSLocalizedString("从链接导入", comment: ""), systemImage: "link")
                    }
                    // 内置组被隐藏后，在此恢复（仅菜单项，不改变底部栏布局与尺寸）
                    if builtinGroupHidden {
                        Button {
                            UIImpactFeedbackGenerator(style: .light).impactOccurred()
                            onRestoreBuiltinPlaylist?()
                        } label: {
                            Label(NSLocalizedString("恢复经典旋律", comment: ""), systemImage: "arrow.uturn.backward")
                        }
                    }
                } label: {
                    Label(NSLocalizedString("导入曲谱", comment: ""), systemImage: "square.and.arrow.down")
                        .font(.caption)
                        .frame(minHeight: 44)
                        .contentShape(Rectangle())
                }

                Spacer()

                if let onNewBlankLick {
                    Button {
                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                        onNewBlankLick()
                    } label: {
                        Text("Add Lick")
                            .font(.caption)
                            .frame(minHeight: 44)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Add Lick")
                }
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 10)
        }
        .background(Color(.systemBackground))
    }
}

// MARK: - 播放列表分组标题行（组名 + 数量 + 右侧展开箭头）
