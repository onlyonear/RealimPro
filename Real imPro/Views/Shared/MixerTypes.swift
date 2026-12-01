import SwiftUI

enum MixerDisplayMode: String, CaseIterable {
    // —— 手写风格（rawValue 即生成器识别的 styleId，严禁修改；显示名走 displayName）——
    // [P3-e] 真机听感下架，旧码封存（AccompanimentGenerator 内对应字符串分支保留为“不可达存档”，
    //        导入旧曲经 matchStyleMode 自动映射同族 Java 版，不会再走到这些手写分支）：
    // case swing  = "Swing"     // 原 Simple Swing（默认风格已迁移到 .stySwing，见 ContentView）
    // case ballad = "Ballad"    // 原 Simple Ballad
    // case waltz  = "Waltz"     // 原 Simple Waltz
    // case latin  = "Latin"     // 原 Simple Latin
    // [P3-f] 下架最后三个手写（Simple Shuffle/Afro/Bossa），菜单统一为 Java .sty、彻底消除响度差异；
    //        旧码封存（AccompanimentGenerator/JazzMidiPlayer 内字符串分支保留为不可达存档，导入经 matchStyleMode 映射同族 Java）：
    // case blues  = "Shuffle"   // 原 Simple Shuffle
    // case afro   = "Afro"      // 原 Simple Afro
    //case bebop  = "Bebop"
    // case bossa  = "Bossa"     // 原 Simple Bossa

    // —— [P3-b] Java .sty 伴奏型（rawValue = "sty:"+资源名，经前置分支交 StyleEngine）——
    // Swing 11
    case stySwing          = "sty:swing"
    case stySwingBackbeat  = "sty:swing-backbeat"
    case stySwingSquare    = "sty:swing-square-comp"
    case stySwingSub       = "sty:swing-substitute"
    case styBarryHarris    = "sty:swing-BarryHarris"
    case styBobbyTimmons   = "sty:swing-BobbyTimmons"
    case styBudPowell      = "sty:swing-BudPowell"
    case styHoraceSilver   = "sty:swing-HoraceSilver"
    case styRedGarland     = "sty:swing-RedGarland"
    case stySonnyClark     = "sty:swing-SonnyClark"
    case styTadDameron     = "sty:swing-TadDameron"
    // Shuffle 4（P3-b.1 下架 shuffle-light）
    case styShuffle        = "sty:shuffle"
    case styCloppety       = "sty:shuffle-cloppety"
    // P3-b.1 下架（真机听感），旧码封存：case styShuffleLight   = "sty:shuffle-light"
    case styBoogie1        = "sty:boogie-shuffle-1"
    case styBoogie2        = "sty:boogie-shuffle-2"
    // Rock 11（P3-b.1 下架 rock-triplet / rock-triplet-2，folk-rock 保留）
    case styRock50s        = "sty:rock-50s"
    case styRock68         = "sty:rock-6-8"
    case styRockBrushes    = "sty:rock-brushes"
    case styRockCalypso    = "sty:rock-calypso"
    case styRockHeavyEven  = "sty:rock-heavy-even"
    case styRockLight      = "sty:rock-light"
    case styRockLightEven  = "sty:rock-light-even"
    case styRockMedium     = "sty:rock-medium"
    case styRockMediumEven = "sty:rock-medium-even"
    case styRockSlow       = "sty:rock-slow"
    // P3-b.1 下架（真机听感），旧码封存：
    // case styRockTriplet    = "sty:rock-triplet"
    // case styRockTriplet2   = "sty:rock-triplet-2"
    case styFolkRock       = "sty:folk-rock"
    // Latin 10
    case styLatin          = "sty:latin"
    case styLatin23        = "sty:latin-2-3-son-clave"
    case styLatin32        = "sty:latin-3-2-son-clave"
    case styLatinEnhanced  = "sty:latin-enhanced"
    case styLatinFast      = "sty:latin-fast"
    case styLatinNew       = "sty:latin-new"
    case styLatinPedal1    = "sty:latin-pedal-bass-1"
    case styLatinPedal2    = "sty:latin-pedal-bass-2"
    case styLatinPlain     = "sty:latin-plain"
    case styLatinGuiro     = "sty:latin-with-guiro"
    // Funk 2
    case styFunk           = "sty:funk"
    case styFunkDisco      = "sty:funk-disco"
    // Blues 2（[P3-e] blues-clair 真机听感下架）
    case styPopBlues       = "sty:pop-blues"
    case stySenorBlues     = "sty:senor-blues"
    // [P3-e 下架] case styBluesClair     = "sty:blues-clair"
    // Two-beat / Tango（顶层单项）
    case styTwoBeat        = "sty:two-beat"
    case styTango          = "sty:tango"
    // [P3-d] Ballad 1 / Bossa 3 / Waltz 2（均 3/4）/ African 2（4/4 三连音）；[P3-e] waltz-chopin、african-slow 真机听感下架
    case styBallad           = "sty:ballad"
    case styBossa            = "sty:bossa"
    case styBossaA           = "sty:bossaA"
    case styBossaB           = "sty:bossaB"
    case styWaltz            = "sty:waltz"
    // [P3-e 下架] case styWaltzChopin      = "sty:waltz-chopin"
    case styWaltzParisienne  = "sty:waltz-parisienne"
    case styAfrican          = "sty:african"
    // [P3-e 下架] case styAfricanSlow      = "sty:african-slow"
    case styAfrican3         = "sty:african3"

    // [P3-b] 用户可见名（全英文）。手写三套加 Simple 前缀置顶；rawValue 不参与显示。
    var displayName: String {
        switch self {
        // 手写（[P3-e]+[P3-f] 七个手写 Simple 已全部下架，旧码封存；Style 菜单仅保留 Java .sty 项）
        // case .swing:  return "Simple Swing"
        // [P3-f] case .blues:  return "Simple Shuffle"
        // case .latin:  return "Simple Latin"
        // [P3-d] 手写保留项加 Simple 前缀（[P3-e] ballad 已下架、旧码封存）：
        // case .ballad: return "Simple Ballad"
        // [P3-f] case .afro:   return "Simple Afro"
        // [P3-f] case .bossa:  return "Simple Bossa"
        // case .waltz:  return "Simple Waltz"
        // Swing
        case .stySwing:         return "Swing"
        case .stySwingBackbeat: return "Backbeat"
        case .stySwingSquare:   return "Square Comp"
        case .stySwingSub:      return "Substitute"
        case .styBarryHarris:   return "Barry Harris"
        case .styBobbyTimmons:  return "Bobby Timmons"
        case .styBudPowell:     return "Bud Powell"
        case .styHoraceSilver:  return "Horace Silver"
        case .styRedGarland:    return "Red Garland"
        case .stySonnyClark:    return "Sonny Clark"
        case .styTadDameron:    return "Tadd Dameron"
        // Shuffle
        case .styShuffle:      return "Shuffle"
        case .styCloppety:     return "Cloppety Shuffle"
        // P3-b.1 下架，旧码封存：case .styShuffleLight: return "Light Shuffle"
        case .styBoogie1:      return "Boogie Shuffle 1"
        case .styBoogie2:      return "Boogie Shuffle 2"
        // Rock
        case .styRock50s:        return "50s Rock"
        case .styRock68:         return "Rock 6/8"
        case .styRockBrushes:    return "Rock Brushes"
        case .styRockCalypso:    return "Calypso Rock"
        case .styRockHeavyEven:  return "Heavy Even Rock"
        case .styRockLight:      return "Light Rock"
        case .styRockLightEven:  return "Light Even Rock"
        case .styRockMedium:     return "Medium Rock"
        case .styRockMediumEven: return "Medium Even Rock"
        case .styRockSlow:       return "Slow Rock"
        // P3-b.1 下架，旧码封存：
        // case .styRockTriplet:    return "Triplet Rock"
        // case .styRockTriplet2:   return "Triplet Rock 2"
        case .styFolkRock:       return "Folk Rock"
        // Latin
        case .styLatin:         return "Latin"
        case .styLatin23:       return "2-3 Son Clave"
        case .styLatin32:       return "3-2 Son Clave"
        case .styLatinEnhanced: return "Enhanced Latin"
        case .styLatinFast:     return "Fast Latin"
        case .styLatinNew:      return "New Latin"
        case .styLatinPedal1:   return "Pedal Bass 1"
        case .styLatinPedal2:   return "Pedal Bass 2"
        case .styLatinPlain:    return "Plain Latin"
        case .styLatinGuiro:    return "Latin with Guiro"
        // Funk / Blues / Two-beat / Tango
        case .styFunk:       return "Funk"
        case .styFunkDisco:  return "Disco Funk"
        case .styPopBlues:   return "Pop Blues"
        case .stySenorBlues: return "Señor Blues"
        // [P3-e 下架] case .styBluesClair: return "Blues Clair"
        case .styTwoBeat:    return "Two Beat"
        case .styTango:      return "Tango"
        // [P3-d] Ballad / Bossa / Waltz / Afro 子菜单
        case .styBallad:           return "Ballad"
        case .styBossa:            return "Bossa"
        case .styBossaA:           return "Bossa A"
        case .styBossaB:           return "Bossa B"
        case .styWaltz:            return "Waltz"
        // [P3-e 下架] case .styWaltzChopin:      return "Chopin Waltz"
        case .styWaltzParisienne:  return "Parisienne Waltz"
        case .styAfrican:          return "African"
        // [P3-e 下架] case .styAfricanSlow:      return "African Slow"
        case .styAfrican3:         return "African Triplet"
        }
    }
}

// [P3-b] 二级菜单分组数据（SwiftUI Menu 嵌套子菜单用）
struct StyleMenuSection: Identifiable {
    let id: String
    let title: String
    let items: [MixerDisplayMode]
}

extension MixerDisplayMode {
    /// 六个子菜单（Simple 手写项各自置顶）。
    static let groupedSections: [StyleMenuSection] = [
        StyleMenuSection(id: "swing", title: "Swing", items: [
            // [P3-e 下架] 首位原为手写 .swing（Simple Swing），旧行封存：.swing, .stySwing, .stySwingBackbeat, .stySwingSquare, .stySwingSub,
            .stySwing, .stySwingBackbeat, .stySwingSquare, .stySwingSub,
            .styBarryHarris, .styBobbyTimmons, .styBudPowell,
            .styHoraceSilver, .styRedGarland, .stySonnyClark, .styTadDameron
        ]),
        StyleMenuSection(id: "shuffle", title: "Shuffle", items: [
            // P3-b.1 下架 Light Shuffle，旧码封存：.blues, .styShuffle, .styShuffleLight, .styCloppety, .styBoogie1, .styBoogie2
            // [P3-f] 下架手写 Simple Shuffle（.blues），旧行封存：.blues, .styShuffle, .styCloppety, .styBoogie1, .styBoogie2
            .styShuffle, .styCloppety, .styBoogie1, .styBoogie2
        ]),
        StyleMenuSection(id: "rock", title: "Rock", items: [
            .styRock50s, .styRock68, .styRockBrushes, .styRockCalypso, .styRockHeavyEven,
            .styRockLight, .styRockLightEven, .styRockMedium, .styRockMediumEven,
            // P3-b.1 下架两个 Triplet Rock，旧码封存：.styRockSlow, .styRockTriplet, .styRockTriplet2, .styFolkRock
            .styRockSlow, .styFolkRock
        ]),
        StyleMenuSection(id: "latin", title: "Latin", items: [
            // [P3-e 下架] 首位原为手写 .latin（Simple Latin），旧行封存：.latin, .styLatin, .styLatinEnhanced, .styLatinFast, .styLatinNew,
            .styLatin, .styLatinEnhanced, .styLatinFast, .styLatinNew,
            .styLatinPlain, .styLatinGuiro, .styLatin23, .styLatin32,
            .styLatinPedal1, .styLatinPedal2
        ]),
        StyleMenuSection(id: "funk", title: "Funk", items: [
            .styFunk, .styFunkDisco
        ]),
        StyleMenuSection(id: "blues", title: "Blues", items: [
            // [P3-e 下架 .styBluesClair，旧行封存：.styPopBlues, .stySenorBlues, .styBluesClair
            .styPopBlues, .stySenorBlues
        ])
    ]

    /// 顶层单项。
    static let standaloneStyles: [MixerDisplayMode] = [.styTwoBeat, .styTango]
    // [旧码封存 P3-d 20261011] Ballad/Bossa/Waltz/Afro 由顶层平铺单项改为二级嵌套子菜单（见 preservedSections）：
    // /// 保留的手写风格（P3-d 前置于菜单末尾平铺）。
    // static let preservedStyles: [MixerDisplayMode] = [.ballad, .bossa, .waltz, .afro]
    // [P3-d] 四个保留手写风格的二级子菜单（手写 Simple 项置顶，其后为 Java .sty 原版）。
    static let preservedSections: [StyleMenuSection] = [
        // [P3-e] Simple Ballad 下架，本组仅剩 Java Ballad 一项 → 由菜单体自动拍平为顶层项（见 H6）
        StyleMenuSection(id: "ballad", title: "Ballad", items: [
            // [P3-e 下架手写] .ballad,
            .styBallad
        ]),
        StyleMenuSection(id: "bossa", title: "Bossa", items: [
            // [P3-f] 下架手写 Simple Bossa（.bossa），旧行封存：.bossa, .styBossa, .styBossaA, .styBossaB
            .styBossa, .styBossaA, .styBossaB
        ]),
        StyleMenuSection(id: "waltz", title: "Waltz", items: [
            // [P3-e 下架] .waltz（手写 Simple Waltz）、.styWaltzChopin（真机听感不佳），旧行封存：
            // .waltz, .styWaltz, .styWaltzChopin, .styWaltzParisienne
            .styWaltz, .styWaltzParisienne
        ]),
        StyleMenuSection(id: "afro", title: "Afro", items: [
            // [P3-e 下架 .styAfricanSlow（仅 Ride 镲、真机听感不佳），旧行封存：.afro, .styAfrican, .styAfricanSlow, .styAfrican3
            // [P3-f] 下架手写 Simple Afro（.afro），旧行封存：.afro, .styAfrican, .styAfrican3
            .styAfrican, .styAfrican3
        ])
    ]
}

// 钢琴和声(voicing)档位：Simple=现有固定 shell(3+7+9) / Full=对齐原版的完整规则 voicing(词库模板+声部连接+兜底)
// 与 ChordPatternExtractor 共用同一持久化键 "pianoVoicingModeRaw"
enum PianoVoicingMode: String, CaseIterable {
    case simple
    case full
    var label: String {
        switch self {
        case .simple: return "Simple (Shell)"
        case .full:   return "Full Voicing"
        }
    }
    var shortLabel: String {
        switch self {
        case .simple: return "Simple"
        case .full:   return "Full"
        }
    }
}

// MARK: - 乐队混音总控台 (Apple Pro 高级简约版 + 折叠机制)
