import Foundation

/// CRC32 校验和，ZIP 条目的完整性依赖它
public enum CRC32 {
    /// 256 项查表，首次使用时计算一次
    private static let table: [UInt32] = (0..<256).map { index in
        var value = UInt32(index)
        for _ in 0..<8 {
            value = (value & 1) == 1 ? (0xEDB88320 ^ (value >> 1)) : (value >> 1)
        }
        return value
    }

    /// 计算二进制数据的 CRC32 校验和
    public static func checksum(_ data: Data) -> UInt32 {
        var crc: UInt32 = 0xFFFFFFFF
        for byte in data {
            crc = (crc >> 8) ^ table[Int((crc ^ UInt32(byte)) & 0xFF)]
        }
        return crc ^ 0xFFFFFFFF
    }
}

/// 只做「存储」不做压缩的 ZIP 写入器。
/// EPUB 的 `mimetype` 要求第一个条目且不压缩，因此这里统一 store-only；
/// 书稿正文体积很小，不压缩换来实现简单与可测试性。
public struct ZipArchiveWriter {
    /// 已写入的条目元数据，生成中央目录时使用
    private struct Entry {
        let nameData: Data
        let crc: UInt32
        let size: UInt32
        let offset: UInt32
        let dosTime: UInt16
        let dosDate: UInt16
    }

    private var body = Data()
    private var entries: [Entry] = []

    /// 创建空的 ZIP 写入器
    public init() {}

    /// 追加一个文件；调用顺序即 ZIP 内的顺序
    public mutating func addFile(name: String, data: Data) {
        let nameData = Data(name.utf8)
        let crc = CRC32.checksum(data)
        let size = UInt32(data.count)
        let offset = UInt32(body.count)
        let (dosTime, dosDate) = Self.dosDateTime(Date())

        body.appendUInt32(0x0403_4B50)  // 本地文件头签名
        body.appendUInt16(20)           // 解压所需版本
        body.appendUInt16(0x0800)       // 文件名使用 UTF-8
        body.appendUInt16(0)            // 压缩方式：store
        body.appendUInt16(dosTime)
        body.appendUInt16(dosDate)
        body.appendUInt32(crc)
        body.appendUInt32(size)         // 压缩后大小
        body.appendUInt32(size)         // 原始大小
        body.appendUInt16(UInt16(nameData.count))
        body.appendUInt16(0)            // 扩展字段长度
        body.append(nameData)
        body.append(data)

        entries.append(
            Entry(nameData: nameData, crc: crc, size: size, offset: offset, dosTime: dosTime, dosDate: dosDate)
        )
    }

    /// 生成完整的 ZIP 数据：本地头 + 中央目录 + 目录结束记录
    public func finalized() -> Data {
        var result = body
        let directoryOffset = UInt32(result.count)

        for entry in entries {
            result.appendUInt32(0x0201_4B50)  // 中央目录签名
            result.appendUInt16(20)           // 创建版本
            result.appendUInt16(20)           // 解压所需版本
            result.appendUInt16(0x0800)       // UTF-8 文件名
            result.appendUInt16(0)            // store
            result.appendUInt16(entry.dosTime)
            result.appendUInt16(entry.dosDate)
            result.appendUInt32(entry.crc)
            result.appendUInt32(entry.size)
            result.appendUInt32(entry.size)
            result.appendUInt16(UInt16(entry.nameData.count))
            result.appendUInt16(0)            // 扩展字段
            result.appendUInt16(0)            // 注释
            result.appendUInt16(0)            // 起始磁盘号
            result.appendUInt16(0)            // 内部属性
            result.appendUInt32(0)            // 外部属性
            result.appendUInt32(entry.offset)
            result.append(entry.nameData)
        }

        let directorySize = UInt32(result.count) - directoryOffset
        let count = UInt16(entries.count)

        result.appendUInt32(0x0605_4B50)  // 中央目录结束签名
        result.appendUInt16(0)           // 当前磁盘号
        result.appendUInt16(0)           // 中央目录起始磁盘号
        result.appendUInt16(count)       // 本磁盘条目数
        result.appendUInt16(count)       // 总条目数
        result.appendUInt32(directorySize)
        result.appendUInt32(directoryOffset)
        result.appendUInt16(0)           // 注释长度
        return result
    }

    /// 把时间转换为 DOS 日期与时间字段
    private static func dosDateTime(_ date: Date) -> (UInt16, UInt16) {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .current
        let components = calendar.dateComponents([.year, .month, .day, .hour, .minute, .second], from: date)

        let year = max(1980, components.year ?? 1980)
        let month = components.month ?? 1
        let day = components.day ?? 1
        let hour = components.hour ?? 0
        let minute = components.minute ?? 0
        let second = (components.second ?? 0) / 2

        let dosDate = UInt16((year - 1980) << 9 | (month << 5) | day)
        let dosTime = UInt16((hour << 11) | (minute << 5) | second)
        return (dosTime, dosDate)
    }
}

private extension Data {
    /// 追加小端序 16 位整数
    mutating func appendUInt16(_ value: UInt16) {
        var littleEndian = value.littleEndian
        Swift.withUnsafeBytes(of: &littleEndian) { append(contentsOf: $0) }
    }

    /// 追加小端序 32 位整数
    mutating func appendUInt32(_ value: UInt32) {
        var littleEndian = value.littleEndian
        Swift.withUnsafeBytes(of: &littleEndian) { append(contentsOf: $0) }
    }
}
