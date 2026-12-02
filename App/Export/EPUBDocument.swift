import SwiftUI
import UniformTypeIdentifiers

/// 交给系统保存面板的 EPUB 文档，只持有一份二进制数据
struct EPUBDocument: FileDocument {
    /// EPUB 的 UTType；系统没有注册时退回按扩展名推断
    static let contentType: UTType = UTType("org.idpf.epub-container")
        ?? UTType(filenameExtension: "epub")
        ?? .data

    static var readableContentTypes: [UTType] { [contentType] }
    static var writableContentTypes: [UTType] { [contentType] }

    /// 完整的 EPUB 字节
    var data: Data

    /// 用已有的 EPUB 数据构造文档
    init(data: Data) {
        self.data = data
    }

    /// 从系统读取的文档初始化
    init(configuration: ReadConfiguration) throws {
        data = configuration.file.regularFileContents ?? Data()
    }

    /// 把数据写回系统保存面板选定的位置
    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }
}
