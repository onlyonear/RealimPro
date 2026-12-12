import Foundation

/// “New Blank Lick” 向导收集的创建参数。
///
/// 第一版只暴露 Lick P1 契约已经稳定支持的字段；拍号、谱号和声部固定，
/// 弱起、移调乐器、风格与多谱表不在此结构中。
struct LickBlankLickSpec: Equatable {
    static let defaultTitle = "Untitled Lick"
    static let defaultComposer = "User Lick"
    static let defaultBars = 4
    static let barRange = 1...32
    static let tempoRange = 40...240
    /// 大调 12（黑键降号归一），五度圈升号圈在前、降号圈在后。
    static let majorChoices = ["C", "G", "D", "A", "E", "B", "F", "Bb", "Eb", "Ab", "Db", "Gb"]
    /// 小调 12，与大调按关系大调同序。
    static let minorChoices = ["Am", "Em", "Bm", "F#m", "C#m", "G#m", "Dm", "Gm", "Cm", "Fm", "Bbm", "Ebm"]
    static var allKeyChoices: [String] { majorChoices + minorChoices }

    var title: String = LickBlankLickSpec.defaultTitle
    var composer: String = LickBlankLickSpec.defaultComposer
    var bars: Int = LickBlankLickSpec.defaultBars
    var keyName: String = "C"
    var tempo: Int = 120
    var instrument: String = "piano"

    static var instrumentChoices: [String] {
        SoloInstrument.allCases.map(\.rawValue)
    }

    /// 去除首尾空白，并给空标题/作者提供与旧草稿一致的默认值。
    func normalized() -> LickBlankLickSpec {
        var copy = self
        let trimmedTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedComposer = composer.trimmingCharacters(in: .whitespacesAndNewlines)
        copy.title = trimmedTitle.isEmpty ? Self.defaultTitle : trimmedTitle
        copy.composer = trimmedComposer.isEmpty ? Self.defaultComposer : trimmedComposer
        return copy
    }

    var isValid: Bool {
        (try? validated()) != nil
    }

    /// 校验并返回规范化后的参数；不做静默 clamp，避免向导外调用方传入越界值时被改写。
    func validated() throws -> LickBlankLickSpec {
        let normalized = normalized()

        guard Self.barRange.contains(normalized.bars) else {
            throw LickBlankLickSpecError.invalidBarCount(normalized.bars)
        }
        guard Self.allKeyChoices.contains(normalized.keyName),
              LickScore.supportedKeyFifths[normalized.keyName] != nil else {
            throw LickBlankLickSpecError.unsupportedKey(normalized.keyName)
        }
        guard Self.tempoRange.contains(normalized.tempo) else {
            throw LickBlankLickSpecError.invalidTempo(normalized.tempo)
        }
        guard Self.instrumentChoices.contains(normalized.instrument) else {
            throw LickBlankLickSpecError.invalidInstrument(normalized.instrument)
        }
        return normalized
    }

    /// 创建 N 个空白 4/4 小节；光标位于第一小节起点，不预选事件。
    func makeDocument() throws -> LickEditorDocument {
        let spec = try validated()
        let measures = (0..<spec.bars).map { index in
            LickMeasure(startTick: index * LickScore.ticksPer44Measure)
        }
        let score = LickScore(
            title: spec.title,
            composer: spec.composer,
            keyName: spec.keyName,
            tempo: spec.tempo,
            measures: measures,
            instrument: spec.instrument
        )
        return LickEditorDocument(score: score)
    }
}

enum LickBlankLickSpecError: Error, Equatable, LocalizedError {
    case invalidBarCount(Int)
    case unsupportedKey(String)
    case invalidTempo(Int)
    case invalidInstrument(String)

    var errorDescription: String? {
        switch self {
        case .invalidBarCount(let count):
            return "Bars must be between \(LickBlankLickSpec.barRange.lowerBound) and \(LickBlankLickSpec.barRange.upperBound); received \(count)."
        case .unsupportedKey(let key):
            return "Unsupported key \(key); supported keys are the 12 major and 12 minor keys."
        case .invalidTempo(let tempo):
            return "Tempo must be between \(LickBlankLickSpec.tempoRange.lowerBound) and \(LickBlankLickSpec.tempoRange.upperBound); received \(tempo)."
        case .invalidInstrument(let value):
            return "Unsupported instrument \(value); choose one of the 7 built-in instruments."
        }
    }
}
