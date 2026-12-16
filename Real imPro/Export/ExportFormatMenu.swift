import SwiftUI

/// [M-E1b] 顶栏导出格式菜单（替代 M-E1a 的单一 MIDI 按钮）。
///
/// 布局红线：label 仍是同一个 44×44 命中框、同一个 `square.and.arrow.up`
/// 线性图标与 -1pt 光学上移；不新增顶栏宽度、不改 trailing 常量。
/// MIDI / MusicXML 任一生成中都显示 busy 并禁用，防止重入。
struct ExportFormatMenu: View {
    let enabled: Bool
    let midiBusy: Bool
    let xmlBusy: Bool
    let onMIDI: () -> Void
    let onMusicXML: () -> Void

    private var anyBusy: Bool { midiBusy || xmlBusy }

    var body: some View {
        Group {
            if anyBusy {
                ProgressView()
                    .controlSize(.small)
                    .frame(width: 44, height: 44)
            } else {
                Menu {
                    Button(action: onMIDI) {
                        Label("MIDI (Piano/Bass/Drums)", systemImage: "pianokeys")
                    }
                    Button(action: onMusicXML) {
                        Label("MusicXML (Melody + Chords)", systemImage: "music.note.list")
                    }
                } label: {
                    Image(systemName: "square.and.arrow.up")
                        .font(.title3)
                        // 与 M-E1a 验收态一致的 1pt 光学上移；只移动 glyph 像素。
                        .offset(y: -1)
                        .foregroundColor(enabled ? .secondary : .gray)
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
            }
        }
        .disabled(!enabled || anyBusy)
    }
}
