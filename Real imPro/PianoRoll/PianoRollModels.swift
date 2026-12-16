import Foundation

/// 卷帘轨道（鼓二期）。
enum PianoRollTrack: String, CaseIterable, Identifiable {
    case solo
    case piano
    case bass

    var id: String { rawValue }
    var title: String { rawValue.uppercased() }
}

/// 卷帘统一音符块（SOLO / PIANO / BASS）。
struct PianoRollNote: Identifiable, Equatable {
    let id: String                 // solo=原始 note-id；伴奏=合成稳定 id
    let track: PianoRollTrack
    let startSlot: Double         // 相对本次播放轴 0
    let durationSlots: Double
    let midi: Int                 // 0...127
    let velocity: Int
    let sourceMeasure: Int        // 送入播放数组的全局小节下标（诊断/小节归属）
}

/// 和弦标记条。
struct PianoRollChordMarker: Identifiable, Equatable {
    let id: String
    let label: String
    let startSlot: Double
    let durationSlots: Double
}

/// 一次播放的完整卷帘时间轴（整段镜像，可能含 Repeat 5X / worker 多遍）。
struct PianoRollTimeline: Equatable {
    let totalSlots: Int
    let slotsPerMeasure: Int
    let startIndex: Int
    let bpm: Double
    let measureCount: Int
    let notes: [PianoRollNote]
    let chords: [PianoRollChordMarker]
}

/// 播放器 backing 就绪后的只读快照。
/// 注意：刻意不声明 Equatable——CompanionNote / ChordSegment 未实现 Equatable，
/// 本批不为可视化去改动播放模型；新旧判断只用 token + startIndex。
struct PianoRollBackingSnapshot {
    let bass: [CompanionNote]
    let piano: [CompanionNote]
    let segments: [ChordSegment]
    let startIndex: Int
    let slotsPerMeasure: Int
    let bpm: Double
    let compSwing: Double?
    let melodySwing: Double?
    let token: UUID?
}
