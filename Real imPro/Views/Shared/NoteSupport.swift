import SwiftUI
import os

struct EnrichedNote {
    var midiPitch: Int
    var durationSlots: Int
    var isRest: Bool { midiPitch < 0 }
    var gracePitches: [Int]
    var isTieStart: Bool = false // 🌟 新增：网格量化后生成的延音线起点
    var isTieEnd: Bool = false   // 🌟 新增：网格量化后生成的延音线终点
    var terminalType: String? = nil  // 透传自 PhysicalNote，供符头分色
}

// MARK: - 🌟 网格量化与强拍切割引擎 (Grid Quantizer)
struct GridQuantizer {
    static let standardSlots = [480, 360, 240, 180, 120, 90, 60, 30]
    static let tupletSlots = [320, 160, 96, 80, 72, 48, 40, 24, 20, 10]  // 10 = 32分三连音 (15*2/3)

    // MARK: - 🐛 野值调试 (Wild Value Detection)
    // 合法时值 = 15 的倍数 OR 在 tupletSlots 中；其余均为"野值"
    #if DEBUG
    static let debugWildValues = true
    #else
    static let debugWildValues = false
    #endif

    static func _dbg_isLegalDuration(_ dur: Int) -> Bool {
        if dur <= 0 { return true } // 0/负值会被后续 removeAll 清理，不算野值
        if dur % 15 == 0 { return true }
        return tupletSlots.contains(dur)
    }

    /// 将原始时值映射到目标网格的对应时值（BGL 回退机制用）
    /// - Parameters:
    ///   - dur: 原始时值（slots）
    ///   - grid: 目标网格类型 ("triplet" / "quint" / "straight")
    /// - Returns: 映射后的时值
    private static func projectDuration(_ dur: Int, to grid: String) -> Int {
        switch grid {
        case "triplet":
            switch dur {
            case 15: return 20    // 32分 → 16分三连音
            case 24: return 20    // 16分五连音 → 16分三连音
            case 30: return 40    // 16分 → 8分三连音
            case 48: return 40    // 8分五连音 → 8分三连音
            case 60: return 40    // 8分 → 8分三连音
            case 72: return 80    // 附点8分五连音 → 4分三连音
            case 90: return 80    // 附点8分 → 4分三连音
            case 96: return 80    // 4分五连音 → 4分三连音
            default: return dur
            }
        case "quint":
            switch dur {
            case 15: return 24    // 32分 → 16分五连音
            case 20: return 24    // 16分三连音 → 16分五连音
            case 30: return 48    // 16分 → 8分五连音
            case 40: return 48    // 8分三连音 → 8分五连音
            case 60: return 48    // 8分 → 8分五连音
            case 80: return 96    // 4分三连音 → 4分五连音
            case 90: return 96    // 附点8分 → 4分五连音
            default: return dur
            }
        default: // straight
            switch dur {
            case 20: return 30    // 16分三连音 → 16分
            case 24: return 30    // 16分五连音 → 16分
            case 40: return 30    // 8分三连音 → 16分
            case 48: return 60    // 8分五连音 → 8分
            case 80: return 60    // 4分三连音 → 8分
            case 96: return 90    // 4分五连音 → 附点8分
            default: return dur
            }
        }
    }

    static func _dbg_checkWildValues(_ label: String, _ notes: [EnrichedNote]) {
        guard debugWildValues else { return }
        for (i, n) in notes.enumerated() {
            if !_dbg_isLegalDuration(n.durationSlots) {
                let prev = i > 0 ? "prev=\(notes[i-1].durationSlots)" : "prev=nil"
                let next = i < notes.count-1 ? "next=\(notes[i+1].durationSlots)" : "next=nil"
                dprint("🐛 [WILD] \(label) 音符[\(i)] pitch=\(n.midiPitch) dur=\(n.durationSlots) (\(prev), \(next))")
            }
        }
    }

    static func _dbg_checkWildValuesTuples(_ label: String, _ notes: [(pitch: Int, start: Int, end: Int, graces: [Int], origTieStart: Bool, origTieEnd: Bool, terminalType: String?)]) {
        guard debugWildValues else { return }
        for (i, n) in notes.enumerated() {
            let dur = n.end - n.start
            if !_dbg_isLegalDuration(dur) {
                let prev = i > 0 ? "prev=\(notes[i-1].end - notes[i-1].start)" : "prev=nil"
                let next = i < notes.count-1 ? "next=\(notes[i+1].end - notes[i+1].start)" : "next=nil"
                dprint("🐛 [WILD] \(label) 音符[\(i)] pitch=\(n.pitch) dur=\(dur) (\(prev), \(next))")
            }
        }
    }
    
    /// 量化后兜底：合并在强拍切割中被打散的相邻同音碎片
    static func mergeAdjacentEnriched(_ notes: [EnrichedNote]) -> [EnrichedNote] {
        guard notes.count > 1 else { return notes }
        var result: [EnrichedNote] = []
        for note in notes {
            guard let last = result.last,
                  last.midiPitch == note.midiPitch,
                  last.midiPitch >= 0 else {
                result.append(note); continue
            }

            if last.durationSlots == note.durationSlots {
                // 等长 → 合并
                let merged = EnrichedNote(
                    midiPitch:     last.midiPitch,
                    durationSlots: last.durationSlots + note.durationSlots,
                    gracePitches:  last.gracePitches + note.gracePitches,
                    isTieStart:    note.isTieStart,  // 取后音的（指向下一个音），前音→后音内部消化
                    isTieEnd:      last.isTieEnd,    // 取前音的（来自前一个音），后音←前音内部消化
                    terminalType:  note.terminalType ?? last.terminalType
                )
                result[result.count - 1] = merged
            } else {
                // 不等长 → 标记延音线
                result[result.count - 1].isTieStart = true
                var tiedNote = note
                tiedNote.isTieEnd = true
                result.append(tiedNote)
            }
        }
        return result
    }
    
    // MARK: - 跨拍附点音符拆分——确保乐谱规范性
    static func splitCrossBeatDots(_ notes: [EnrichedNote], beatSize: Int) -> [EnrichedNote] {
        var output: [EnrichedNote] = []
        var pos = 0
        
        for note in notes {
            let dur = note.durationSlots
            let offset = pos % beatSize
            let startsOnBeat = offset == 0
            let crossesBeat = offset + dur > beatSize
            let shouldSplit = !startsOnBeat && crossesBeat
            
            if !shouldSplit {
                output.append(note)
                pos += dur
                continue
            }
            
            let origStart = note.isTieStart
            let origEnd = note.isTieEnd
            let isRest = note.midiPitch < 0
            var remaining = dur
            var fragOffset = offset
            var fragments: [(dur: Int, tieStart: Bool, tieEnd: Bool)] = []
            
            while remaining > 0 {
                let chunk = beatSize - fragOffset
                if remaining <= chunk {
                    fragments.append((remaining, false, false))
                    remaining = 0
                } else {
                    fragments.append((chunk, false, false))
                    remaining -= chunk
                    fragOffset = 0
                }
            }
            
            let fst = 0, lst = fragments.count - 1
            fragments[fst].tieEnd   = isRest ? false : origEnd
            fragments[fst].tieStart = isRest ? false : true
            fragments[lst].tieEnd   = isRest ? false : true
            fragments[lst].tieStart = isRest ? false : origStart
            if lst > 1 {
                for i in 1..<lst {
                    fragments[i].tieEnd   = isRest ? false : true
                    fragments[i].tieStart = isRest ? false : true
                }
            }
            
            for (i, f) in fragments.enumerated() {
                output.append(EnrichedNote(
                    midiPitch: note.midiPitch,
                    durationSlots: f.dur,
                    gracePitches: i == 0 ? note.gracePitches : [],
                    isTieStart: f.tieStart,
                    isTieEnd: f.tieEnd,
                    terminalType: note.terminalType
                ))
            }
            
            pos += dur
        }
        
        return output
    }

    // ============================================================
    // ⚠️ 调试探针：TIE BUG 追踪（保留备用）
    // 作用：检测到跨小节 tie 异常时，打印详细的步骤日志，方便调试
    // 状态：正常情况下完全不执行，不影响性能
    // 触发条件：hasPendingTie=true 且 第一个音符是休止符（极低概率 < 5%）
    // 注意：这是调试用的临时代码，不是业务逻辑
    // ============================================================
    static func quantize(notes: [EnrichedNote], profile: MetreProfile, hasPendingTie: Bool = false,
                         isFaithful: Bool = false) -> [EnrichedNote] {
        // hasPendingTie：调试用，标记上一小节是否有未完成的跨小节 tie，用于触发调试日志
        let debugMode = hasPendingTie && (notes.first?.isRest ?? false)
        if debugMode {
            #if DEBUG
            dprint("⚠️ [TIE BUG 追踪] 小节 ?? - 步骤 0：原始输入")
            #endif
            for (ni, nn) in notes.enumerated() {
                #if DEBUG
                dprint("  音符 \(ni): pitch=\(nn.midiPitch), dur=\(nn.durationSlots), isTieStart=\(nn.isTieStart), isTieEnd=\(nn.isTieEnd)")
                #endif
            }
        }
        var snappedNotes: [(pitch: Int, start: Int, end: Int, graces: [Int], origTieStart: Bool, origTieEnd: Bool, terminalType: String?)] = []
        var currentAbs = 0
        
        // 1. 绝对时间轴映射与 30 网格铁腕吸附
        for note in notes {
            let rawStart = currentAbs
            let rawEnd = currentAbs + note.durationSlots
            currentAbs = rawEnd
            
            // Faithful：保持原始绝对位置不吸附（输入已在正确 slot，野值交强拍切割无损处理）
            let isTuplet = isFaithful || tupletSlots.contains(note.durationSlots)
            
            let grid = 15
            let snapStart = isTuplet ? rawStart : Int(round(Double(rawStart) / Double(grid))) * grid
            var snapEnd = isTuplet ? rawEnd : Int(round(Double(rawEnd) / Double(grid))) * grid
            
            if !isTuplet && snapEnd <= snapStart { snapEnd = snapStart + grid }
            
            let finalStart = max(0, min(profile.slotsPerMeasure, snapStart))
            let finalEnd = max(0, min(profile.slotsPerMeasure, snapEnd))
            
            if finalEnd > finalStart {
                snappedNotes.append((note.midiPitch, finalStart, finalEnd, note.gracePitches, note.isTieStart, note.isTieEnd, note.terminalType))
            }
        }
        // 调试：步骤 1 - 30 网格吸附后
        if debugMode {
            #if DEBUG
            dprint("⚠️ [TIE BUG 追踪] 小节 ?? - 步骤 1：30 网格吸附后")
            #endif
            for (si, sn) in snappedNotes.enumerated() {
                #if DEBUG
                dprint("  音符 \(si): pitch=\(sn.pitch), dur=\(sn.end - sn.start), isTieStart=\(sn.origTieStart), isTieEnd=\(sn.origTieEnd)")
                #endif
            }
        }
        // 🐛 D1: 15-grid 吸附后野值检测
        _dbg_checkWildValuesTuples("D1_15grid_snap", snappedNotes)
        
        // 2. 🌟 终极改良：缝隙吸收 (Gap Absorption)
        var filledNotes: [(pitch: Int, start: Int, end: Int, graces: [Int], origTieStart: Bool, origTieEnd: Bool, terminalType: String?)] = []
        var pointer = 0
        
        for sn in snappedNotes {
            var currentStart = sn.start
            
            if currentStart > pointer {
                let gap = currentStart - pointer
                if standardSlots.contains(gap) || tupletSlots.contains(gap) {
                    filledNotes.append((-1, pointer, currentStart, [], false, false, nil))
                    pointer = currentStart
                } else {
                    currentStart = pointer
                }
            }
            
            if currentStart >= pointer {
                // 兜底时值锁定为 15 (32分音符)，允许 32 分跑句以标准符杠组呈现
                filledNotes.append((sn.pitch, currentStart, max(currentStart + 15, sn.end), sn.graces, sn.origTieStart, sn.origTieEnd, sn.terminalType))
                pointer = max(currentStart + 15, sn.end)
            } else {
                let newStart = pointer
                if sn.end > newStart {
                    filledNotes.append((sn.pitch, newStart, sn.end, sn.graces, sn.origTieStart, sn.origTieEnd, sn.terminalType))
                    pointer = sn.end
                }
            }
        }
        // 调试：步骤 2 - 缝隙吸收后
        if debugMode {
            #if DEBUG
            dprint("⚠️ [TIE BUG 追踪] 小节 ?? - 步骤 2：缝隙吸收后")
            #endif
            for (fi, fn) in filledNotes.enumerated() {
                #if DEBUG
                dprint("  音符 \(fi): pitch=\(fn.pitch), dur=\(fn.end - fn.start), isTieStart=\(fn.origTieStart), isTieEnd=\(fn.origTieEnd)")
                #endif
            }
        }
        
        // 2.5 休止符合并 (打扫战场)
        var mergedNotes: [(pitch: Int, start: Int, end: Int, graces: [Int], origTieStart: Bool, origTieEnd: Bool, terminalType: String?)] = []
        for fn in filledNotes {
            if fn.pitch < 0, !mergedNotes.isEmpty, mergedNotes.last!.pitch < 0 {
                let mergedEnd = max(mergedNotes[mergedNotes.count - 1].end, fn.end)
                mergedNotes[mergedNotes.count - 1].end = mergedEnd
            } else {
                mergedNotes.append(fn)
            }
        }
        
        // 3. 🌟 绝对守恒的强拍切割器
        var slicedNotes: [EnrichedNote] = []
        var totalSlots = 0
        
        // 安全提取动态边界
        let b1 = profile.beatBoundaries.count > 0 ? profile.beatBoundaries[0] : 120
        let b2 = profile.beatBoundaries.count > 1 ? profile.beatBoundaries[1] : 0
        let b3 = profile.beatBoundaries.count > 2 ? profile.beatBoundaries[2] : 0
        let b4 = profile.beatBoundaries.count > 3 ? profile.beatBoundaries[3] : 0

        for fn in mergedNotes {
            if totalSlots >= profile.slotsPerMeasure { break }
            
            var currentStart = fn.start
            let finalEnd = fn.end
            var isFirstSlice = true
            // Faithful：rv15 等也保持原始时值，不强制按 30 规整
            let isTupletChunk = isFaithful || tupletSlots.contains(finalEnd - currentStart)
            
            while currentStart < finalEnd {
                if totalSlots >= profile.slotsPerMeasure { break }
                
                var nextBoundary = finalEnd
                
                if !isTupletChunk {
                    if b2 > 0 && currentStart < b2 && finalEnd > b2 { nextBoundary = b2 }
                    else if currentStart > 0 && currentStart < b1 && finalEnd > b1 { nextBoundary = b1 }
                    else if b3 > 0 && currentStart > b2 && currentStart < b3 && finalEnd > b3 { nextBoundary = b3 }
                    else if b4 > 0 && currentStart > b3 && currentStart < b4 && finalEnd > b4 { nextBoundary = b4 }
                    
                    var sliceDuration = nextBoundary - currentStart
                    if !standardSlots.contains(sliceDuration) && !tupletSlots.contains(sliceDuration) {
                        var found = false
                        for std in standardSlots {
                            if std < sliceDuration {
                                sliceDuration = std
                                nextBoundary = currentStart + std
                                found = true
                                break
                            }
                        }
                        if !found {
                            sliceDuration = 30
                            nextBoundary = currentStart + 30
                        }
                    }
                }
                
                var sliceDur = nextBoundary - currentStart
                
                if totalSlots + sliceDur > profile.slotsPerMeasure {
                    sliceDur = profile.slotsPerMeasure - totalSlots
                }
                
                // P0 修复：isLastSlice 需同时考虑 sliceDur 被钳位填满小节的情况
                // 原逻辑只看 nextBoundary >= finalEnd，但 sliceDur 被 L3239-3241 钳位后，
                // 非末尾片(nextBoundary<finalEnd)可能填满 480 slots，带着虚假的 tieStart=true，
                // 而后续应该带 tieEnd 的片因 L3209 totalSlots>=480 break 永远不会被创建 → 悬挂延音线
                let isLastSlice = (nextBoundary >= finalEnd) 
                    || (totalSlots + sliceDur >= profile.slotsPerMeasure)
                let tieStart = (!isLastSlice || fn.origTieStart) && (fn.pitch >= 0)
                let tieEnd = (!isFirstSlice || fn.origTieEnd) && (fn.pitch >= 0)
                
                if sliceDur > 0 {
                    slicedNotes.append(EnrichedNote(
                        midiPitch: fn.pitch,
                        durationSlots: sliceDur,
                        gracePitches: isFirstSlice ? fn.graces : [],
                        isTieStart: tieStart,
                        isTieEnd: tieEnd,
                        terminalType: fn.terminalType
                    ))
                    totalSlots += sliceDur
                }
                
                currentStart = nextBoundary
                isFirstSlice = false
            }
        }
        // 调试：步骤 4 - 强拍切割器后
        if debugMode {
            #if DEBUG
            dprint("⚠️ [TIE BUG 追踪] 小节 ?? - 步骤 4：强拍切割器后")
            #endif
            for (si, sn) in slicedNotes.enumerated() {
                #if DEBUG
                dprint("  音符 \(si): pitch=\(sn.midiPitch), dur=\(sn.durationSlots), isTieStart=\(sn.isTieStart), isTieEnd=\(sn.isTieEnd)")
                #endif
            }
        }
        
        // 🌟 4. 新增的音符融合阶段 (Note Amalgamation)
        // 专门处理由于缝隙吸收和对齐引发的同音高碎片
        var finalResult: [EnrichedNote] = []
        for sn in slicedNotes {
            if !finalResult.isEmpty {
                let lastIdx = finalResult.count - 1
                let lastNote = finalResult[lastIdx]
                
                // 如果前一个音符通过 tie 连接到当前音符，并且音高完全一致
                if lastNote.isTieStart && sn.isTieEnd && lastNote.midiPitch == sn.midiPitch {
                    let combinedDuration = lastNote.durationSlots + sn.durationSlots
                    
                    // 确保融合后的音符是一个标准的乐谱时值，并且不会越过 240（隐形小节线）
                    // 假设一个音从 0 到 120，另一个从 120 到 240，结合就是 240，不会触发越线。
                    if standardSlots.contains(combinedDuration) || tupletSlots.contains(combinedDuration) {
                        finalResult[lastIdx].durationSlots = combinedDuration
                        // 继承当前片段的结尾连线状态
                        finalResult[lastIdx].isTieStart = sn.isTieStart
                        // 将两者的 gracePitches 合并（理论上 sn 不应该有 gracePitches，但为防万一）
                        finalResult[lastIdx].gracePitches.append(contentsOf: sn.gracePitches)
                        continue
                    }
                }
            }
            finalResult.append(sn)
        }
        
        // ==========================================================
        // 调试：步骤 5 - 音符融合阶段后
        if debugMode {
            #if DEBUG
            dprint("⚠️ [TIE BUG 追踪] 小节 ?? - 步骤 5：音符融合阶段后")
            #endif
            for (fi, fn) in finalResult.enumerated() {
                #if DEBUG
                dprint("  音符 \(fi): pitch=\(fn.midiPitch), dur=\(fn.durationSlots), isTieStart=\(fn.isTieStart), isTieEnd=\(fn.isTieEnd)")
                #endif
            }
        }
        // 🐛 D2: 音符融合后野值检测
        _dbg_checkWildValues("D2_amalgamation", finalResult)
        
        // 🌟 终极防线 1：强行守恒 480 slots (尾部精准修剪/填充)
        // ==========================================================
        var currentFinalSlots = finalResult.reduce(0) { $0 + $1.durationSlots }
        
        if currentFinalSlots < profile.slotsPerMeasure {
            let gap = profile.slotsPerMeasure - currentFinalSlots
            finalResult.append(EnrichedNote(midiPitch: -1, durationSlots: gap, gracePitches: [], isTieStart: false, isTieEnd: false))
        } else if currentFinalSlots > profile.slotsPerMeasure {
            var overflow = currentFinalSlots - profile.slotsPerMeasure
            for i in (0..<finalResult.count).reversed() {
                if overflow <= 0 { break }
                if finalResult[i].durationSlots > overflow {
                    finalResult[i].durationSlots -= overflow
                    overflow = 0
                } else {
                    overflow -= finalResult[i].durationSlots
                    finalResult[i].durationSlots = 0
                }
            }
            finalResult.removeAll { $0.durationSlots <= 0 }
        }
        // 调试：步骤 6 - 强行守恒 480 后
        if debugMode {
            #if DEBUG
            dprint("⚠️ [TIE BUG 追踪] 小节 ?? - 步骤 6：强行守恒 480 后")
            #endif
            for (fi, fn) in finalResult.enumerated() {
                #if DEBUG
                dprint("  音符 \(fi): pitch=\(fn.midiPitch), dur=\(fn.durationSlots), isTieStart=\(fn.isTieStart), isTieEnd=\(fn.isTieEnd)")
                #endif
            }
        }
        // 🐛 D3: 480守恒后野值检测
        _dbg_checkWildValues("D3_480conservation", finalResult)

        // ==========================================================
        // 🌟 终极防线 2：误差扩散 (消除非 15 倍数的毛刺)
        // 连音音符保持精确时值不参与舍入，误差跨连音传递给后续普通音
        // ==========================================================
        // Faithful：输入时值已精确，跳过误差扩散，避免规整改变发声
        if !isFaithful {
            var error = 0
            for i in 0..<finalResult.count {
                // 连音音符保持精确时值，不参与舍入；error 不变（跨连音传递，不丢弃）
                if tupletSlots.contains(finalResult[i].durationSlots) {
                    continue
                }
                let dur = finalResult[i].durationSlots + error
                let roundedDur = Int(round(Double(dur) / 15.0)) * 15
                error = dur - roundedDur
                finalResult[i].durationSlots = roundedDur
            }
            // 尾部误差兜底：优先找最后一个非连音音符承载，避免破坏连音精确时值
            if error != 0 && !finalResult.isEmpty {
                var targetIdx = finalResult.count - 1
                while targetIdx > 0 && tupletSlots.contains(finalResult[targetIdx].durationSlots) {
                    targetIdx -= 1
                }
                finalResult[targetIdx].durationSlots += error
            }
        }

        // 调试：步骤 7 - 误差扩散后
        if debugMode {
            #if DEBUG
            dprint("⚠️ [TIE BUG 追踪] 小节 ?? - 步骤 7：误差扩散后")
            #endif
            for (fi, fn) in finalResult.enumerated() {
                #if DEBUG
                dprint("  音符 \(fi): pitch=\(fn.midiPitch), dur=\(fn.durationSlots), isTieStart=\(fn.isTieStart), isTieEnd=\(fn.isTieEnd)")
                #endif
            }
        }
        // 🐛 D4: 误差扩散后野值检测
        _dbg_checkWildValues("D4_error_diffusion", finalResult)

        // 🐛 [修复] "消除孤立10"逻辑已删除：
        // 原逻辑认为"10无法合法渲染"，但 JS 端 getExactVexFlowDuration 早已映射 10→"32_t3"
        // (ContentView.swift:319)，10 是合法的 32 分三连音，不应被合并到邻音。
        // 且 10 已加入 tupletSlots，误差扩散会跳过它保持精确时值。

        // ==========================================================
        // 🌟 终极防线 3.2：消除孤立的 15-slot (32分) 音符
        // 爵士乐记谱中 32 分几乎总是 2-4 个成组出现（符杠连接）；
        // 单个 32 分夹在长音中间会造成谱面"毛刺"，合并到邻音保证整洁。
        // 合并后总时长守恒（15 slot 转移到邻音）。
        // ==========================================================
        for i in (0..<finalResult.count).reversed() {
            if finalResult[i].durationSlots == 15 {
                let prevIs15 = i > 0 && finalResult[i-1].durationSlots == 15
                let nextIs15 = i < finalResult.count - 1 && finalResult[i+1].durationSlots == 15
                if !prevIs15 && !nextIs15 {
                    let orphan = finalResult[i]
                    if i > 0 {
                        // ── 方向 1：合并到前一个音 A ──
                        // 内部消化：只要 A 有 tieStart 就清除（A.tieStart 指向 B，合并后必然内部消化）
                        if finalResult[i-1].isTieStart {
                            finalResult[i-1].isTieStart = false
                        }
                        // 跨音转移：B 有 tieStart（指向 B 的下一个音，不是 A）→ 转移给 A
                        if orphan.isTieStart {
                            finalResult[i-1].isTieStart = true
                        }
                        finalResult[i-1].durationSlots += 15
                        finalResult[i].durationSlots = 0
                    } else if i < finalResult.count - 1 {
                        // ── 方向 2：合并到后一个音 C ──
                        // 跨音转移：B 有 tieEnd（指向 B 的前一个音，跨小节）→ 转移给 C
                        if orphan.isTieEnd {
                            finalResult[i+1].isTieEnd = true
                        }
                        // 内部消化：B 的 tieStart 指向的就是 C 本身（B 的下一个音）
                        // 合并 B→C 后这对延音线被内部消化，不转移 B 的 tieStart
                        // C 原有的 tieStart（指向 C 的下一个音）保持不变
                        finalResult[i+1].durationSlots += 15
                        finalResult[i].durationSlots = 0
                    }
                }
            }
        }
        finalResult.removeAll { $0.durationSlots <= 0 }

        // 调试：步骤 8 - 消除孤立的 10 后
        if debugMode {
            #if DEBUG
            dprint("⚠️ [TIE BUG 追踪] 小节 ?? - 步骤 8：消除孤立的 10 后")
            #endif
            for (fi, fn) in finalResult.enumerated() {
                #if DEBUG
                dprint("  音符 \(fi): pitch=\(fn.midiPitch), dur=\(fn.durationSlots), isTieStart=\(fn.isTieStart), isTieEnd=\(fn.isTieEnd)")
                #endif
            }
        }
        // 🐛 D5: 孤立10/15消除后野值检测
        _dbg_checkWildValues("D5_isolated_merge", finalResult)

        // ==========================================================
        // 🌟 终极防线 3.5：拍子网格锁 (Beat Grid Lock) — 补偿分摊版
        // 扫描每 120 Slots (一拍)，若发现三连音(20/40/80)与
        // 十六分音符(30/60/90)混用，则将整拍统一为一种网格，
        // 并自动通过分摊补偿保持绝对守恒，绝不丢失音符。
        // ==========================================================
        var beatStart = 0
        // Faithful：跳过 Beat Grid Lock 的网格统一，保留 Java 认可的三连音/混用网格
        while !isFaithful && beatStart < finalResult.count {
            var beatSlots = 0
            var beatEnd = beatStart

            // 1. 框选出满 120 slots 的一个完整拍子
            while beatEnd < finalResult.count && beatSlots < 120 {
                beatSlots += finalResult[beatEnd].durationSlots
                beatEnd += 1
            }

            // 2. 仅处理刚好构成一拍的片段（防止末尾不完整拍被误处理）
            if beatSlots == 120 {
                let segment = Array(finalResult[beatStart..<beatEnd])
                let tripletVals: Set<Int> = [20, 40, 80, 160, 320]
                let quintVals: Set<Int> = [24, 48, 72, 96]
                let straightVals: Set<Int> = [15, 30, 60, 90, 120, 180, 240]
                let hasTriplet = segment.contains { tripletVals.contains($0.durationSlots) }
                let hasQuint = segment.contains { quintVals.contains($0.durationSlots) }
                let hasStraight = segment.contains { straightVals.contains($0.durationSlots) }

                // 3. 只有当两种及以上网格在同一拍内混用时才介入修正
                let mixedGridCount = (hasTriplet ? 1 : 0) + (hasQuint ? 1 : 0) + (hasStraight ? 1 : 0)
                if mixedGridCount >= 2 {
                    let tripletCount = segment.filter { tripletVals.contains($0.durationSlots) }.count
                    let quintCount = segment.filter { quintVals.contains($0.durationSlots) }.count
                    let straightCount = segment.filter { straightVals.contains($0.durationSlots) }.count
                    // 三连音/五连音/普通音三方计数，多数派为目标网格
                    let counts = [(tripletCount, "triplet"), (quintCount, "quint"), (straightCount, "straight")]
                    let majorityGrid = counts.max(by: { $0.0 < $1.0 })!.1
                    
                    // 回退顺序：多数派优先 → straight（记谱最通用）→ triplet → quint
                    let priorityOrder = ["straight", "triplet", "quint"]
                    let otherGrids = priorityOrder.filter { $0 != majorityGrid }
                    let tryOrder = [majorityGrid] + otherGrids
                    
                    var unified = false
                    for tryGrid in tryOrder {

                        // 4. 生成目标时值映射（使用提取的独立函数）
                        var projectedDurations: [Int] = []
                        var expectedTotal = 0
                        for note in segment {
                            let targetDur = GridQuantizer.projectDuration(note.durationSlots, to: tryGrid)
                            projectedDurations.append(targetDur)
                            expectedTotal += targetDur
                        }

                        // 5. 计算亏空/盈余，并平均摊派到这一拍的每一个音符
                        let deficit = 120 - expectedTotal
                        let count = segment.count
                        if count > 0 {
                            let adjustmentPerNote = deficit / count
                            let remainder = deficit % count
                            
                            // 预检查：均摊补偿后所有值是否合法
                            var allLegal = true
                            for i in 0..<count {
                                var finalSlots = projectedDurations[i] + adjustmentPerNote
                                if i == count - 1 { finalSlots += remainder }
                                if !GridQuantizer._dbg_isLegalDuration(finalSlots) {
                                    allLegal = false
                                    break
                                }
                            }
                            
                            if allLegal {
                                // 写入结果
                                for i in 0..<count {
                                    var finalSlots = projectedDurations[i] + adjustmentPerNote
                                    if i == count - 1 { finalSlots += remainder }
                                    finalResult[beatStart + i].durationSlots = max(15, finalSlots)
                                }
                                unified = true
                                // 日志：成功
                                if GridQuantizer.debugWildValues {
                                    dprint("🐛 [BGL] beatStart=\(beatStart) unified=\(tryGrid) (majority=\(majorityGrid)) deficit=\(deficit) adj/note=\(adjustmentPerNote) rem=\(remainder) count=\(count)")
                                    for i in 0..<count {
                                        let orig = segment[i].durationSlots
                                        let proj = projectedDurations[i]
                                        var comp = proj + adjustmentPerNote
                                        if i == count - 1 { comp += remainder }
                                        dprint("   音[\(i)] \(orig)→\(proj)→\(max(15, comp))")
                                    }
                                }
                                break // 成功，跳出回退循环
                            } else {
                                // 日志：该网格失败，继续尝试下一个
                                if GridQuantizer.debugWildValues {
                                    dprint("🐛 [BGL] beatStart=\(beatStart) try=\(tryGrid) FAILED(illegal), trying next... deficit=\(deficit) projected=\(projectedDurations)")
                                }
                            }
                        }
                    }
                    
                    if !unified {
                        // 所有网格都失败，保留原混合网格（兜底，与当前行为一致）
                        if GridQuantizer.debugWildValues {
                            dprint("🐛 [BGL] beatStart=\(beatStart) ALL GRIDS FAILED, keeping original mixed grid")
                        }
                    }
                }
            }

            beatStart = beatEnd
        }

        // 调试：步骤 9 - 拍子网格锁后
        if debugMode {
            #if DEBUG
            dprint("⚠️ [TIE BUG 追踪] 小节 ?? - 步骤 9：拍子网格锁后")
            #endif
            for (fi, fn) in finalResult.enumerated() {
                #if DEBUG
                dprint("  音符 \(fi): pitch=\(fn.midiPitch), dur=\(fn.durationSlots), isTieStart=\(fn.isTieStart), isTieEnd=\(fn.isTieEnd)")
                #endif
            }
        }
        // 🐛 D6: BeatGridLock后野值检测
        _dbg_checkWildValues("D6_beat_grid_lock", finalResult)

        // ==========================================================
        // 🌟 终极防线 4：安全无损切片 (弗罗贝尼乌斯分解)
        // 遇到 50 自动无损拆为 30 + 20，用延音线缝合，音高 100% 保护
        // ==========================================================
        let exactMappableSlots = [480, 360, 320, 240, 180, 160, 120, 96, 90, 80, 72, 60, 48, 40, 30, 24, 20, 15, 10]  // +10 = 32分三连音
        let splitSlots = [480, 360, 240, 120, 90, 80, 60, 48, 40, 30, 24, 20, 15, 10]  // +10 = 32分三连音
        
        var safeResult: [EnrichedNote] = []
        
        for note in finalResult {
            var remaining = note.durationSlots
            
            // 如果已经在 VexFlow 的安全白名单里，直接通过
            if exactMappableSlots.contains(remaining) {
                safeResult.append(note)
                continue
            }
            
            var pieces: [EnrichedNote] = []
            while remaining > 0 {
                var take = 20
                for std in splitSlots where std <= remaining {
                    // 核心数学算法：确保切完后剩下的数绝不能是孤立的 10！
                    if (remaining - std) != 10 {
                        take = std
                        break
                    }
                }
                // 修复：残片小于最小可分值(15)时，合并到上一个碎片，避免 take=20 初始值 overshoot
                if take > remaining {
                    if !pieces.isEmpty {
                        pieces[pieces.count - 1].durationSlots += remaining
                    } else {
                        // 极端情况：原始值 <15 且无碎片可合并，直接创建一个碎片
                        pieces.append(EnrichedNote(
                            midiPitch: note.midiPitch,
                            durationSlots: remaining,
                            gracePitches: note.gracePitches,
                            isTieStart: note.isTieStart,
                            isTieEnd: note.isTieEnd,
                            terminalType: note.terminalType
                        ))
                    }
                    remaining = 0
                    break
                }
                
                let isFirst = pieces.isEmpty
                let isLast = (remaining - take == 0)
                
                pieces.append(EnrichedNote(
                    midiPitch: note.midiPitch,
                    durationSlots: take,
                    gracePitches: isFirst ? note.gracePitches : [], // 倚音全挂在第一块
                    isTieStart: !isLast || note.isTieStart,         // 自动缝合碎片起点
                    isTieEnd: !isFirst || note.isTieEnd             // 自动缝合碎片终点
                ))
                remaining -= take
            }
            // 🐛 FROB详细日志：记录每个被拆分的音符
            if GridQuantizer.debugWildValues {
                let pieceVals = pieces.map { String($0.durationSlots) }.joined(separator: "+")
                let hasNeg = remaining < 0
                dprint("🐛 [FROB] orig=\(note.durationSlots) pitch=\(note.midiPitch) → [\(pieceVals)] remainingAfter=\(remaining)\(hasNeg ? " ⚠️NEGATIVE!" : "")")
            }
            
            // 🐛 [FROB] 混合网格回退已删除（方案A）：
            // 原逻辑检测到 pieces 同时含连音值+标准值时，用最接近的标准值 rounded 替换整个音符，
            // 但 rounded 可能与原始值不同（如 140→120 丢20、216→240 增24），直接破坏总时长守恒，
            // 导致 layoutWarning=true → 5次满重试 → 性能浪费5倍。
            // BGL（Beat Grid Lock）已处理一拍内的混合网格统一；Frobenius 拆出的少量混合网格
            // （如 [120,20]、[120,96]）可正常渲染，无需回退。删除后 Frobenius 拆分本身守恒。
            safeResult.append(contentsOf: pieces)
        }
        
        // 调试：步骤 10 - frobeniusSplit 后
        if debugMode {
            #if DEBUG
            dprint("⚠️ [TIE BUG 追踪] 小节 ?? - 步骤 10：frobeniusSplit 后")
            #endif
            for (si, sn) in safeResult.enumerated() {
                #if DEBUG
                dprint("  音符 \(si): pitch=\(sn.midiPitch), dur=\(sn.durationSlots), isTieStart=\(sn.isTieStart), isTieEnd=\(sn.isTieEnd)")
                #endif
            }
        }
        // 🐛 D7: Frobenius后最终输出野值检测
        _dbg_checkWildValues("D7_final_output", safeResult)
        // 🐛 修复3: Frobenius 前后总时长校验（安全网）
        if GridQuantizer.debugWildValues {
            let beforeTotal = finalResult.reduce(0) { $0 + $1.durationSlots }
            let afterTotal = safeResult.reduce(0) { $0 + $1.durationSlots }
            if beforeTotal != afterTotal {
                dprint("⚠️ [FROB] 总时长不守恒! before=\(beforeTotal) after=\(afterTotal) diff=\(afterTotal - beforeTotal)")
            }
        }
        
        return safeResult
    }
}

// MARK: - 🌟 P0-2: 通用按压态按钮样式（按下变暗+轻微缩放，松开回弹；纯渲染变换，不影响布局）
struct PressableButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .opacity(configuration.isPressed ? 0.4 : 1.0)
            .scaleEffect(configuration.isPressed ? 0.90 : 1.0)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}
