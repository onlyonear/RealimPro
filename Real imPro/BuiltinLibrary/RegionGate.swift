//
//  RegionGate.swift
//  Real imPro
//
//  按 App Store 商店区（storefront）决定内置曲库可见范围。
//  纯离线：SKStorefront 为系统本地 API，不联网、不读隐私数据、不上报。
//
//  五法域（法务分档，保护期均自作者去世次年元旦起算）：
//  - us      ：美国，看首次发表年（≤1930 已 PD），本库全部可见。
//  - term70  ：去世 +70（解禁 = death+71）。欧盟/英/瑞士/挪威/日/韩/澳/以/土。
//  - term60  ：去世 +60（解禁 = death+61）。印度。
//  - term50  ：去世 +50（解禁 = death+51）。中国大陆/香港/南非/埃及/泰/马来/新西兰。
//  - unknown ：拿不到或规则存疑，仅显示 global。
//

import Foundation
import StoreKit

enum RegionGate {

    /// 法域分档
    enum Tier {
        case us, term70, term60, term50, unknown

        /// 对应 regionUnlock 字典里的键；美国/存疑不参与年限表
        var unlockKey: String? {
            switch self {
            case .term70: return "t70"
            case .term60: return "t60"
            case .term50: return "t50"
            case .us, .unknown: return nil
            }
        }
    }

    // MARK: 当前法域识别

    /// 当前设备/账号所在法域。
    /// 优先级：SKPaymentQueue.storefront（三字母 ISO）> Locale（两字母）> unknown。
    static var currentTier: Tier {
        var code: String? = SKPaymentQueue.default().storefront?.countryCode
        if let c = code, let t = tier(for: c) { return t }
        if let region = Locale.current.region?.identifier, let t = tier(for: region) { return t }
        return .unknown
    }

    /// 国家码（两字母或三字母，统一大写）→ 法域
    static func tier(for rawCode: String) -> Tier? {
        let c = rawCode.uppercased()
        if countryTerm70.contains(c) { return .term70 }
        if countryTerm60.contains(c) { return .term60 }
        if countryTerm50.contains(c) { return .term50 }
        if c == "US" || c == "USA" { return .us }
        return nil
    }

    /// 兼容旧逻辑：当前是否美国 storefront
    static var isUSStorefront: Bool { currentTier == .us }

    // MARK: 可见性判定

    /// 某首内置歌在当前法域是否应显示。
    /// - Parameters:
    ///   - regionTag: 基础分档 "global" / "usChina" / "usOnly"（缺省 global）
    ///   - regionUnlock: 各法域解禁日字典（新数据，权威）
    ///   - legacyUnlockDate: 旧单字段解禁日（容错）
    static func isVisible(regionTag tag: String?,
                          regionUnlock: [String: String]?,
                          legacyUnlockDate: String?) -> Bool {
        isVisible(tier: currentTier, regionTag: tag,
                  regionUnlock: regionUnlock, legacyUnlockDate: legacyUnlockDate)
    }

    /// 核心判定（可注入 tier，便于离线验证五法域；逻辑与现网入口一致）
    static func isVisible(tier: Tier,
                          regionTag tag: String?,
                          regionUnlock: [String: String]?,
                          legacyUnlockDate: String?) -> Bool {
        // 美国：本库首演全 ≤1930，全部可见
        if tier == .us { return true }

        // 存疑法域：仅 global 可见（保守，宁漏勿误）
        if tier == .unknown {
            return (tag ?? "global").lowercased() == "global"
        }

        // term70 / term60 / term50
        guard let key = tier.unlockKey else { return false }

        // 新数据：regionUnlock 权威
        if let ru = regionUnlock, !ru.isEmpty {
            if let dateStr = ru[key] {
                guard let d = parse(dateStr) else { return false }
                return d <= Date()
            }
            // 该法域不在限制表 → 已解禁，可见
            return true
        }

        // 旧数据兜底：按 regionTag + 旧 unlockDate
        let base = (tag ?? "global").lowercased()
        if base == "global" { return true }
        if let legacy = legacyUnlockDate, let d = parse(legacy), d <= Date() { return true }
        return false
    }

    // MARK: 私有

    private static func parse(_ s: String?) -> Date? {
        guard let s else { return nil }
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = TimeZone(identifier: "UTC")
        f.dateFormat = "yyyy-MM-dd"
        return f.date(from: s)
    }

    // MARK: 国家码表（两字母/三字母，统一大写）

    /// term70：欧盟 27 国 + 英国、瑞士、挪威、日本、韩国、澳大利亚、以色列、土耳其
    private static let countryTerm70: Set<String> = [
        // 欧盟（两字母 / 三字母）
        "AT","AUT","BE","BEL","BG","BGR","HR","HRV","CY","CYP","CZ","CZE",
        "DK","DNK","EE","EST","FI","FIN","FR","FRA","DE","DEU","GR","GRC",
        "HU","HUN","IE","IRL","IT","ITA","LV","LVA","LT","LTU","LU","LUX",
        "MT","MLT","NL","NLD","PL","POL","PT","PRT","RO","ROU","SK","SVK",
        "SI","SVN","ES","ESP","SE","SWE",
        // 其他 term70
        "GB","GBR","CH","CHE","NO","NOR","JP","JPN","KR","KOR",
        "AU","AUS","IL","ISR","TR","TUR"
    ]

    /// term60：印度
    private static let countryTerm60: Set<String> = ["IN", "IND"]

    /// term50：中国大陆、香港、南非、埃及、泰国、马来西亚、新西兰
    private static let countryTerm50: Set<String> = [
        "CN","CHN","HK","HKG","ZA","ZAF","EG","EGY",
        "TH","THA","MY","MYS","NZ","NZL"
    ]
}
