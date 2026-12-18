//
//  ChordChartFormatter.swift
//  RealimPro
//
//  C1（iReal 风格静态和弦谱）纯格式化层。
//  - 仅 import Foundation，不依赖 SwiftUI / JazzSong / PadRootView，可直接用 swiftc 进离线 harness。
//  - 职责：NC 归一、slash-aware 展示转调、爵士和弦字形美化、时值权重、拍值单位、列数 clamp、图表模型构建。
//  - 红线：本文件的转调只用于“和弦谱展示”。共享的 PadRootView/PhoneRootView.transposeChord
//    不转 slash bass 的同源缺陷（TD-45-1）不在本批修改，生成/导出链路不受影响。
//

import Foundation

// MARK: - 谱式状态（C1：默认五线谱，不持久化；切歌/生成/Trading 复位）

enum ChordScoreMode: String, Equatable {
    case notation       // 五线谱（VexFlow）
    case chordChart     // iReal 风格静态和弦谱
}

// MARK: - 图表展示模型（值类型，便于 harness 断言）

struct ChordChartChord: Equatable {
    /// 当前调下的和弦 token：已移调、但尚未做字形美化（排查用）。
    let raw: String
    /// 最终显示文本（displayName 美化后）。
    let display: String
    /// 相对时值权重（同小节内为比例值；NC 占权重，空串占位不生成该模型）。
    let weight: Double
    /// 是否为 NC（No Chord）事件。
    let isNC: Bool
}

struct ChordChartMeasure: Equatable, Identifiable {
    /// 原始小节索引（C1 保留所有小节框，不过滤小节，故与 sectionMarkers/durations 索引对齐）。
    let id: Int
    let chords: [ChordChartChord]
    /// 段落标记（如 A/B）；无则 nil。
    let sectionLabel: String?
    /// 整小节无可见和弦（空串占位/弱起）时为 true；仍保留小节框。
    let isEmptyOrPickup: Bool
}

struct ChordChartSong: Equatable {
    let title: String
    let composer: String
    let style: String
    let tempo: Int?
    /// 展示调（转调后的 selectedKey）；C1 不做“大调/小调”文字推导。
    let keyName: String
    let timeSignature: String
    let measures: [ChordChartMeasure]
}

// MARK: - Formatter

enum ChordChartFormatter {

    // 12 音名表（与 PadRootView.transposeRoot 同一套拼写规则；C1 自带以保证单文件可测）。
    static let sharpNames = ["C", "C#", "D", "D#", "E", "F", "F#", "G", "G#", "A", "A#", "B"]
    static let flatNames  = ["C", "Db", "D", "Eb", "E", "F", "Gb", "G", "Ab", "A", "Bb", "B"]

    static let pitchClass: [String: Int] = [
        "C": 0, "C#": 1, "Db": 1,
        "D": 2, "D#": 3, "Eb": 3,
        "E": 4,
        "F": 5, "F#": 6, "Gb": 6,
        "G": 7, "G#": 8, "Ab": 8,
        "A": 9, "A#": 10, "Bb": 10,
        "B": 11
    ]

    // MARK: NC

    /// 归一化 NC：只保留字母后 == "NC"（兼容 `NC`、`N.C.`、`N C`、`n.c.`）。
    static func normalizedNC(_ raw: String) -> String? {
        let letters = raw.uppercased().filter { $0.isLetter }
        return letters == "NC" ? "N.C." : nil
    }

    static func isNoChord(_ raw: String) -> Bool {
        normalizedNC(raw) != nil
    }

    // MARK: 拆分

    /// 按“第一个 `/`”拆为和弦主体与 bass；bass 为空返回 nil。
    static func splitSlash(_ token: String) -> (body: String, bass: String?) {
        guard let slash = token.firstIndex(of: "/") else {
            return (token, nil)
        }
        let body = String(token[..<slash])
        let bass = String(token[token.index(after: slash)...])
            .trimmingCharacters(in: .whitespaces)
        return (body, bass.isEmpty ? nil : bass)
    }

    /// 拆开头音名（A–G + 可选 #/b）与后缀；无法识别根音返回 nil。
    static func splitRootSuffix(_ s: String) -> (root: String, suffix: String)? {
        let t = s.trimmingCharacters(in: .whitespaces)
        guard let first = t.first, "ABCDEFG".contains(first) else { return nil }
        var end = t.index(after: t.startIndex)
        if t.count > 1 {
            let second = t[end]
            // 同时识别 ASCII（移调前/原始 token 的 #/b）与美化后的 Unicode（♯/♭），
            // 以便视图层对“已美化”字符串按 根音 / 性质后缀 分段做字号排版。
            if second == "#" || second == "b" || second == "♯" || second == "♭" {
                end = t.index(end, offsetBy: 1)
            }
        }
        return (String(t[..<end]), String(t[end...]))
    }

    // MARK: C4a 展示分段（根音变音号上标；视图渲染与文本度量共用同一分段）

    /// 和弦串的最小排版段。role 决定字号/字重/baseline；后缀内部的 `#/b` 不单独成段。
    struct DisplayRun: Equatable {
        enum Role: String, Equatable {
            case rootLetter       // 根音字母 A–G
            case rootAccidental   // 根音变音号 #/b/♯/♭（仅根音段末尾）
            case quality          // 性质后缀（含 ♯11/♭9/ø7 等，整体同字号）
            case slash            // slash 分隔符 `/`
            case bassLetter       // slash bass 字母
            case bassAccidental   // bass 根音变音号
            case bassQuality      // bass 自带后缀（少见，按 bass 字号渲染）
            case plain            // NC / 无法拆分 / 空 body 兜底整串
        }
        let text: String
        let role: Role
    }

    /// 把“已美化”的展示串拆成排版段。
    /// - 先按第一个 `/` 拆 body/bass，再分别拆根音与后缀；
    /// - 仅根音（与 bass 根音）末尾的单个变音号会成为 accidental 段；
    ///   后缀中的 `#11`、`b9`、`m7b5` 等留在 quality/bassQuality 整段，不被上标化。
    static func displayRuns(_ display: String) -> [DisplayRun] {
        let (body, bassOpt) = splitSlash(display)
        var runs: [DisplayRun] = []
        appendBodyRuns(body, into: &runs)
        if let bass = bassOpt {
            runs.append(DisplayRun(text: "/", role: .slash))
            appendBassRuns(bass, into: &runs)
        }
        return runs
    }

    private static func appendBodyRuns(_ body: String, into runs: inout [DisplayRun]) {
        guard !body.isEmpty else { return }
        guard let parts = splitRootSuffix(body) else {
            // NC / 无法识别根音：整串按 plain（视图用根字号），不强行拆变音号。
            runs.append(DisplayRun(text: body, role: .plain))
            return
        }
        let root = splitRootAccidental(parts.root)
        runs.append(DisplayRun(text: root.letter, role: .rootLetter))
        if let accidental = root.accidental {
            runs.append(DisplayRun(text: accidental, role: .rootAccidental))
        }
        if !parts.suffix.isEmpty {
            runs.append(DisplayRun(text: parts.suffix, role: .quality))
        }
    }

    private static func appendBassRuns(_ bass: String, into runs: inout [DisplayRun]) {
        guard !bass.isEmpty else { return }
        guard let parts = splitRootSuffix(bass) else {
            runs.append(DisplayRun(text: bass, role: .plain))
            return
        }
        let root = splitRootAccidental(parts.root)
        runs.append(DisplayRun(text: root.letter, role: .bassLetter))
        if let accidental = root.accidental {
            runs.append(DisplayRun(text: accidental, role: .bassAccidental))
        }
        if !parts.suffix.isEmpty {
            runs.append(DisplayRun(text: parts.suffix, role: .bassQuality))
        }
    }

    /// 把 `splitRootSuffix` 得到的“根音段”（如 `C#`、`Eb`、`F♯`）拆成字母与末尾变音号。
    /// 仅当去掉末尾 `#/b/♯/♭` 后首字符为 A–G 时成立；否则原样返回、accidental=nil。
    /// 注意：后缀（`#11`/`b9`）不经过本函数，避免误伤延伸音变化号。
    static func splitRootAccidental(_ root: String) -> (letter: String, accidental: String?) {
        let t = root.trimmingCharacters(in: .whitespaces)
        guard t.count >= 2, let last = t.last,
              last == "#" || last == "b" || last == "♯" || last == "♭" else {
            return (t, nil)
        }
        let letter = String(t.dropLast())
        guard let first = letter.first, "ABCDEFG".contains(first) else {
            return (t, nil)
        }
        return (letter, String(last))
    }

    // MARK: 展示层 slash-aware 转调（TD-45-1 仅在展示侧绕开）

    static func transposeRootName(_ root: String, by semitones: Int, preferSharps: Bool) -> String? {
        guard let pc = pitchClass[root] else { return nil }
        let delta = ((semitones % 12) + 12) % 12
        let newPC = (pc + delta) % 12
        return preferSharps ? sharpNames[newPC] : flatNames[newPC]
    }

    /// 仅用于和弦谱展示的转调：主体根音与 `/` 后 bass 同步移动，后缀原样保留。
    /// - 空串 / NC / 无法识别 / 异常多 slash：安全返回原文，不丢数字与后缀。
    /// - `semitones == 0`（同调）直接返回原 token，保留原始等音拼写（避免 Bb 被重写成 A#）。
    static func transposeToken(_ raw: String, semitones: Int, preferSharps: Bool) -> String {
        let t = raw.trimmingCharacters(in: .whitespaces)
        if t.isEmpty { return raw }
        if isNoChord(t) { return t }
        guard semitones != 0 else { return t }

        let (body, bassOpt) = splitSlash(t)

        // 异常多 slash（bass 段仍含 `/`）：不猜测结构，整串原样。
        if let bass = bassOpt, bass.contains("/") { return t }

        guard let bodyParts = splitRootSuffix(body),
              let newBodyRoot = transposeRootName(bodyParts.root, by: semitones, preferSharps: preferSharps)
        else {
            return t
        }

        var result = newBodyRoot + bodyParts.suffix

        if let bass = bassOpt {
            if let bassParts = splitRootSuffix(bass),
               let newBassRoot = transposeRootName(bassParts.root, by: semitones, preferSharps: preferSharps) {
                result += "/" + newBassRoot + bassParts.suffix
            } else {
                // bass 无法识别为音名：保留原 bass 文本，不丢 `/`。
                result += "/" + bass
            }
        }
        return result
    }

    // MARK: 字形美化（先移调、后美化；禁止先美化再拆 slash）

    /// 把移调后的 token 转成 iReal 风格显示符号。未知后缀保守保留，不删数字。
    static func displayName(_ raw: String) -> String {
        let t = raw.trimmingCharacters(in: .whitespaces)
        if t.isEmpty { return "" }
        if let nc = normalizedNC(t) { return nc }

        let (body, bassOpt) = splitSlash(t)
        let displayBody = beautifyBody(body)
        if let bass = bassOpt {
            return displayBody + "/" + beautifyBass(bass)
        }
        return displayBody
    }

    private static func beautifyRoot(_ root: String) -> String {
        root
            .replacingOccurrences(of: "#", with: "♯")
            .replacingOccurrences(of: "b", with: "♭")
    }

    private static func regexReplace(_ pattern: String, _ template: String, in s: String) -> String {
        guard let re = try? NSRegularExpression(pattern: pattern) else { return s }
        let range = NSRange(s.startIndex..., in: s)
        return re.stringByReplacingMatches(in: s, options: [], range: range, withTemplate: template)
    }

    private static func beautifySuffix(_ suffix: String) -> String {
        var s = suffix

        // 顺序敏感：长/特殊族先命中，避免被小和弦或全局升降号规则误伤。

        // 所有性质规则都锚定后缀开头（根音已在外部拆出），且长/特殊族优先。

        // 1) 半减：m7b5 / m7-5 -> ø7（先于 minor 与变化音规则；ø 记号本身吸收 b5 的“5”）。
        s = regexReplace(#"^m7b5"#, "ø7", in: s)
        s = regexReplace(#"^m7-5"#, "ø7", in: s)

        // 2) 小大七：mMaj7 / mM7 / minMaj7（含 9/11/13）-> -Δn。
        //    必须精确区分普通大七 maj7（首字母 m 后是 a，而非大写 M），故先于 maj 规则。
        s = regexReplace(#"(?i)^minmaj(7|9|11|13)?"#, "-Δ$1", in: s)
        s = regexReplace(#"^mM(?:aj)?(7|9|11|13)?"#, "-Δ$1", in: s)

        // 3) 减：dim7 -> o7，dim -> o。
        s = regexReplace(#"(?i)^dim7"#, "o7", in: s)
        s = regexReplace(#"(?i)^dim"#, "o", in: s)

        // 4) 大七/大系：maj7/maj（任意大小写）-> Δ；大写 M 系（M7、M7#11）-> Δ。
        //    mM 已在第 2 步消费，不会落到这里。
        s = regexReplace(#"(?i)^maj(7|9|11|13)?"#, "Δ$1", in: s)
        s = regexReplace(#"^M(7|9|11|13)?"#, "Δ$1", in: s)

        // 5) 小和弦前缀 m/min/mi，且后接数字或结尾（m7/m6/m9/m11/m13/裸 m）-> -。
        //    走到这里时 maj/mM/dim/m7b5 均已被消费；m+ 等非数字延伸不匹配，按未知结构原样保留。
        s = regexReplace(#"^(?:min|mi|m)(?=[0-9]|$)"#, "-", in: s)

        // 6) 变化音：音程位的 b（后接数字，如 b9/b5/b13）-> ♭；后缀中的 #（#9/#11/#5）-> ♯。
        //    根音已在外部拆出，故此处不会误改音名；maj 等字母词也不含数字前 b。
        s = regexReplace(#"b(?=[0-9])"#, "♭", in: s)
        s = s.replacingOccurrences(of: "#", with: "♯")

        return s
    }

    private static func beautifyBody(_ body: String) -> String {
        guard let parts = splitRootSuffix(body) else {
            // 根音无法识别：仅做保守的升降号美化后返回。
            return body
                .replacingOccurrences(of: "#", with: "♯")
                .replacingOccurrences(of: "b", with: "♭")
        }
        return beautifyRoot(parts.root) + beautifySuffix(parts.suffix)
    }

    private static func beautifyBass(_ bass: String) -> String {
        guard let parts = splitRootSuffix(bass) else {
            return bass
                .replacingOccurrences(of: "#", with: "♯")
                .replacingOccurrences(of: "b", with: "♭")
        }
        // slash bass 一般是纯音名；若带后缀，后缀只做升降号美化，不做 minor 替换。
        let suffix = parts.suffix
            .replacingOccurrences(of: "#", with: "♯")
            .replacingOccurrences(of: "b(?=[0-9])", with: "♭", options: .regularExpression)
        return beautifyRoot(parts.root) + suffix
    }

    // MARK: 拍值 / 权重

    /// 整小节四分拍时值：`4.0 * numerator / denominator`；非法回退 4.0（6/8 -> 3.0）。
    static func wholeMeasureBeats(timeSignature: String) -> Double {
        let parts = timeSignature.split(separator: "/")
        guard parts.count == 2,
              let n = Double(parts[0]), let d = Double(parts[1]),
              n > 0, d > 0 else {
            return 4.0
        }
        return 4.0 * n / d
    }

    /// 按原始索引对齐 duration，再过滤空串占位，得到“可见和弦”的权重序列。
    /// - duration 数组数量必须与原始和弦数一致，且每个可见项值有限且 > 0，否则整小节按可见数均分。
    /// - NC 非空，属于可见项并占权重；空串占位不输出、不占显示宽度，但保留其原始索引用于对齐。
    static func visibleWeights(rawChords: [String], durations: [Double]?) -> [Double] {
        let visibleIndices = rawChords.indices.filter {
            !rawChords[$0].trimmingCharacters(in: .whitespaces).isEmpty
        }
        let k = visibleIndices.count
        if k == 0 { return [] }

        if let ds = durations, ds.count == rawChords.count {
            let candidate = visibleIndices.map { ds[$0] }
            if candidate.allSatisfy({ $0.isFinite && $0 > 0 }) {
                return candidate
            }
        }
        return Array(repeating: 1.0 / Double(k), count: k)
    }

    // MARK: 列数自适应

    /// 根据可用宽度计算列数，clamp 到 `1...maxColumns`；宽度非法时回退 4。
    static func columnCount(containerWidth width: Double,
                            minCellWidth: Double = 176,
                            maxColumns: Int = 5) -> Int {
        guard width > 0, minCellWidth > 0, maxColumns >= 1 else { return 4 }
        let floored = Int((width / minCellWidth).rounded(.down))
        return max(1, min(maxColumns, floored))
    }

    // MARK: 小节纵线

    /// 小节右侧纵线类型。
    enum TrailingBarline: Equatable {
        case single        // 普通小节边界（视觉换行处同样收口）
        case sectionDouble // 段落结束双纵线（下一小节是 A/B/C… 段落起点）
        case finalThick    // 全曲终止线（细 + 粗）
    }

    /// 计算第 `index` 小节右侧应绘制的纵线。
    /// - 全曲最后一小节：终止线，优先级最高（即使越界 index 恰好落在段落集合上）。
    /// - 下一小节为段落起点（`sectionStartIndices` 含 `index+1`）：段落双纵线。
    /// - 其余：单纵线。网格换行由视图列数决定，行末小节也走 `.single` 收口。
    static func trailingBarline(index: Int,
                                measureCount: Int,
                                sectionStartIndices: Set<Int>) -> TrailingBarline {
        if index == measureCount - 1 { return .finalThick }
        if sectionStartIndices.contains(index + 1) { return .sectionDouble }
        return .single
    }

    // MARK: 模型构建

    /// 从原始歌曲标量字段构建图表模型。元数据（段落/时值/拍号）全部取自原 `selectedSong`，
    /// 不经过会丢 `sectionMarkers` 的 `transposeSong`。
    static func makeSong(title: String,
                         composer: String,
                         style: String,
                         tempo: Int?,
                         keyName: String,
                         timeSignature: String,
                         measures: [[String]],
                         measureDurations: [[Double]],
                         sectionMarkers: [Int: String],
                         transposeSemitones: Int,
                         preferSharps: Bool) -> ChordChartSong {

        let chartMeasures: [ChordChartMeasure] = measures.enumerated().map { index, rawRow in
            let durations: [Double]? = index < measureDurations.count ? measureDurations[index] : nil

            // 先移调（空串/NC 安全保留），再计算可见性与权重。
            let tokens = rawRow.map {
                transposeToken($0, semitones: transposeSemitones, preferSharps: preferSharps)
            }
            let weights = visibleWeights(rawChords: tokens, durations: durations)

            var chords: [ChordChartChord] = []
            var weightIndex = 0
            for token in tokens {
                if token.trimmingCharacters(in: .whitespaces).isEmpty { continue }
                let weight = weightIndex < weights.count ? weights[weightIndex] : 1.0
                weightIndex += 1
                chords.append(
                    ChordChartChord(
                        raw: token,
                        display: displayName(token),
                        weight: weight,
                        isNC: isNoChord(token)
                    )
                )
            }

            let labelRaw = sectionMarkers[index]?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            let label = labelRaw.isEmpty ? nil : sectionMarkers[index]

            return ChordChartMeasure(
                id: index,
                chords: chords,
                sectionLabel: label,
                isEmptyOrPickup: chords.isEmpty
            )
        }

        return ChordChartSong(
            title: title,
            composer: composer,
            style: style,
            tempo: tempo,
            keyName: keyName,
            timeSignature: timeSignature,
            measures: chartMeasures
        )
    }
}
