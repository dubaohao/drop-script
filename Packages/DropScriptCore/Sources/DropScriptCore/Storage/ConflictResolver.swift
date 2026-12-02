import Foundation

/// 冲突副本的命名规则：`<原名>.conflict-<yyyyMMdd-HHmmss>[-n].<扩展名>`
public enum ConflictNaming {
    /// 判断一个文件是否是冲突副本
    public static func isConflictFile(_ url: URL) -> Bool {
        url.lastPathComponent.contains(".conflict-")
    }
}

/// 一个外来冲突版本的内容
public struct ConflictVersion: Sendable, Equatable {
    /// 该版本最后修改时间
    public let modifiedAt: Date
    /// 该版本的完整文件内容
    public let data: Data

    /// 构造冲突版本
    public init(modifiedAt: Date, data: Data) {
        self.modifiedAt = modifiedAt
        self.data = data
    }
}

/// 冲突版本来源抽象。
/// 真实实现读 `NSFileVersion`；测试可以注入手工构造的版本，不依赖真实 iCloud。
public protocol ConflictVersionSource: Sendable {
    /// 读取某个文件尚未处理的冲突版本，并把它们标记为已处理，避免重复归档
    func consumeOtherVersions(of url: URL) throws -> [ConflictVersion]
}

/// 基于 `NSFileVersion` 的真实实现，只对 iCloud 文件有实际内容；本地文件返回空
public struct NSFileVersionConflictSource: ConflictVersionSource {
    /// 创建 NSFileVersion 来源
    public init() {}

    /// 读取未解决的冲突版本内容，并逐个标记为已解决
    public func consumeOtherVersions(of url: URL) throws -> [ConflictVersion] {
        let versions = NSFileVersion.unresolvedConflictVersionsOfItem(at: url) ?? []
        var result: [ConflictVersion] = []

        for version in versions {
            defer { version.isResolved = true }
            let data = try Data(contentsOf: version.url)
            result.append(ConflictVersion(modifiedAt: version.modificationDate ?? Date(), data: data))
        }
        return result
    }
}

/// 把 iCloud 冲突版本另存为独立文件，绝不覆盖或自动合并当前正文
public struct ConflictResolver: Sendable {
    private let source: ConflictVersionSource

    /// 用冲突版本来源构造解析器
    public init(source: ConflictVersionSource = NSFileVersionConflictSource()) {
        self.source = source
    }

    /// 归档某个文件的所有冲突版本，返回生成的冲突副本路径
    /// - Parameters:
    ///   - url: 被冲突的文件
    ///   - now: 当前时间，用于副本命名，测试可注入
    @discardableResult
    public func archiveConflicts(of url: URL, now: Date = Date()) throws -> [URL] {
        let versions = try source.consumeOtherVersions(of: url)
        guard !versions.isEmpty else { return [] }

        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = .current
        formatter.dateFormat = "yyyyMMdd-HHmmss"
        let stamp = formatter.string(from: now)

        var archived: [URL] = []
        for version in versions {
            let destination = uniqueConflictURL(for: url, stamp: stamp)
            try AtomicWriter.write(version.data, to: destination)
            archived.append(destination)
        }
        return archived
    }

    /// 生成不会覆盖已有文件的冲突副本路径
    private func uniqueConflictURL(for url: URL, stamp: String) -> URL {
        let directory = url.deletingLastPathComponent()
        let base = url.deletingPathExtension().lastPathComponent
        let ext = url.pathExtension
        var index = 1

        while true {
            let suffix = index == 1 ? "" : "-\(index)"
            let name = ext.isEmpty
                ? "\(base).conflict-\(stamp)\(suffix)"
                : "\(base).conflict-\(stamp)\(suffix).\(ext)"
            let candidate = directory.appending(path: name)
            if !FileManager.default.fileExists(atPath: candidate.path(percentEncoded: false)) {
                return candidate
            }
            index += 1
        }
    }
}
