import Foundation

/// 章节快照的摘要信息
public struct SnapshotMeta: Identifiable, Hashable, Sendable {
    public let id: SnapshotID
    /// 快照创建时间
    public let createdAt: Date
    /// 生成快照时章节的 revision
    public let revision: Int
    /// 快照正文的字数
    public let wordCount: Int
    /// 正文首行的预览片段
    public let preview: String

    /// 创建快照摘要
    public init(id: SnapshotID, createdAt: Date, revision: Int, wordCount: Int, preview: String) {
        self.id = id
        self.createdAt = createdAt
        self.revision = revision
        self.wordCount = wordCount
        self.preview = preview
    }
}
