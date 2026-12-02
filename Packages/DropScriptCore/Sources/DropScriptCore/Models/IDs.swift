import Foundation

/// 书的唯一标识；同时作为书目录的名称，保证改名不会移动文件
public struct BookID: Hashable, Sendable, Codable, CustomStringConvertible {
    public let rawValue: String

    /// 生成一个新的随机标识
    public init() {
        self.rawValue = UUID().uuidString
    }

    /// 用已有字符串构造标识（读盘时使用）
    public init(_ rawValue: String) {
        self.rawValue = rawValue
    }

    public var description: String { rawValue }

    public init(from decoder: Decoder) throws {
        rawValue = try decoder.singleValueContainer().decode(String.self)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(rawValue)
    }
}

/// 章节的唯一标识；同时作为章节文件名，保证改标题不会移动文件
public struct ChapterID: Hashable, Sendable, Codable, CustomStringConvertible {
    public let rawValue: String

    /// 生成一个新的随机标识
    public init() {
        self.rawValue = UUID().uuidString
    }

    /// 用已有字符串构造标识（读盘时使用）
    public init(_ rawValue: String) {
        self.rawValue = rawValue
    }

    public var description: String { rawValue }

    public init(from decoder: Decoder) throws {
        rawValue = try decoder.singleValueContainer().decode(String.self)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(rawValue)
    }
}

/// 收件箱条目的唯一标识，对应收件箱文件名（不含扩展名）
public struct InboxItemID: Hashable, Sendable, Codable, CustomStringConvertible {
    public let rawValue: String

    /// 用已有字符串构造标识（读盘时使用）
    public init(_ rawValue: String) {
        self.rawValue = rawValue
    }

    public var description: String { rawValue }

    public init(from decoder: Decoder) throws {
        rawValue = try decoder.singleValueContainer().decode(String.self)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(rawValue)
    }
}

/// 章节快照的唯一标识，对应快照文件名
public struct SnapshotID: Hashable, Sendable, Codable, CustomStringConvertible {
    public let rawValue: String

    /// 用快照文件名构造标识
    public init(_ rawValue: String) {
        self.rawValue = rawValue
    }

    public var description: String { rawValue }

    public init(from decoder: Decoder) throws {
        rawValue = try decoder.singleValueContainer().decode(String.self)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(rawValue)
    }
}
