import Foundation

/// C13-Restore：冷启动 Solo 乐器 / Grammar 选择恢复的唯一裁决入口（专题 13）。
///
/// 设计约束（外审 r1）：
/// - 不调用 `ImproAlgorithmType.getStrategyInstance()`——该工厂会创建 `GrammarStrategy`
///   并立即读取、解析 `.rules` 文件；启动裁决（可能在 `JazzMidiPlayer.init` 内）不得引入该 IO。
/// - 本类型只做 UserDefaults 读取、raw 枚举构造、无 IO 谓词与乐器映射；
///   `SoloInstrument.soloInstrument` 与 `SoloistResourceDirectory` 均为纯静态数据。
enum SoloInstrumentStartup {
    /// 上次 Grammar 组算法 rawValue（仅存可作为 Grammar 的算法；Learning 模型不写）。
    static let grammarAlgorithmKey = "lastGrammarAlgorithmRaw"

    // MARK: - Grammar 可持久化判定（无副作用）

    /// 是否为可记忆的 Grammar 组算法。
    ///
    /// Learning 的 `combination` / `greatMoments` 走 LSTM、无 Grammar 策略与 `.rules`，
    /// 显式排除；其余（基础三件、全部大师、Waltzes 等）均为 Grammar 算法。
    /// 未来新增非 Grammar case 时，因 `default` 兜底编译器不会强制补全，需同步检查本谓词。
    static func isPersistableGrammar(_ algo: ImproAlgorithmType) -> Bool {
        switch algo {
        case .combination, .greatMoments:
            return false
        default:
            return true
        }
    }

    // MARK: - Grammar raw 恢复

    /// 读取并校验上次 Grammar 算法：raw 可解析且属于可持久化 Grammar；否则返回 nil。
    /// 不创建 GrammarStrategy、不触发 `.rules` 文件读取。
    static func storedGrammarAlgorithm(
        defaults: UserDefaults = .standard
    ) -> ImproAlgorithmType? {
        guard let raw = defaults.string(forKey: grammarAlgorithmKey),
              let algo = ImproAlgorithmType(rawValue: raw),
              isPersistableGrammar(algo)
        else {
            return nil
        }
        return algo
    }

    // MARK: - 纯裁决

    /// 启动乐器优先级：
    /// 启用中的 Soloist（资源可解析）→ Grammar 大师/基础语法乐器 → Tenor。
    /// 调用方负责把资源名 / 算法解析为乐器；nil 表示该来源不可用。
    /// 与运行时 `onChange(of: useSoloistEnabled)` 的口径保持一致。
    static func resolve(
        soloistEnabled: Bool,
        soloistInstrument: SoloInstrument?,
        grammarInstrument: SoloInstrument?
    ) -> SoloInstrument {
        if soloistEnabled, let soloistInstrument {
            return soloistInstrument
        }
        if let grammarInstrument {
            return grammarInstrument
        }
        return .tenorSax
    }

    // MARK: - 组合 UserDefaults 的一次性启动结果

    /// 直接读已知持久化键计算启动乐器，避免依赖 SwiftUI `@AppStorage` 包装器初始化顺序；
    /// 可在根视图 `@State` 初值与 `JazzMidiPlayer.init` 中重复调用（幂等、无副作用）。
    static func initialInstrument(
        defaults: UserDefaults = .standard
    ) -> SoloInstrument {
        let soloistEnabled = defaults.bool(forKey: FaithfulSettings.enabledKey)

        let resourceName = defaults.string(
            forKey: SoloistResourceDirectory.selectedResourceKey
        ) ?? SoloistResourceDirectory.defaultResource

        let soloistInstrument = SoloistResourceDirectory
            .descriptor(for: resourceName)?
            .fallbackAlgorithm
            .soloInstrument

        let grammarInstrument = storedGrammarAlgorithm(defaults: defaults)?
            .soloInstrument

        return resolve(
            soloistEnabled: soloistEnabled,
            soloistInstrument: soloistInstrument,
            grammarInstrument: grammarInstrument
        )
    }
}
