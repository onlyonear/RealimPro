import Foundation

/// Lick 录入器使用的时值模型。
///
/// 内部分辨率与现有 `SheetMusicView.labelNoteSlots` / `MusicXMLQuantizer` 对齐：
/// 四分音符 = 120 tick，4/4 小节 = 480 tick。
///
/// - Important: L0/P1 不允许静默四舍五入。凡是当前导入/量化链不能精确表示的时值，
///   都必须在生成 MusicXML 前抛错，而不是输出近似 `<duration>`。
struct LickDuration: Codable, Equatable {
    enum Base: String, Codable, CaseIterable {
        case whole
        case half
        case quarter
        case eighth
        case sixteenth
        case thirtySecond

        var musicXMLType: String {
            switch self {
            case .whole: return "whole"
            case .half: return "half"
            case .quarter: return "quarter"
            case .eighth: return "eighth"
            case .sixteenth: return "16th"
            case .thirtySecond: return "32nd"
            }
        }

        /// PPQ=120 下的普通时值。
        var baseTicks: Int {
            switch self {
            case .whole: return 480
            case .half: return 240
            case .quarter: return 120
            case .eighth: return 60
            case .sixteenth: return 30
            case .thirtySecond: return 15
            }
        }
    }

    enum Tuplet: String, Codable {
        case none
        case triplet
        case quintuplet
    }

    var base: Base
    var dots: Int
    var tuplet: Tuplet

    init(base: Base, dots: Int = 0, tuplet: Tuplet = .none) {
        self.base = base
        self.dots = dots
        self.tuplet = tuplet
    }

    /// L0/P1 明确开放的时值策略。
    ///
    /// 现有 Quantizer 槽位表只稳定支持：
    /// `480/360/240/180/120/90/60/45/30/15` 与三连音 `160/80/40/20`。
    /// 因此这里禁用双附点、附点 32 分、附点连音和 32 分三连音。
    func validateSupportedP1() throws {
        if dots < 0 || dots > 2 {
            throw LickContractError.invalidDuration("dots=\(dots)")
        }
        if dots >= 2 {
            throw LickContractError.unsupportedDuration("P1 不支持双附点：\(description)")
        }
        if dots == 1 && base == .thirtySecond {
            throw LickContractError.unsupportedDuration("P1 不支持附点 32 分音符：\(description)")
        }
        if dots > 0 && tuplet != .none {
            throw LickContractError.unsupportedDuration("P1 不支持附点连音组合：\(description)")
        }
        if tuplet != .none && base == .thirtySecond {
            throw LickContractError.unsupportedDuration("P1 不支持 32 分连音：\(description)")
        }
        if tuplet == .quintuplet && (base == .whole || base == .half) {
            throw LickContractError.unsupportedDuration("P1 不支持整/二分五连音：\(description)")
        }
        _ = try exactTicks(ppq: LickScore.ticksPerQuarter)
    }

    /// 返回精确 tick；若产生分数则抛错。
    func ticks(ppq: Int = LickScore.ticksPerQuarter) throws -> Int {
        try validateSupportedP1()
        return try exactTicks(ppq: ppq)
    }

    private func exactTicks(ppq: Int) throws -> Int {
        let scale = ppq / LickScore.ticksPerQuarter
        let baseTicks = base.baseTicks * scale

        // 附点：单附点 ×3/2；双附点 ×7/4。
        var numerator = baseTicks
        var denominator = 1
        switch dots {
        case 0:
            break
        case 1:
            numerator *= 3
            denominator *= 2
        case 2:
            numerator *= 7
            denominator *= 4
        default:
            throw LickContractError.invalidDuration("dots=\(dots)")
        }

        // 三连音：3 个音占原来 2 个音的时间，即每个 ×2/3。
        // 五连音：5 个音占原来 4 个音的时间，即每个 ×4/5。
        switch tuplet {
        case .none:
            break
        case .triplet:
            numerator *= 2
            denominator *= 3
        case .quintuplet:
            numerator *= 4
            denominator *= 5
        }

        guard numerator % denominator == 0 else {
            throw LickContractError.fractionalDuration(
                base: base.rawValue,
                dots: dots,
                tuplet: tuplet.rawValue,
                numerator: numerator,
                denominator: denominator
            )
        }
        return numerator / denominator
    }

    var musicXMLTimeModification: (actualNotes: Int, normalNotes: Int)? {
        switch tuplet {
        case .none:
            return nil
        case .triplet:
            return (3, 2)
        case .quintuplet:
            return (5, 4)
        }
    }

    var description: String {
        let dotText = String(repeating: ".", count: dots)
        let tupletText: String
        switch tuplet {
        case .none: tupletText = ""
        case .triplet: tupletText = "(triplet)"
        case .quintuplet: tupletText = "(quintuplet)"
        }
        return "\(base.rawValue)\(dotText)\(tupletText)"
    }
}
