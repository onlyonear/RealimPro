import Foundation

// JazzMidiPlayer 对 LickPlaybackTransport 的 conformance，由 LickEditorWorkbench 内联
// extension 外移至此（M2 依赖倒置）。协议定义在 LickCollection/LickPlaybackController.swift；
// 主 app 单向补充 conformance，无循环依赖。JazzMidiPlayer 类本体不改，协议成员签名与
// attach/detach、闭包保存/恢复时序（R6）维持现状。
extension JazzMidiPlayer: LickPlaybackTransport {
    func switchInstrument(_ instrument: SoloInstrument) {
        do {
            try switchSoloInstrument(instrument)
        } catch {
            // 与既有 onChange 容错口径一致：记日志、保留旧音色，不向上抛、不改 current*。
            #if DEBUG
            dprint("⚠️ Lick 乐器切换失败: \(error.localizedDescription)")
            #endif
        }
    }
}
