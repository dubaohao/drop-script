import Foundation

/// 一次迁移的结果，供界面提示与问题排查
public struct MigrationResult: Sendable, Equatable {
    /// 迁移前生成的备份目录；没有需要迁移的内容时为 nil
    public let backupURL: URL?
    /// 复制到 iCloud 的书 ID
    public let copiedBooks: [BookID]
    /// 复制到 iCloud 的收件箱文件数
    public let copiedInboxFiles: Int
    /// 复制失败的条目描述，全部成功时为空
    public let failures: [String]

    /// 是否真的复制了内容
    public var didMigrate: Bool { !copiedBooks.isEmpty || copiedInboxFiles > 0 }

    /// 构造迁移结果
    public init(
        backupURL: URL? = nil,
        copiedBooks: [BookID] = [],
        copiedInboxFiles: Int = 0,
        failures: [String] = []
    ) {
        self.backupURL = backupURL
        self.copiedBooks = copiedBooks
        self.copiedInboxFiles = copiedInboxFiles
        self.failures = failures
    }
}

/// 把本地书稿迁移到新的存储根（通常是 iCloud 容器的 Documents）。
///
/// 规则：
/// - 只复制目标根里不存在的书与收件箱文件，绝不覆盖目标根已有内容；
/// - 迁移前先把本地根整体复制到派生数据目录下的 `MigrationBackups/<时间戳>/`；
/// - 幂等：重复执行时没有可复制内容，不会生成新备份。
public struct StorageMigrator: Sendable {
    /// 创建迁移器
    public init() {}

    /// 执行迁移
    /// - Parameters:
    ///   - local: 当前本地路径布局
    ///   - cloud: 目标路径布局（iCloud）
    ///   - now: 当前时间，用于备份目录命名，测试可注入
    /// - Returns: 迁移结果；备份失败时不会迁移任何内容
    @discardableResult
    public func migrateIfNeeded(
        from local: Paths,
        to cloud: Paths,
        now: Date = Date()
    ) -> MigrationResult {
        let fileManager = FileManager.default
        let localBooks = directories(in: local.booksDirectory)
        let localInbox = markdownFiles(in: local.inboxDirectory)

        let existingBookIDs = Set(directories(in: cloud.booksDirectory).map(\.lastPathComponent))
        let existingInboxNames = Set(markdownFiles(in: cloud.inboxDirectory).map(\.lastPathComponent))

        let booksToCopy = localBooks.filter { !existingBookIDs.contains($0.lastPathComponent) }
        let inboxToCopy = localInbox.filter { !existingInboxNames.contains($0.lastPathComponent) }

        guard !booksToCopy.isEmpty || !inboxToCopy.isEmpty else {
            // 没有可迁移内容：保持幂等，也不生成空备份
            return MigrationResult()
        }

        guard let backupURL = makeBackup(of: local, now: now) else {
            // 备份失败时不冒险搬运，避免出现「原位置被删、新位置不完整」
            return MigrationResult(failures: ["迁移前备份失败，已取消迁移"])
        }

        var copiedBooks: [BookID] = []
        var failures: [String] = []

        for source in booksToCopy {
            let destination = cloud.booksDirectory
                .appending(path: source.lastPathComponent, directoryHint: .isDirectory)
            do {
                try fileManager.createDirectory(at: cloud.booksDirectory, withIntermediateDirectories: true)
                try fileManager.copyItem(at: source, to: destination)
                copiedBooks.append(BookID(source.lastPathComponent))
            } catch {
                failures.append("书 \(source.lastPathComponent)：\(error.localizedDescription)")
            }
        }

        var copiedInbox = 0
        for source in inboxToCopy {
            let destination = cloud.inboxDirectory.appending(path: source.lastPathComponent)
            do {
                try fileManager.createDirectory(at: cloud.inboxDirectory, withIntermediateDirectories: true)
                try fileManager.copyItem(at: source, to: destination)
                copiedInbox += 1
            } catch {
                failures.append("收件箱 \(source.lastPathComponent)：\(error.localizedDescription)")
            }
        }

        return MigrationResult(
            backupURL: backupURL,
            copiedBooks: copiedBooks.sorted { $0.rawValue < $1.rawValue },
            copiedInboxFiles: copiedInbox,
            failures: failures
        )
    }

    // MARK: - 私有

    /// 列出目录下的子目录；目录不存在时返回空数组
    private func directories(in url: URL) -> [URL] {
        let fileManager = FileManager.default
        guard fileManager.fileExists(atPath: url.path(percentEncoded: false)) else { return [] }
        let urls = (try? fileManager.contentsOfDirectory(
            at: url,
            includingPropertiesForKeys: [.isDirectoryKey],
            options: [.skipsHiddenFiles]
        )) ?? []
        return urls.filter { (try? $0.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true }
    }

    /// 列出目录下的 Markdown 文件，跳过冲突副本与隐藏的 iCloud 占位文件
    private func markdownFiles(in url: URL) -> [URL] {
        let fileManager = FileManager.default
        guard fileManager.fileExists(atPath: url.path(percentEncoded: false)) else { return [] }
        let urls = (try? fileManager.contentsOfDirectory(
            at: url,
            includingPropertiesForKeys: nil,
            options: [.skipsHiddenFiles]
        )) ?? []
        return urls.filter { $0.pathExtension == "md" && !ConflictNaming.isConflictFile($0) }
    }

    /// 把本地根整体复制到派生数据目录下的备份目录，返回备份位置
    private func makeBackup(of local: Paths, now: Date) -> URL? {
        let fileManager = FileManager.default
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = .current
        formatter.dateFormat = "yyyyMMdd-HHmmss"

        let backupRoot = local.derivedRoot.appending(path: "MigrationBackups", directoryHint: .isDirectory)
        let stamp = formatter.string(from: now)

        var destination = backupRoot.appending(path: stamp, directoryHint: .isDirectory)
        var suffix = 2
        while fileManager.fileExists(atPath: destination.path(percentEncoded: false)) {
            destination = backupRoot.appending(path: "\(stamp)-\(suffix)", directoryHint: .isDirectory)
            suffix += 1
        }

        do {
            try fileManager.createDirectory(at: backupRoot, withIntermediateDirectories: true)
            try fileManager.copyItem(at: local.root, to: destination)
            return destination
        } catch {
            return nil
        }
    }
}
