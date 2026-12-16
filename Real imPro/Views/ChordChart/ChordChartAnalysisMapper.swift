//
//  ChordChartAnalysisMapper.swift
//  RealimPro
//
//  C1b：iReal 风和弦谱叠加 Roadmap 分析（Chord Degrees / Key Sections）的纯映射层。
//  - 仅 import Foundation；不依赖 SwiftUI / PostProcessorFull / JazzHarmonicModels。
//  - 输入 C1 展示模型 + 既有分析结果，输出按“原始 chord 下标”对齐的旁路 overlay。
//  - 安全口径（C1b v1.1，外审 P1）：小节内必须同时通过“数量门”和“和弦身份门”才贴标签；
//    数量相等但身份不一致（分析侧过滤/截断/按拍重排导致的跨小节巧合）时整小节降级，
//    绝不按顺序硬贴。slash 只比较 '/' 前主体，规避 TD-45-1 的 bass 移调缺陷。
//  - 不修改分析算法、不建立全局拍轴（彻底映射归 TD-45-3 / C2）。
//

import Foundation

enum ChordChartAnalysisMapper {

    // MARK: - 输出模型

    struct DegreeTag: Equatable {
        let label: String
        let colorHex: String
    }

    struct KeySectionTag: Equatable {
        let tonalPC: Int
        /// 段首调性文案（仅该和弦为 span 起点时非 nil），如 "C Major" / "Eb Dom"。
        let spanText: String?
        /// 砖起点文案（仅 isBrickStart && isBrick && brickName 非空时非 nil）。
        let brickText: String?
    }

    /// 降级原因；nil 表示该小节该模式通过校验、已贴标签（或本就无分析上下文）。
    enum MismatchReason: String, Equatable {
        /// 数量门未过：可分析和弦数与分析标签数不一致（截断/过滤/拍重排/KS label 被跳过）。
        case countMismatch
        /// 数量相等但身份序列不一致：疑似相邻小节重排后的跨小节错配。
        case identityMismatch
    }

    struct MeasureOverlay: Equatable {
        /// 与 ChordChartMeasure.chords 等长；NC/无标签/降级位为 nil。
        var degrees: [DegreeTag?] = []
        /// 与 chords 等长；Key Sections 模式使用。
        var keySections: [KeySectionTag?] = []
        var degreeMismatch: MismatchReason?
        var keySectionMismatch: MismatchReason?
    }

    /// 全曲降级计数，供离线 harness 断言与真机降级比例统计（本批不做 UI 面板）。
    struct Report: Equatable {
        var degreeCountMismatch = 0
        var degreeIdentityMismatch = 0
        var ksCountMismatch = 0
        var ksIdentityMismatch = 0
        var degreeMismatchMeasures: [Int] = []
        var ksMismatchMeasures: [Int] = []

        var totalDegreeMismatch: Int { degreeCountMismatch + degreeIdentityMismatch }
        var totalKSMismatch: Int { ksCountMismatch + ksIdentityMismatch }
    }

    struct Result: Equatable {
        /// key = ChordChartMeasure.id（原始小节索引）。
        var overlays: [Int: MeasureOverlay]
        var report: Report
    }

    // MARK: - Key Sections 展示文案（与 SheetMusicView JS 同口径）

    /// 固定降号拼写的 12 音名表（不随 selectedKey 变化）。
    static let ksPCNames = ["C", "C#", "D", "Eb", "E", "F", "F#", "G", "Ab", "A", "Bb", "B"]

    static func ksModeWord(_ mode: String) -> String {
        mode == "Dominant" ? "Dom" : mode
    }

    static func ksSpanText(pc: Int, mode: String) -> String {
        let idx = ((pc % 12) + 12) % 12
        return ksPCNames[idx] + " " + ksModeWord(mode)
    }

    // MARK: - 和弦身份签名（v1.1 P1）

    struct Identity: Equatable {
        /// 根音 pitch class；无法解析根音时为 nil，退化为 fallback 文本比较。
        let rootPC: Int?
        /// 归一化后的性质后缀（保留大小写与数字，仅统一升降号字符）。
        let suffix: String
        /// 根音无法解析时使用的归一化整体文本。
        let fallback: String
    }

    /// 计算一个和弦 token 的展示身份。
    /// - 先 trim；slash 只取第一个 '/' 前的 body（bass 不参与，TD-45-1）；
    /// - 美化 Unicode 升降号归一为 ASCII；根音映射为 PC（等音 Db/C# 相同）。
    static func identity(_ token: String) -> Identity {
        let trimmed = token.trimmingCharacters(in: .whitespacesAndNewlines)
        let body = ChordChartFormatter.splitSlash(trimmed).body
            .replacingOccurrences(of: "♯", with: "#")
            .replacingOccurrences(of: "♭", with: "b")
            .trimmingCharacters(in: .whitespaces)

        if let parts = ChordChartFormatter.splitRootSuffix(body),
           let pc = ChordChartFormatter.pitchClass[parts.root] {
            let suffix = parts.suffix
                .replacingOccurrences(of: "♯", with: "#")
                .replacingOccurrences(of: "♭", with: "b")
            return Identity(rootPC: pc, suffix: suffix, fallback: body)
        }
        return Identity(rootPC: nil, suffix: "", fallback: body.lowercased())
    }

    /// 按顺序比较两组和弦名的身份序列（调用前应已各自过滤 NC 且数量相等）。
    static func identitiesMatch(_ lhs: [String], _ rhs: [String]) -> Bool {
        guard lhs.count == rhs.count else { return false }
        return zip(lhs, rhs).allSatisfy { a, b in
            let x = identity(a)
            let y = identity(b)
            if let px = x.rootPC, let py = y.rootPC {
                return px == py && x.suffix == y.suffix
            }
            return x.fallback == y.fallback
        }
    }

    // MARK: - 主映射

    /// - Parameters:
    ///   - song: C1 和弦谱模型（measure.id 为原始小节索引，chords 含 NC、不含空串占位）。
    ///   - pickupCount: `SongMeasureMap.leadingPickupCount(...)`，弱起前置小节数。
    ///   - beatsPerMeasureNumerator: 拍号分子（6/8 也取 6，与五线谱 JS 一致）。
    ///   - analysis: `currentAnalysis`（Chord Degrees）。
    ///   - keySections: `currentKeySections`（Key Sections）。
    static func overlays(
        song: ChordChartSong,
        pickupCount: Int,
        beatsPerMeasureNumerator: Int,
        analysis: AnalysisResult?,
        keySections: JavaRoadmapResult?
    ) -> Result {
        var overlays: [Int: MeasureOverlay] = [:]
        var report = Report()
        let pickup = max(0, pickupCount)

        for measure in song.measures {
            let contentIndex = measure.id - pickup

            // C1 侧可分析位置：NC 保留为 chord 模型但不参与配对；空串在 makeSong 已不建模。
            let positions = measure.chords.indices.filter { !measure.chords[$0].isNC }
            let chartNames = positions.map { measure.chords[$0].raw }

            var overlay = MeasureOverlay()
            overlay.degrees = Array(repeating: nil, count: measure.chords.count)
            overlay.keySections = Array(repeating: nil, count: measure.chords.count)

            // ---- Chord Degrees ----
            if let analysis,
               contentIndex >= 0,
               contentIndex < analysis.measures.count {
                let chordAnalyses = analysis.measures[contentIndex].chordAnalyses
                let analysisPositions = chordAnalyses.indices.filter {
                    !ChordChartFormatter.isNoChord(chordAnalyses[$0].chord)
                }
                let analysisNames = analysisPositions.map { chordAnalyses[$0].chord }

                if chartNames.count != analysisNames.count {
                    overlay.degreeMismatch = .countMismatch
                    report.degreeCountMismatch += 1
                    report.degreeMismatchMeasures.append(measure.id)
                } else if !identitiesMatch(chartNames, analysisNames) {
                    overlay.degreeMismatch = .identityMismatch
                    report.degreeIdentityMismatch += 1
                    report.degreeMismatchMeasures.append(measure.id)
                } else {
                    for (k, chordIndex) in positions.enumerated() {
                        let ca = chordAnalyses[analysisPositions[k]]
                        overlay.degrees[chordIndex] = DegreeTag(
                            label: ca.functionLabel,
                            colorHex: ca.colorHex
                        )
                    }
                }
            }

            // ---- Key Sections ----
            if let keySections,
               contentIndex >= 0,
               beatsPerMeasureNumerator > 0 {
                let bpm = Double(beatsPerMeasureNumerator)
                let labels = keySections.chordLabels
                    .filter {
                        Int(($0.startBeat / bpm).rounded(.down)) == contentIndex
                    }
                    .sorted { lhs, rhs in
                        if lhs.startBeat != rhs.startBeat { return lhs.startBeat < rhs.startBeat }
                        return lhs.chordIdx < rhs.chordIdx
                    }

                let labelPositions = labels.indices.filter {
                    !ChordChartFormatter.isNoChord(labels[$0].chordName)
                }
                let labelNames = labelPositions.map { labels[$0].chordName }

                if chartNames.count != labelNames.count {
                    overlay.keySectionMismatch = .countMismatch
                    report.ksCountMismatch += 1
                    report.ksMismatchMeasures.append(measure.id)
                } else if !identitiesMatch(chartNames, labelNames) {
                    overlay.keySectionMismatch = .identityMismatch
                    report.ksIdentityMismatch += 1
                    report.ksMismatchMeasures.append(measure.id)
                } else {
                    for (k, chordIndex) in positions.enumerated() {
                        let label = labels[labelPositions[k]]
                        // 段首调性名优先；其次砖名（同一辅助行单行展示）。
                        let spanText = label.isSpanStart
                            ? ksSpanText(pc: label.finalKey, mode: label.finalMode)
                            : nil
                        let brickText = (label.isBrickStart && label.isBrick && !label.brickName.isEmpty)
                            ? label.brickName
                            : nil
                        overlay.keySections[chordIndex] = KeySectionTag(
                            tonalPC: label.finalKey,
                            spanText: spanText,
                            brickText: brickText
                        )
                    }
                }
            }

            overlays[measure.id] = overlay
        }

        return Result(overlays: overlays, report: report)
    }
}
