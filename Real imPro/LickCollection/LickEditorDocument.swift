import Foundation

/// 编辑器草稿文档：持久化内容 + 当前光标/选中状态。
///
/// 撤销栈只保存在内存中的 `LickEditorState`，不写入草稿 JSON；
/// 杀进程后恢复的是最后一次保存的乐谱与光标，不恢复 undo/redo 历史。
struct LickEditorDocument: Codable, Equatable, Identifiable {
    static let formatVersion = 1

    var id: UUID
    var formatVersion: Int
    var score: LickScore
    var caretTick: Int
    var selectedEventID: UUID?
    var createdAt: Date
    var updatedAt: Date

    init(id: UUID = UUID(),
         title: String = "Untitled Lick",
         composer: String = "User Lick",
         keyName: String = "C",
         tempo: Int = 120,
         score: LickScore? = nil,
         caretTick: Int = 0,
         selectedEventID: UUID? = nil,
         createdAt: Date? = nil,
         updatedAt: Date? = nil) {
        let now = LickEditorDocument.roundedDate()
        self.id = id
        self.formatVersion = LickEditorDocument.formatVersion
        self.createdAt = createdAt.map(LickEditorDocument.roundedDate) ?? now
        self.updatedAt = updatedAt.map(LickEditorDocument.roundedDate) ?? now
        self.score = score ?? LickScore(
            title: title,
            composer: composer,
            keyName: keyName,
            tempo: tempo,
            measures: [LickMeasure(startTick: 0)]
        )
        self.caretTick = caretTick
        self.selectedEventID = selectedEventID
    }

    var title: String {
        get { score.title }
        set { score.title = newValue }
    }

    var composer: String {
        get { score.composer }
        set { score.composer = newValue }
    }

    var keyName: String {
        get { score.keyName }
        set { score.keyName = newValue }
    }

    var tempo: Int {
        get { score.tempo }
        set { score.tempo = newValue }
    }

    var instrument: String {
        get { score.instrument }
        set { score.instrument = newValue }
    }

    var measureCount: Int {
        score.measures.count
    }

    var totalTicks: Int {
        measureCount * LickScore.ticksPer44Measure
    }

    /// 草稿 JSON 使用带毫秒的 ISO8601；统一截到毫秒，避免 Date 纳秒造成无意义往返差异。
    nonisolated static func roundedDate(_ date: Date = Date()) -> Date {
        let milliseconds = (date.timeIntervalSince1970 * 1000.0).rounded()
        return Date(timeIntervalSince1970: milliseconds / 1000.0)
    }
}
