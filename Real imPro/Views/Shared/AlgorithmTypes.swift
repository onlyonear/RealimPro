import SwiftUI

enum ImproAlgorithmGroup: String, Equatable {
    // [旧码封存 P2.2a 20261009] 原工具栏显示名：case guide = "Guide"（乐手反馈 Guide 语义不完整，改为 GuideTone）
    case guide = "GuideTone"   // [P2.2a] 仅改显示 rawValue；case 标识符仍是 .guide，所有 .guide 判断/worker/付费零改动；该组为 @State 不持久化，无老用户数据迁移
    case grammar = "Grammar"   // [P2 20261009] 原 basic/master 两组合并为 Grammar
    case learning = "Learning"   // [LSTM] 第3组：神经网络，付费（与大师文法同档）
    case trading = "Trading"     // [M2-10] 第4组：Trading 互动
    // [旧码封存 P2 20261009] 合并前的两个独立组：
    // case basic = "Basic"
    // case master = "Master"
    // [方案21 20260915] 原第4组 .melody（在原旋律上花）已下线：Guide/Basic/Master 三组都只从和声生成，
    // 原旋律对照改为五线谱 Original⇄Solo 胶囊（见 displayedMeasures / hasGeneratedImprovisation）。
}

// MARK: Guide Tone Line 四档线条预设（仅在组=Guide 时，第二控件显示）
// direction/maxDuration 显式注入 ImproVisorOriginalGuideToneStrategy；startDegree="1"、音域[60,79] 在 worker 写死
enum GuideLinePreset: CaseIterable {
    case smooth, rising, falling, busy   // 平滑两拍 / 偏上行两拍 / 偏下行两拍 / 每拍换
    var direction: Int { self == .rising ? 1 : (self == .falling ? -1 : 0) }
    var maxDuration: Int { self == .busy ? 120 : 240 }
    // 闭合态短名（音乐通用英文短词，受 algorithmLabelWidth 95pt 约束不截断）
    var shortName: String {
        switch self { case .smooth: "Smooth"; case .rising: "Rising"; case .falling: "Falling"; case .busy: "Busy" }
    }
    // 下拉行完整描述（中文 key → en.lproj；浮层不占工具栏宽度）
    var fullDisplayName: String {
        switch self {
        case .smooth:  return NSLocalizedString("平滑·每和弦两拍", comment: "")
        case .rising:  return NSLocalizedString("上行·每和弦两拍", comment: "")
        case .falling: return NSLocalizedString("下行·每和弦两拍", comment: "")
        case .busy:    return NSLocalizedString("密集·每拍换音", comment: "")
        }
    }
}

enum ImproAlgorithmType: String, Equatable {
    // 基础组
    case chordExercise = "Chord+App"
    case colorTone = "Chord+Col"

    // Great Lick（greatMoments 文法）：下拉显示在 Basic 组（实际分组见下方 currentAlgorithmList）
    case Lick = "Great Lick"

    // 大师组
    case LeeMorgan = "LeeMorgan"
    case charlieParker = "CharlieParker"
    case billEvans = "BillEvans"
    case joePass = "JoePass"
    // 2026-09 新增 5 位大师（rawValue 即下拉菜单显示名，英文专有名词不本地化）
    case cannonballAdderley = "Cannonball"
    case chetBaker = "Chet Baker"
    case johnColtrane = "Coltrane"
    case milesDavis = "Miles"
    case redGarland = "Red Garland"
    // 2026-11 新增 3 位大师（headless 实测通过，资源已 addition 到 grammars/）
    case artPepper = "Art Pepper"
    case budPowell = "Bud Powell"
    case wayneShorter = "Wayne Shorter"
    // 2026-11 第二批 3 位大师（headless 实测通过）
    case sonnyRollins = "Sonny Rollins"
    case wesMontgomery = "Wes Montgomery"
    case dizzyGillespie = "Dizzy Gillespie"
    // 2026-11 第三批 7 位大师（第一梯队收尾）
    case stanGetz = "Stan Getz"
    case freddieHubbard = "Freddie Hubbard"
    case joeHenderson = "Joe Henderson"
    case dexterGordon = "Dexter Gordon"
    case gerryMulligan = "Gerry Mulligan"
    case tommyFlanagan = "Tommy Flanagan"
    case jjJohnson = "J.J. Johnson"
    // 2026-11 第四批 8 位大师（第二梯队）
    case jackieMcLean = "Jackie McLean"
    case kennyBarron = "Kenny Barron"
    case patMartino = "Pat Martino"
    case artFarmer = "Art Farmer"
    case woodyShaw = "Woody Shaw"
    case warneMarsh = "Warne Marsh"
    case kennyBurrell = "Kenny Burrell"
    case bobBerg = "Bob Berg"
    // 2026-11 第五批 14 位大师（漏分类收尾）
    case daveLiebman = "Dave Liebman"
    case kennyDorham = "Kenny Dorham"
    case tomHarrell = "Tom Harrell"
    case grantGreen = "Grant Green"
    case royHargrove = "Roy Hargrove"
    case oliverNelson = "Oliver Nelson"
    case keithJarrrett = "Keith Jarrett"
    case georgeColeman = "George Coleman"
    case bobBrookmeyer = "Bob Brookmeyer"
    case vincentHerring = "Vincent Herring"
    case jimmyHeath = "Jimmy Heath"
    case blueMitchell = "Blue Mitchell"
    case billWatrous = "Bill Watrous"
    case wardellGray = "Wardell Gray"
    case kennyGarrett = "Kenny Garrett"
    case nickBrignola = "Nick Brignola"
    case lesterYoung = "Lester Young"
    case cliffordBrown = "Clifford Brown"
    case cedarWalton = "Cedar Walton"
    case joeLovano = "Joe Lovano"
    case richPerry = "Rich Perry"
    // 2026-11 Ballad/Waltz 回归 Java 本名（原 Ballads.rules/Waltzes.rules 改名）
    case colemanHawkins = "Coleman Hawkins"
    case tomHarrellWaltzes = "Tom Harrell Waltzes"
    // [LSTM P2] Learning 组两个模型（走 LSTM，不进 getStrategyInstance / grammarFileName）
    case combination = "Combination"
    case greatMoments = "Great Moments"

    /// 映射对应策略实例
    func getStrategyInstance() -> GrammarStrategy? {
        switch self {
        case .chordExercise:   return GrammarStrategy.chord
        case .colorTone:       return GrammarStrategy.color
        case .charlieParker:   return GrammarStrategy.charlieParker
        case .billEvans:       return GrammarStrategy.billEvans
        case .joePass:         return GrammarStrategy.joePass
        case .Lick:            return GrammarStrategy.Lick
        case .colemanHawkins:  return GrammarStrategy.colemanHawkins
        case .tomHarrellWaltzes: return GrammarStrategy.tomHarrellWaltzes
        case .LeeMorgan:       return GrammarStrategy.LeeMorgan
        case .cannonballAdderley: return GrammarStrategy.cannonballAdderley
        case .chetBaker:       return GrammarStrategy.chetBaker
        case .johnColtrane:    return GrammarStrategy.johnColtrane
        case .milesDavis:      return GrammarStrategy.milesDavis
        case .redGarland:      return GrammarStrategy.redGarland
        case .artPepper:       return GrammarStrategy.artPepper
        case .budPowell:       return GrammarStrategy.budPowell
        case .wayneShorter:    return GrammarStrategy.wayneShorter
        case .sonnyRollins:    return GrammarStrategy.sonnyRollins
        case .wesMontgomery:   return GrammarStrategy.wesMontgomery
        case .dizzyGillespie:  return GrammarStrategy.dizzyGillespie
        case .stanGetz:         return GrammarStrategy.stanGetz
        case .freddieHubbard:   return GrammarStrategy.freddieHubbard
        case .joeHenderson:     return GrammarStrategy.joeHenderson
        case .dexterGordon:     return GrammarStrategy.dexterGordon
        case .gerryMulligan:    return GrammarStrategy.gerryMulligan
        case .tommyFlanagan:    return GrammarStrategy.tommyFlanagan
        case .jjJohnson:        return GrammarStrategy.jjJohnson
        case .jackieMcLean:     return GrammarStrategy.jackieMcLean
        case .kennyBarron:      return GrammarStrategy.kennyBarron
        case .patMartino:       return GrammarStrategy.patMartino
        case .artFarmer:        return GrammarStrategy.artFarmer
        case .woodyShaw:        return GrammarStrategy.woodyShaw
        case .warneMarsh:       return GrammarStrategy.warneMarsh
        case .kennyBurrell:     return GrammarStrategy.kennyBurrell
        case .bobBerg:          return GrammarStrategy.bobBerg
        case .daveLiebman:      return GrammarStrategy.daveLiebman
        case .kennyDorham:      return GrammarStrategy.kennyDorham
        case .tomHarrell:       return GrammarStrategy.tomHarrell
        case .grantGreen:       return GrammarStrategy.grantGreen
        case .royHargrove:     return GrammarStrategy.royHargrove
        case .oliverNelson:    return GrammarStrategy.oliverNelson
        case .keithJarrrett:   return GrammarStrategy.keithJarrrett
        case .georgeColeman:   return GrammarStrategy.georgeColeman
        case .bobBrookmeyer:   return GrammarStrategy.bobBrookmeyer
        case .vincentHerring:  return GrammarStrategy.vincentHerring
        case .jimmyHeath:       return GrammarStrategy.jimmyHeath
        case .blueMitchell:    return GrammarStrategy.blueMitchell
        case .billWatrous:     return GrammarStrategy.billWatrous
        case .wardellGray:     return GrammarStrategy.wardellGray
        case .kennyGarrett:    return GrammarStrategy.kennyGarrett
        case .nickBrignola:    return GrammarStrategy.nickBrignola
        case .lesterYoung:     return GrammarStrategy.lesterYoung
        case .cliffordBrown:   return GrammarStrategy.cliffordBrown
        case .cedarWalton:     return GrammarStrategy.cedarWalton
        case .joeLovano:       return GrammarStrategy.joeLovano
        case .richPerry:       return GrammarStrategy.richPerry
        case .combination, .greatMoments: return nil   // [LSTM P2] LSTM 不走文法策略（worker 内 group 分流）
        }
    }
    
    /// 映射文法文件名
    var grammarFileName: String {
        switch self {
        case .chordExercise:   return "chord"
        case .colorTone:       return "color"
        case .charlieParker:   return "Bebop"
        case .billEvans:       return "BillEvans"
        case .joePass:         return "JoePass"
        case .Lick:            return "greatMoments"
        case .colemanHawkins:  return "ColemanHawkins-Ballads"
        case .tomHarrellWaltzes: return "TomHarrell-Waltzes"
        case .LeeMorgan:           return "Blues"
        case .cannonballAdderley: return "CannonballAdderley"
        case .chetBaker:       return "ChetBaker"
        case .johnColtrane:    return "JohnColtrane"
        case .milesDavis:      return "MilesDavis"
        case .redGarland:      return "RedGarland"
        case .artPepper:       return "ArtPepper"
        case .budPowell:       return "BudPowell"
        case .wayneShorter:    return "WayneShorter"
        case .sonnyRollins:    return "SonnyRollins"
        case .wesMontgomery:   return "WesMontgomery"
        case .dizzyGillespie:  return "DizzyGillespie"
        case .stanGetz:         return "StanGetz"
        case .freddieHubbard:   return "FreddieHubbard"
        case .joeHenderson:     return "JoeHenderson"
        case .dexterGordon:     return "DexterGordon"
        case .gerryMulligan:    return "GerryMulligan"
        case .tommyFlanagan:    return "TommyFlanagan"
        case .jjJohnson:        return "JJJohnson"
        case .jackieMcLean:     return "JackieMcLean"
        case .kennyBarron:      return "KennyBarron"
        case .patMartino:       return "PatMartino"
        case .artFarmer:        return "ArtFarmer"
        case .woodyShaw:        return "WoodyShaw"
        case .warneMarsh:       return "WarneMarsh"
        case .kennyBurrell:     return "KennyBurrell"
        case .bobBerg:          return "BobBerg"
        case .daveLiebman:     return "DaveLiebman"
        case .kennyDorham:     return "KennyDorham"
        case .tomHarrell:      return "TomHarrell"
        case .grantGreen:      return "GrantGreen"
        case .royHargrove:     return "RoyHargrove"
        case .oliverNelson:   return "OliverNelson"
        case .keithJarrrett:   return "KeithJarrrett"
        case .georgeColeman:   return "GeorgeColeman"
        case .bobBrookmeyer:   return "BobBrookmeyer"
        case .vincentHerring:  return "VincentHerring"
        case .jimmyHeath:     return "JimmyHeath"
        case .blueMitchell:   return "BlueMitchell"
        case .billWatrous:    return "BillWatrous"
        case .wardellGray:   return "WardellGray"
        case .kennyGarrett:  return "KennyGarrett"
        case .nickBrignola:  return "NickBrignola"
        case .lesterYoung:   return "LesterYoung"
        case .cliffordBrown: return "CliffordBrown"
        case .cedarWalton:   return "CedarWalton"
        case .joeLovano:     return "JoeLovano"
        case .richPerry:     return "RichPerry"
        case .combination, .greatMoments: return ""    // [LSTM P2] LSTM 无文法文件
        }
    }

    // [P2] 付费大师文法集合（9 位）：合并后付费判定从「组 = Master」改为「具体语法属于本集合」。
    //   3 个免费基础语法（chordExercise / colorTone / Lick）与两个 LSTM 模型不在本集合（Learning 整组另判）。
    static let paidGrammarTypes: Set<ImproAlgorithmType> = [
        .LeeMorgan, .charlieParker, .billEvans, .joePass,
        .cannonballAdderley, .chetBaker, .johnColtrane, .milesDavis, .redGarland,
        .artPepper, .budPowell, .wayneShorter,
        .sonnyRollins, .wesMontgomery, .dizzyGillespie,
        .stanGetz, .freddieHubbard, .joeHenderson, .dexterGordon,
        .gerryMulligan, .tommyFlanagan, .jjJohnson,
        .jackieMcLean, .kennyBarron, .patMartino, .artFarmer,
        .woodyShaw, .warneMarsh, .kennyBurrell, .bobBerg,
        .daveLiebman, .kennyDorham, .tomHarrell, .grantGreen,
        .royHargrove, .oliverNelson, .keithJarrrett, .georgeColeman,
        .bobBrookmeyer, .vincentHerring, .jimmyHeath, .blueMitchell,
        .billWatrous, .wardellGray,
        .colemanHawkins, .tomHarrellWaltzes,
        .kennyGarrett, .nickBrignola, .lesterYoung, .cliffordBrown,
        .cedarWalton, .joeLovano, .richPerry
    ]
    /// 是否为付费大师文法（Grammar 合并组逐行加锁 / 付费墙统一判据）
    var isPaidGrammar: Bool { Self.paidGrammarTypes.contains(self) }

    /// 乐器分组名（nil = Basic 组，不折叠、平铺在最前）
    var instrumentGroup: String? {
        switch self {
        case .chordExercise, .colorTone, .Lick: return nil
        case .billEvans, .budPowell, .tommyFlanagan, .kennyBarron, .keithJarrrett, .redGarland, .cedarWalton:
            return "Piano"
        case .joePass, .wesMontgomery, .patMartino, .grantGreen, .kennyBurrell:
            return "Guitar"
        case .charlieParker, .cannonballAdderley, .artPepper, .jackieMcLean, .vincentHerring, .kennyGarrett:
            return "Alto Sax"
        case .johnColtrane, .wayneShorter, .sonnyRollins, .stanGetz, .joeHenderson,
             .dexterGordon, .warneMarsh, .oliverNelson, .georgeColeman, .jimmyHeath,
             .wardellGray, .bobBerg, .daveLiebman, .colemanHawkins,
             .lesterYoung, .joeLovano, .richPerry:
            return "Tenor Sax"
        case .LeeMorgan, .dizzyGillespie, .freddieHubbard, .artFarmer, .woodyShaw,
             .kennyDorham, .royHargrove, .blueMitchell, .chetBaker, .milesDavis, .cliffordBrown:
            return "Trumpet"
        case .jjJohnson, .bobBrookmeyer, .billWatrous:
            return "Trombone"
        case .gerryMulligan, .tomHarrell, .tomHarrellWaltzes, .nickBrignola:
            return "Other"
        case .combination, .greatMoments: return nil
        }
    }

    /// 该语法对应的 Solo 主音色（调音台第一轨 / 生成 solo 联动）。
    /// Other 按具体大师精确映射；其余按乐器组；Basic 与 LSTM 默认 tenorSax 保持现状听感。
    var soloInstrument: SoloInstrument {
        switch self {
        // Other 精确处理
        case .gerryMulligan, .nickBrignola:
            return .baritoneSax
        case .tomHarrell, .tomHarrellWaltzes:
            return .trumpet
        // 6 个乐器组
        case .billEvans, .budPowell, .tommyFlanagan, .kennyBarron,
             .keithJarrrett, .redGarland, .cedarWalton:
            return .piano
        case .joePass, .wesMontgomery, .patMartino, .grantGreen, .kennyBurrell:
            return .guitar
        case .charlieParker, .cannonballAdderley, .artPepper,
             .jackieMcLean, .vincentHerring, .kennyGarrett:
            return .altoSax
        case .johnColtrane, .wayneShorter, .sonnyRollins, .stanGetz, .joeHenderson,
             .dexterGordon, .warneMarsh, .oliverNelson, .georgeColeman, .jimmyHeath,
             .wardellGray, .bobBerg, .daveLiebman, .colemanHawkins,
             .lesterYoung, .joeLovano, .richPerry:
            return .tenorSax
        case .LeeMorgan, .dizzyGillespie, .freddieHubbard, .artFarmer, .woodyShaw,
             .kennyDorham, .royHargrove, .blueMitchell, .chetBaker,
             .milesDavis, .cliffordBrown:
            return .trumpet
        case .jjJohnson, .bobBrookmeyer, .billWatrous:
            return .trombone
        // Basic（instrumentGroup nil）与 LSTM：默认 tenorSax
        case .chordExercise, .colorTone, .Lick, .combination, .greatMoments:
            return .tenorSax
        }
    }

    /// 按固定乐器分组顺序排列 options（Basic 在前，乐器组折叠）
    static func groupedOptions(_ options: [ImproAlgorithmType]) -> [OptionGroup] {
        let basics = options.filter { $0.instrumentGroup == nil }
        let masters = options.filter { $0.instrumentGroup != nil }
        let groups = Dictionary(grouping: masters) { $0.instrumentGroup! }
        let order = ["Piano", "Guitar", "Alto Sax", "Tenor Sax", "Trumpet", "Trombone", "Other"]
        var result: [OptionGroup] = []
        if !basics.isEmpty { result.append(OptionGroup(id: "Basic", displayName: nil, items: basics)) }
        for name in order {
            if let items = groups[name] {
                result.append(OptionGroup(id: name, displayName: name, items: items.sorted { $0.rawValue < $1.rawValue }))
            }
        }
        return result
    }
}

/// 下拉分组单元（Basic 组 displayName 为 nil，不折叠）
struct OptionGroup: Identifiable {
    let id: String
    let displayName: String?
    let items: [ImproAlgorithmType]
}
