import Foundation

/// 协调器没有回调时使用的内部错误
private enum CoordinatedIOError: Error {
    /// 协调器既没有报错也没有执行访问闭包
    case accessNotPerformed
}

/// 通过 `NSFileCoordinator` 读写书稿文件。
/// iCloud 场景下协调访问会等待占位文件下载；本地文件用同一套接口也没有副作用。
public enum CoordinatedIO {
    /// 协调读取文件二进制内容
    public static func readData(at url: URL) throws -> Data {
        let coordinator = NSFileCoordinator()
        var coordinationError: NSError?
        var result: Result<Data, Error> = .failure(CoordinatedIOError.accessNotPerformed)

        coordinator.coordinate(readingItemAt: url, options: [], error: &coordinationError) { coordinatedURL in
            result = Result { try Data(contentsOf: coordinatedURL) }
        }

        if let coordinationError {
            throw coordinationError
        }
        return try result.get()
    }

    /// 协调读取并解码为 UTF-8 字符串
    public static func readString(at url: URL) throws -> String {
        let data = try readData(at: url)
        guard let text = String(data: data, encoding: .utf8) else {
            throw CocoaError(.fileReadInapplicableStringEncoding)
        }
        return text
    }

    /// 协调写入字符串：在协调器给出的位置做原子替换
    public static func write(_ string: String, to url: URL) throws {
        guard let data = string.data(using: .utf8) else {
            throw CocoaError(.fileWriteInapplicableStringEncoding)
        }
        try write(data, to: url)
    }

    /// 协调写入二进制数据：已存在的文件用替换选项，新文件直接创建
    public static func write(_ data: Data, to url: URL) throws {
        let coordinator = NSFileCoordinator()
        var coordinationError: NSError?
        var writeError: Error?

        let exists = FileManager.default.fileExists(atPath: url.path(percentEncoded: false))
        let options: NSFileCoordinator.WritingOptions = exists ? .forReplacing : []

        coordinator.coordinate(writingItemAt: url, options: options, error: &coordinationError) { coordinatedURL in
            do {
                try AtomicWriter.write(data, to: coordinatedURL)
            } catch {
                writeError = error
            }
        }

        if let coordinationError {
            throw coordinationError
        }
        if let writeError {
            throw writeError
        }
    }
}
