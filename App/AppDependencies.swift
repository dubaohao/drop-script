import Foundation
import DropScriptCore

/// 启动阶段的依赖装配：解析存储位置、执行迁移，再创建存储实现
enum AppDependencies {
    /// 本地书稿的路径布局；iCloud 不可用时直接使用这个根
    static let localPaths = Paths(root: Paths.defaultRoot())

    /// 异步解析本次启动应该使用的存储位置
    static func makeSetup() async -> StorageSetup {
        await StorageBootstrapper(localPaths: localPaths).bootstrap()
    }
}

/// App 级环境：持有存储实现与「iCloud / 本地」状态，供界面展示
@Observable
final class AppEnvironment {
    /// 存储实现，启动解析完成后才有值
    private(set) var store: DocumentStore?
    /// 本次启动的存储位置与迁移结果
    private(set) var setup: StorageSetup?

    /// 解析存储位置并创建文件存储；重复调用不会重复初始化
    @MainActor
    func bootstrap() async {
        guard store == nil else { return }

        let setup = await AppDependencies.makeSetup()
        self.setup = setup
        self.store = FileDocumentStore(paths: setup.location.paths)
    }
}
