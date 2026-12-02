import Foundation
import DropScriptCore

/// 灵感收件箱的状态与动作
@Observable
final class InboxModel {
    private(set) var items: [InboxItem] = []
    private(set) var books: [BookMeta] = []
    var errorMessage: String?

    @ObservationIgnored let store: DocumentStore

    /// 用存储实现构造收件箱模型
    init(store: DocumentStore) {
        self.store = store
    }

    /// 重新读取灵感列表与可选的书籍列表
    @MainActor
    func reload() async {
        do {
            items = try await store.listInbox()
            books = try await store.listBooks()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    /// 新建一条灵感，标签用逗号分隔；正文为空时不提交
    @MainActor
    func create(body: String, tagsText: String) async {
        let trimmedBody = body.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedBody.isEmpty else { return }

        let tags = tagsText
            .components(separatedBy: CharacterSet(charactersIn: ",，"))
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }

        do {
            _ = try await store.createInboxItem(body: trimmedBody, tags: tags, source: "manual")
            await reload()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    /// 删除一条灵感，成功后刷新列表
    @MainActor
    func delete(_ id: InboxItemID) async {
        do {
            try await store.deleteInboxItem(id)
            await reload()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    /// 把灵感转为指定书的章节；成功返回 true，失败展示错误
    @MainActor
    func promote(_ item: InboxItem, to bookID: BookID, title: String) async -> Bool {
        do {
            try await store.promoteInboxItem(item.id, to: bookID, title: title)
            await reload()
            return true
        } catch {
            errorMessage = error.localizedDescription
            return false
        }
    }
}
