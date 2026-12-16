import SwiftUI
import UniformTypeIdentifiers

/// [M-E1b] 导出文件 UTI/扩展名的唯一来源。
/// `.musicxml` 显式构造，避免被系统存成 `.xml` 或追加异常扩展名；
/// `FileDocument` 与 `.fileExporter(contentType:)` 共用同一常量。
enum ExportFileTypes {
    static let musicXML: UTType =
        UTType(filenameExtension: "musicxml") ?? UTType.xml
}

/// [M-E1b] 系统“存到文件”使用的 MusicXML FileDocument。
struct ExportMusicXMLDocument: FileDocument {
    static var readableContentTypes: [UTType] { [ExportFileTypes.musicXML] }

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
