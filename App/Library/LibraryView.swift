import SwiftUI
import DropScriptCore

/// 书库窗口：列出所有书，支持新建、打开与删除
struct LibraryView: View {
    @State private var model: LibraryModel
    /// 本次启动的存储位置，用于展示「iCloud / 本地」与降级原因
    private let location: StorageLocation?
    /// 首次启用 iCloud 时的迁移结果
    private let migration: MigrationResult?

    /// 书库到编辑页的导航栈，保证在同一个窗口内打开这本书
    @State private var path: [BookID] = []
    @State private var isCreating = false
    @State private var newBookTitle = ""
    @State private var bookPendingDeletion: BookMeta?
    @State private var showsMigrationNotice = true
    @State private var showsInbox = false
    @State private var exportDocument: EPUBDocument?
    @State private var exportFilename = ""
    @State private var isExporting = false
    @Environment(\.scenePhase) private var scenePhase

    /// 用存储实现与存储状态构造书库
    init(store: DocumentStore, location: StorageLocation? = nil, migration: MigrationResult? = nil) {
        _model = State(initialValue: LibraryModel(store: store))
        self.location = location
        self.migration = migration
    }

    var body: some View {
        NavigationStack(path: $path) {
            VStack(spacing: 0) {
                if showsMigrationNotice, let migration, migration.didMigrate {
                    noticeBanner(
                        text: migrationMessage(migration),
                        systemImage: "arrow.up.icloud",
                        help: migration.backupURL.map { "原数据备份在：\($0.path(percentEncoded: false))" },
                        showsClose: true
                    )
                }

                if let reason = location?.fallbackReason {
                    noticeBanner(text: reason, systemImage: "exclamationmark.icloud")
                }

                content
            }
            .navigationTitle("书库")
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button {
                        isCreating = true
                    } label: {
                        Label("新建", systemImage: "plus")
                    }
                }
                ToolbarItem(placement: .primaryAction) {
                    Button {
                        showsInbox = true
                    } label: {
                        Label("灵感", systemImage: "tray")
                    }
                }
                ToolbarItem(placement: .automatic) {
                    storageStatusLabel
                }
            }
            .task { await model.reload() }
            .onChange(of: scenePhase) { _, newPhase in
                // 回到前台时重新读一次，尽量拿到其他设备同步过来的书
                guard newPhase == .active else { return }
                Task { await model.reload() }
            }
            .navigationDestination(for: BookID.self) { bookID in
                EditorWindow(bookID: bookID, store: model.store)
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
            .sheet(isPresented: $showsInbox) {
                InboxView(store: model.store)
            }
            .fileExporter(
                isPresented: $isExporting,
                document: exportDocument,
                contentType: EPUBDocument.contentType,
                defaultFilename: exportFilename
            ) { result in
                // 只关心失败，成功时系统已经写盘，不需要再处理路径
                if case let .failure(error) = result {
                    model.errorMessage = error.localizedDescription
                }
            }
            .alert(
                "操作失败",
                isPresented: Binding(
                    get: { model.errorMessage != nil },
                    set: { if !$0 { model.errorMessage = nil } }
                )
            ) {
                Button("好", role: .cancel) { model.errorMessage = nil }
            } message: {
                Text(model.errorMessage ?? "")
            }
        }
    }

    /// 在后台读取章节并生成 EPUB，然后弹出系统保存面板
    private func exportEPUB(_ book: BookMeta) {
        Task {
            guard let data = await model.makeEPUB(for: book.id) else { return }
            exportFilename = Self.exportFileName(for: book.title)
            exportDocument = EPUBDocument(data: data)
            isExporting = true
        }
    }

    /// 去掉文件名里系统不接受的字符
    private static func exportFileName(for title: String) -> String {
        let forbidden = CharacterSet(charactersIn: "/\\:?%*|\"<>")
        let cleaned = title
            .components(separatedBy: forbidden)
            .joined(separator: "-")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return cleaned.isEmpty ? "未命名" : cleaned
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
                        Button("导出 EPUB") {
                            exportEPUB(book)
                        }
                        Button("删除", role: .destructive) {
                            bookPendingDeletion = book
                        }
                    }
                }
            }
        }
    }

    /// 工具栏右侧的存储位置标识
    @ViewBuilder
    private var storageStatusLabel: some View {
        if let location {
            Label(
                location.kind == .iCloud ? "iCloud" : "本地",
                systemImage: location.kind == .iCloud ? "icloud" : "internaldrive"
            )
            .font(.caption)
            .foregroundStyle(location.kind == .iCloud ? Color.accentColor : Color.secondary)
            .help(location.kind == .iCloud
                  ? "书稿存放在 iCloud，可在其他设备继续写"
                  : (location.fallbackReason ?? "书稿存放在本机"))
        }
    }

    /// 顶部提示条：图标 + 文案，可选关闭按钮与悬浮说明
    private func noticeBanner(
        text: String,
        systemImage: String,
        help: String? = nil,
        showsClose: Bool = false
    ) -> some View {
        HStack(spacing: 8) {
            Image(systemName: systemImage)
                .foregroundStyle(.secondary)
            Text(text)
                .font(.caption)
                .foregroundStyle(.secondary)
                .help(help ?? text)
            Spacer(minLength: 0)
            if showsClose {
                Button {
                    showsMigrationNotice = false
                } label: {
                    Image(systemName: "xmark")
                        .font(.caption)
                }
                .buttonStyle(.plain)
                .foregroundStyle(.secondary)
                .help("关闭提示")
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(.thinMaterial)
    }

    /// 把迁移结果拼成一句用户能看懂的话
    private func migrationMessage(_ result: MigrationResult) -> String {
        var parts: [String] = []
        if !result.copiedBooks.isEmpty {
            parts.append("\(result.copiedBooks.count) 本书")
        }
        if result.copiedInboxFiles > 0 {
            parts.append("\(result.copiedInboxFiles) 条灵感")
        }
        return "已把 \(parts.joined(separator: "、")) 迁移到 iCloud，原数据已备份"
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
