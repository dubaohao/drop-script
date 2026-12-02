import Foundation

/// 用户内容当前的落盘位置类型
public enum StorageKind: String, Sendable, Equatable {
    /// 本机本地目录
    case local
    /// iCloud Drive 容器
    case iCloud
}

/// iCloud 不可用的原因，用于向用户解释为什么降级到本地
public enum CloudUnavailableReason: String, Sendable, Equatable, Error {
    /// 未登录 iCloud
    case notSignedIn
    /// 已登录但本应用未获得 iCloud Drive 能力（未签名或未开启）
    case disabled
    /// 容器暂时不可用
    case unavailable
    /// 本地书稿迁移失败，为避免书稿「消失」而降级
    case migrationFailed

    /// 面向用户的中文说明
    public var localizedDescription: String {
        switch self {
        case .notSignedIn: return "未登录 iCloud，已使用本地存储"
        case .disabled: return "iCloud Drive 未对本应用开启，已使用本地存储"
        case .unavailable: return "iCloud 暂时不可用，已使用本地存储"
        case .migrationFailed: return "本地书稿迁移失败，已使用本地存储"
        }
    }
}

/// 本次启动解析出的存储位置
public struct StorageLocation: Sendable, Equatable {
    /// 位置类型
    public let kind: StorageKind
    /// 与位置类型对应的路径布局
    public let paths: Paths
    /// iCloud 正常时为 nil；降级到本地时是给用户看的原因
    public let fallbackReason: String?

    /// 构造存储位置
    public init(kind: StorageKind, paths: Paths, fallbackReason: String? = nil) {
        self.kind = kind
        self.paths = paths
        self.fallbackReason = fallbackReason
    }
}

/// iCloud 容器查询抽象。
/// 真实实现会阻塞，因此接口设计成异步；测试可以注入假实现，不需要真实登录 iCloud。
public protocol UbiquityContainerProviding: Sendable {
    /// 返回 iCloud 容器的 Documents 目录，失败时给出降级原因
    func cloudDocumentsDirectory() async -> Result<URL, CloudUnavailableReason>
}

/// 基于 `FileManager` 的真实 iCloud 容器实现
public struct ICloudContainer: UbiquityContainerProviding {
    /// 与 project.yml、entitlements 中保持一致的容器标识
    public static let containerIdentifier = "iCloud.com.dubaohao.dropscript"

    /// 创建 iCloud 容器查询器
    public init() {}

    /// 在后台线程查询 ubiquity 容器，避免阻塞主线程
    public func cloudDocumentsDirectory() async -> Result<URL, CloudUnavailableReason> {
        await withCheckedContinuation { continuation in
            DispatchQueue.global(qos: .utility).async {
                let fileManager = FileManager.default
                guard let container = fileManager.url(
                    forUbiquityContainerIdentifier: Self.containerIdentifier
                ) else {
                    // 区分「没登录」与「登录了但没给能力」，降级提示更准确
                    let reason: CloudUnavailableReason = fileManager.ubiquityIdentityToken == nil
                        ? .notSignedIn
                        : .disabled
                    continuation.resume(returning: .failure(reason))
                    return
                }

                let documents = container.appending(path: "Documents", directoryHint: .isDirectory)
                continuation.resume(returning: .success(documents))
            }
        }
    }
}

/// 启动装配结果：使用哪个根、以及是否发生了迁移
public struct StorageSetup: Sendable, Equatable {
    /// 解析出的存储位置
    public let location: StorageLocation
    /// 首次启用 iCloud 时的迁移结果；降级本地时为 nil
    public let migration: MigrationResult?

    /// 构造装配结果
    public init(location: StorageLocation, migration: MigrationResult? = nil) {
        self.location = location
        self.migration = migration
    }
}

/// 启动时决定书稿存放在 iCloud 还是本地。
/// iCloud 可用时先把本地旧书稿迁移过去；不可用时降级本地，保证 App 一定能打开。
public struct StorageBootstrapper: Sendable {
    private let localPaths: Paths
    private let cloud: UbiquityContainerProviding
    private let migrator: StorageMigrator

    /// 用本地路径布局与 iCloud 查询器构造启动装配器
    /// - Parameters:
    ///   - localPaths: 降级时使用的本地路径布局
    ///   - cloud: iCloud 容器查询器，测试可注入
    ///   - migrator: 本地到 iCloud 的迁移器
    public init(
        localPaths: Paths,
        cloud: UbiquityContainerProviding = ICloudContainer(),
        migrator: StorageMigrator = StorageMigrator()
    ) {
        self.localPaths = localPaths
        self.cloud = cloud
        self.migrator = migrator
    }

    /// 解析本次启动的存储位置：iCloud 可用则迁移并返回云端根，否则降级为本地根
    public func bootstrap() async -> StorageSetup {
        switch await cloud.cloudDocumentsDirectory() {
        case .success(let documents):
            // 派生数据（快照、索引）永远留在本机，因此继续用本地 derivedRoot
            let cloudPaths = Paths(root: documents, derivedRoot: localPaths.derivedRoot)
            let migration = migrator.migrateIfNeeded(from: localPaths, to: cloudPaths)

            // 迁移只要有失败就不切到云端，否则用户会以为书稿丢了
            if !migration.failures.isEmpty {
                let location = StorageLocation(
                    kind: .local,
                    paths: localPaths,
                    fallbackReason: CloudUnavailableReason.migrationFailed.localizedDescription
                )
                return StorageSetup(location: location, migration: migration)
            }

            let location = StorageLocation(kind: .iCloud, paths: cloudPaths)
            return StorageSetup(location: location, migration: migration)

        case .failure(let reason):
            let location = StorageLocation(
                kind: .local,
                paths: localPaths,
                fallbackReason: reason.localizedDescription
            )
            return StorageSetup(location: location)
        }
    }
}
