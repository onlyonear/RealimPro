//
//  BuiltinLickDemoLoader.swift
//  Real imPro
//
//  内置「Lick Collection」demo 文档加载器（随包 JSON，首启幂等播种）。
//
//  设计原则：
//  1. 只引用工程已有类型（LickEditorDocument），不重复定义谱面模型、不改引擎与 solo 算法。
//  2. 数据来自随包编译的 builtin_lick_demos.json（离线管线已过 P1 契约校验：调号/拍号/
//     音符/休止/和弦 tick 序列合规，无越界拍号、无空音符）。
//  3. 文档为可回编草稿：播种进 Lick Store 后，走现有 mapper / adapter / 持久化全链路。
//  4. 仅解码文档条目；不做旋律层重复实现，旋律统一由 LickPlaybackAdapter 现算。
//

import Foundation

enum BuiltinLickDemoLoader {
    static let fileName = "builtin_lick_demos"
    static let fileExtension = "json"

    enum LoadError: Error, LocalizedError {
        case fileMissing(String)
        case decodeFailed(Error)
        case empty

        var errorDescription: String? {
            switch self {
            case .fileMissing(let n):  return "内置 Lick demo 资源缺失：\(n).\(BuiltinLickDemoLoader.fileExtension)"
            case .decodeFailed(let e): return "内置 Lick demo 解析失败：\(e.localizedDescription)"
            case .empty:               return "内置 Lick demo 为空"
            }
        }
    }

    /// 从 Bundle 解码内置 demo 文档数组（默认主 Bundle）。
    static func documents(bundle: Bundle = .main) throws -> [LickEditorDocument] {
        guard let url = bundle.url(forResource: fileName, withExtension: fileExtension) else {
            throw LoadError.fileMissing(fileName)
        }
        let data = try Data(contentsOf: url)
        let decoded: [LickEditorDocument]
        do {
            decoded = try JSONDecoder().decode([LickEditorDocument].self, from: data)
        } catch {
            throw LoadError.decodeFailed(error)
        }
        guard !decoded.isEmpty else { throw LoadError.empty }
        return decoded
    }

    /// 内置 demo 文档 id 集合（供 Sidebar 删除守卫识别，不可删）。
    static var builtinDemoDocumentIDs: Set<UUID> {
        Set((try? documents())?.map { $0.id } ?? [])
    }
}
