import SwiftUI
import DropScriptCore

/// 书库窗口：列出所有书，支持新建、打开与删除
struct LibraryView: View {
    @Environment(LibraryModel.self) private var model

    /// 书库到编辑页的导航栈，保证在同一个窗口内打开这本书
    @State private var path: [BookID] = []
    @State private var isCreating = false
    @State private var newBookTitle = ""
    @State private var bookPendingDeletion: BookMeta?

    var body: some View {
        NavigationStack(path: $path) {
            content
                .navigationTitle("书库")
                .toolbar {
                    ToolbarItem(placement: .primaryAction) {
                        Button {
                            isCreating = true
                        } label: {
                            Label("新建", systemImage: "plus")
                        }
                    }
                }
                .task { await model.reload() }
                .navigationDestination(for: BookID.self) { bookID in
                    EditorWindow(bookID: bookID)
                }
                .alert("新建书稿", isPresented: $isCreating) {
                    TextField("书名", text: $newBookTitle)
                    Button("创建") {
                        let title = newBookTitle
                        newBookTitle = ""
                        Task { await model.createBook(title: title) }
                    }
                    Button("取消", role: .cancel) { newBookTitle = "" }
                }
                .alert(
                    "删除《\(bookPendingDeletion?.title ?? "")》？",
                    isPresented: Binding(
                        get: { bookPendingDeletion != nil },
                        set: { if !$0 { bookPendingDeletion = nil } }
                    )
                ) {
                    Button("删除", role: .destructive) {
                        if let book = bookPendingDeletion {
                            Task { await model.deleteBook(book.id) }
                        }
                        bookPendingDeletion = nil
                    }
                    Button("取消", role: .cancel) { bookPendingDeletion = nil }
                } message: {
                    Text("书稿目录会被整体删除，无法恢复。")
                }
        }
    }

    /// 有书时显示列表，没有书时显示空状态
    @ViewBuilder
    private var content: some View {
        if model.books.isEmpty {
            ContentUnavailableView(
                "还没有书",
                systemImage: "book.closed",
                description: Text("点右上角的新建按钮开始写第一本书")
            )
        } else {
            List {
                ForEach(model.books) { book in
                    Button {
                        path.append(book.id)
                    } label: {
                        BookRow(book: book)
                    }
                    .buttonStyle(.plain)
                    .contextMenu {
                        Button("删除", role: .destructive) {
                            bookPendingDeletion = book
                        }
                    }
                }
            }
        }
    }
}

/// 书库列表中的一行：书名与章节／字数摘要
private struct BookRow: View {
    let book: BookMeta

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(book.title)
                .font(.headline)
            Text("\(book.chapterCount) 章 · \(book.wordCount) 字")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding(.vertical, 4)
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
    }
}
