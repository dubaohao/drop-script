import Foundation
import DropScriptCore

/// 单本书编辑窗口的状态与动作
@Observable
final class EditorModel {
    let bookID: BookID
    var bookTitle: String = ""
    private(set) var chapters: [ChapterMeta] = []
    private(set) var selectedChapterID: ChapterID?
    var text: String = ""
    var errorMessage: String?

    @ObservationIgnored private let store: DocumentStore
    @ObservationIgnored private var loadedChapter: Chapter?
    @ObservationIgnored private var saveTask: Task<Void, Never>?

    /// 用书的 ID 构造编辑模型
    init(bookID: BookID, store: DocumentStore = AppDependencies.store) {
        self.bookID = bookID
        self.store = store
    }

    /// 加载书的元数据与章节列表，默认选中第一章
    @MainActor
    func load() async {
        do {
            let book = try await store.loadBook(bookID)
            bookTitle = book.title
            chapters = try await store.chapters(in: bookID)

            if selectedChapterID == nil, let first = chapters.first {
                await select(first.id)
            }
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    /// 切换章节：先把当前改动落盘，再读取新章节
    @MainActor
    func select(_ chapterID: ChapterID) async {
        guard selectedChapterID != chapterID else { return }

        await saveNow()
        selectedChapterID = chapterID

        do {
            let chapter = try await store.loadChapter(chapterID, in: bookID)
            loadedChapter = chapter
            text = chapter.body
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    /// 正文变化后触发 500ms 防抖保存
    @MainActor
    func textDidChange() {
        saveTask?.cancel()
        saveTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(500))
            guard !Task.isCancelled else { return }
            await self?.saveNow()
        }
    }

    /// 立即保存当前章节；内容没有变化时直接返回
    @MainActor
    func saveNow() async {
        guard var chapter = loadedChapter else { return }
        guard chapter.body != text else { return }

        chapter.body = text
        do {
            let saved = try await store.saveChapter(chapter, in: bookID)
            loadedChapter = saved
            refreshMeta(saved)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    /// 新建一章并切换过去
    @MainActor
    func createChapter() async {
        do {
            await saveNow()
            let chapter = try await store.createChapter(in: bookID, title: "未命名章节")
            chapters = try await store.chapters(in: bookID)

            selectedChapterID = chapter.id
            loadedChapter = chapter
            text = chapter.body
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    /// 删除章节；若删的是当前章，自动切到下一章
    @MainActor
    func deleteChapter(_ chapterID: ChapterID) async {
        do {
            try await store.deleteChapter(chapterID, in: bookID)
            chapters = try await store.chapters(in: bookID)

            guard selectedChapterID == chapterID else { return }
            selectedChapterID = nil
            loadedChapter = nil
            text = ""

            if let next = chapters.first {
                await select(next.id)
            }
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    /// 用保存结果刷新侧栏里的章节摘要
    @MainActor
    private func refreshMeta(_ chapter: Chapter) {
        guard let index = chapters.firstIndex(where: { $0.id == chapter.id }) else { return }
        chapters[index] = chapter.meta
    }
}
