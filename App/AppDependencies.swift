import Foundation
import DropScriptCore

/// 进程内共享的依赖容器。
/// 目前只有一个本地文件存储实现，将来切 iCloud 时只改这一处。
enum AppDependencies {
    /// 全局唯一的文档存储
    static let store = FileDocumentStore(paths: Paths(root: Paths.defaultRoot()))
}
