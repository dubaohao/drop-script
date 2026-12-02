import Foundation
import Security

/// 钥匙串读写错误
enum AIKeychainError: LocalizedError {
    case unexpected(OSStatus)

    /// 面向用户的错误说明
    var errorDescription: String? {
        switch self {
        case let .unexpected(status):
            return "钥匙串操作失败（\(status)）"
        }
    }
}

/// DeepSeek API Key 的本地安全存储。
/// Key 只进系统钥匙串，不写入 UserDefaults、书稿目录或 iCloud。
enum AIKeychain {
    private static let service = "com.dubaohao.dropscript.ai"
    private static let account = "deepseek"

    /// 通用密码条目的基础查询条件
    private static var baseQuery: [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account
        ]
    }

    /// 读取已保存的 API Key，没有时返回 nil
    static func load() -> String? {
        var query = baseQuery
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne

        var item: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &item)
        guard status == errSecSuccess, let data = item as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    /// 保存 API Key，覆盖已有值
    static func save(_ key: String) throws {
        delete()

        var query = baseQuery
        query[kSecValueData as String] = Data(key.utf8)
        let status = SecItemAdd(query as CFDictionary, nil)
        guard status == errSecSuccess else {
            throw AIKeychainError.unexpected(status)
        }
    }

    /// 删除已保存的 API Key
    static func delete() {
        _ = SecItemDelete(baseQuery as CFDictionary)
    }
}
