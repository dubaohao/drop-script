import Foundation

/// 原子写入工具：先写临时文件再整体替换，避免崩溃或断电留下半截文件
public enum AtomicWriter {
    /// 以原子方式写入二进制数据
    public static func write(_ data: Data, to url: URL) throws {
        let directory = url.deletingLastPathComponent()
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try data.write(to: url, options: .atomic)
    }

    /// 以 UTF-8 原子方式写入字符串
    public static func write(_ string: String, to url: URL) throws {
        guard let data = string.data(using: .utf8) else {
            throw CocoaError(.fileWriteInapplicableStringEncoding)
        }
        try write(data, to: url)
    }
}
