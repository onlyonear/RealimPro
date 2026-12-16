import SwiftUI
import UniformTypeIdentifiers

/// [M-E1a] 系统“存到文件”使用的 MIDI FileDocument。
/// 不假设存在 `UTType.musicXML`；MIDI 也用扩展名显式构造，避免 SDK 符号差异。
struct ExportMIDIDocument: FileDocument {
    static var readableContentTypes: [UTType] { [midiType] }

    static var midiType: UTType {
        UTType(filenameExtension: "mid") ?? .data
    }

    let data: Data

    init(data: Data) {
        self.data = data
    }

    init(configuration: ReadConfiguration) throws {
        guard let contents = configuration.file.regularFileContents else {
            throw CocoaError(.fileReadCorruptFile)
        }
        data = contents
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }
}
