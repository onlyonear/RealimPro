// 自动生成, 请勿手改。来源: p30_analysis/authority_table.json (md5 182bf5dab79953d79d2813dbf80ac1ff)
// P30-1a 族查询权威表：仅族字段；20 条 spell/取音数据留 P30-2。
// 归一复用 ChordQuality.canonicalize，本表不复制去根/别名正则。
import Foundation

/// 族查询权威覆盖（白名单 23 规范后缀 → Java 对齐族）。
/// 开关关闭时 family(forChordName:) 返回 nil，调用方回退现有推断。
enum ChordFamilyAuthority {
    /// 族查询开关（内部开关，不进设置界面）。默认开（P30-1a/1b 翻 true hunk）；稳定一轮后删除开关。
    static var familyAuthorityEnabled: Bool = true
    /// 着色链开关（内部开关，不进设置界面）。与族查询开关独立、互不拦截；默认开。
    static var colorAuthorityEnabled: Bool = true

    /// 规范后缀 → Swift 族。
    static let table: [String: ChordFamily] = [
        "+add#9": .augmented,
        "11": .sus,
        "13sus4": .sus,
        "4": .sus,
        "7#5sus4": .sus,
        "7sus4": .sus,
        "7sus4b9": .sus,
        "7sus4b9b13": .sus,
        "9sus4": .sus,
        "M7#5": .augmented,
        "M7#5sus4": .augmented,
        "M9#5": .augmented,
        "M9#5sus4": .augmented,
        "Mb6": .major,
        "Msus2": .major,
        "m#5": .minor,
        "m11#5": .minor,
        "m7#5": .minor,
        "m9#5": .minor,
        "madd4": .minor,
        "mb6b9": .minor,
        "oM7": .diminished,
        "sus24": .major
    ]

    /// 族查询包装入口（守 familyAuthorityEnabled，1a ② 链用）；未命中或开关关闭返回 nil。
    static func family(forChordName name: String) -> ChordFamily? {
        guard familyAuthorityEnabled else { return nil }
        return rawFamily(forChordName: name)
    }

    /// 着色链包装入口（守 colorAuthorityEnabled，1b ①/2457 用）；未命中或开关关返回 nil。
    static func colorFamily(forChordName name: String) -> ChordFamily? {
        guard colorAuthorityEnabled else { return nil }
        return rawFamily(forChordName: name)
    }

    /// 原始查表（无开关守卫），族/着色两个包装入口复用。
    private static func rawFamily(forChordName name: String) -> ChordFamily? {
        let canon = ChordQuality.canonicalize(name)
        let suffix = Self.stripRoot(canon)
        return table[suffix]
    }

    /// 去根音前缀（含升降号），保留规范后缀。
    private static func stripRoot(_ name: String) -> String {
        var i = name.startIndex
        if i < name.endIndex, name[i].isLetter && name[i].isUppercase {
            i = name.index(after: i)
            if i < name.endIndex, name[i] == "#" || name[i] == "b" {
                i = name.index(after: i)
            }
        }
        return String(name[i...])
    }
}
