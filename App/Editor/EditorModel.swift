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
    private(set) var snapshots: [SnapshotMeta] = []

    @ObservationIgnored private let store: DocumentStore
    @ObservationIgnored private var loadedChapter: Chapter?
    @ObservationIgnored private var saveTask: Task<Void, Never>?

    /// 当前章节的实时字数
    var currentWordCount: Int {
        WordCount.count(text)
    }

    /// 当前选中章节的标题，供 AI 上下文使用
    var currentChapterTitle: String {
        chapters.first { $0.id == selectedChapterID }?.title ?? "未命名章节"
    }

    /// 全书实时字数，当前章节用编辑中的文本计算
    var totalWordCount: Int {
        chapters.reduce(0) { result, chapter in
            result + (chapter.id == selectedChapterID ? currentWordCount : chapter.wordCount)
        }
    }

    /// 用书的 ID 构造编辑模型
    init(bookID: BookID, store: DocumentStore) {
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

        do {
            let chapter = try await store.loadChapter(chapterID, in: bookID)
            // 先读出新章节再切换选中项，避免界面上短暂闪出上一章内容
            loadedChapter = chapter
            selectedChapterID = chapterID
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

    /// 读取当前章节的快照列表
    @MainActor
    func loadSnapshots() async {
        guard let selectedChapterID else {
            snapshots = []
            return
        }

        do {
            snapshots = try await store.snapshots(for: selectedChapterID, in: bookID)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    /// 用快照内容覆盖当前章节并立即保存
    @MainActor
    func restore(_ snapshot: SnapshotMeta) async {
        guard let selectedChapterID else { return }

        do {
            text = try await store.snapshotContent(snapshot.id, for: selectedChapterID, in: bookID)
            await saveNow()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
