import SwiftUI
import UniformTypeIdentifiers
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
    /// 列表 / 书架两种展示方式，选择结果持久化
    @AppStorage("library.viewMode") private var viewModeRaw = LibraryViewMode.list.rawValue
    @State private var isCreating = false
    @State private var newBookTitle = ""
    @State private var bookPendingDeletion: BookMeta?
    /// 正在等待用户选择封面图片的书
    @State private var coverTarget: BookMeta?
    /// 书架与列表里每本书在屏幕上的位置，用作打开动画的起点
    @State private var bookFrames: [BookID: CGRect] = [:]
    /// 正在播放「打开书」过渡的书
    @State private var openingBook: BookMeta?
    /// 过渡动画的起点位置；推入编辑页后书库不再上报位置，所以单独存一份
    @State private var openingStartFrame: CGRect?
    /// 过渡层是否已放大到全屏
    @State private var openingExpanded = false
    /// 翻页进度：0 合上，1 完全翻过去
    @State private var openingProgress: Double = 0
    /// 翻页结束后封面是否已淡出
    @State private var openingFading = false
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
        ZStack {
            NavigationStack(path: $path) {
            VStack(spacing: 0) {
                #if os(iOS)
                // iOS 把标题与操作按钮放在同一行，替代系统导航栏
                phoneHeader
                #endif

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
            #if os(macOS)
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
                    Picker("展示方式", selection: viewMode) {
                        Label("列表", systemImage: "list.bullet").tag(LibraryViewMode.list)
                        Label("书架", systemImage: "square.grid.2x2").tag(LibraryViewMode.shelf)
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .help("切换列表 / 书架")
                }
            }
            #else
            .toolbar(.hidden, for: .navigationBar)
            #endif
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
            .fileImporter(
                isPresented: Binding(
                    get: { coverTarget != nil },
                    set: { if !$0 { coverTarget = nil } }
                ),
                allowedContentTypes: [.image]
            ) { result in
                guard let book = coverTarget else { return }
                coverTarget = nil
                if case let .success(url) = result {
                    Task { await model.setCover(from: url, for: book.id) }
                }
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
            .onPreferenceChange(BookFramePreferenceKey.self) { frames in
                bookFrames = frames
            }
            }

            // 过渡层与导航栈平级，推入编辑页时不会被重建或盖住
            if let book = openingBook, let frame = openingStartFrame {
                BookOpenOverlay(
                    book: book,
                    cover: model.covers[book.id],
                    startFrame: frame,
                    expanded: openingExpanded,
                    progress: openingProgress,
                    fading: openingFading
                )
                .zIndex(1)
            }
        }
    }

    /// 打开一本书：封面放大到全屏，编辑页先铺在下面，再翻开封面露出内容
    @MainActor
    private func openBook(_ book: BookMeta) {
        guard openingBook == nil else { return }

        // 拿不到格子位置时用零值占位，过渡层会退化为屏幕中央的小书，保证动画可见
        openingStartFrame = bookFrames[book.id] ?? .zero
        openingBook = book
        openingExpanded = false
        openingProgress = 0
        openingFading = false

        Task {
            // 第一步：封面从书架位置放大到全屏
            withAnimation(.easeInOut(duration: 0.3)) {
                openingExpanded = true
            }
            try? await Task.sleep(for: .milliseconds(320))

            // 第二步：先把编辑页推入全屏封面底下，等它渲染出首帧
            path.append(book.id)
            try? await Task.sleep(for: .milliseconds(120))

            // 第三步：右下角折起，折线一路推到左上、把封面完整折走
            withAnimation(.easeInOut(duration: 0.9)) {
                openingProgress = 1
            }
            try? await Task.sleep(for: .milliseconds(910))

            // 第四步：翻过去的页面淡出，露出下面的编辑页
            withAnimation(.easeOut(duration: 0.12)) {
                openingFading = true
            }
            try? await Task.sleep(for: .milliseconds(130))

            openingBook = nil
            openingStartFrame = nil
            openingExpanded = false
            openingProgress = 0
            openingFading = false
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

    /// 有书时按当前展示方式渲染，没有书时显示空状态
    @ViewBuilder
    private var content: some View {
        if model.books.isEmpty {
            ContentUnavailableView(
                "还没有书",
                systemImage: "book.closed",
                description: Text("点右上角的新建按钮开始写第一本书")
            )
        } else if viewMode.wrappedValue == .shelf {
            shelfContent
        } else {
            listContent
        }
    }

    /// 列表模式：一行一本书，显示书名与章节／字数
    private var listContent: some View {
        List {
            ForEach(model.books) { book in
                Button {
                    openBook(book)
                } label: {
                    BookRow(book: book, cover: model.covers[book.id])
                }
                .buttonStyle(PressableButtonStyle())
                .bookFrameReader(id: book.id)
                .contextMenu {
                    bookActions(book)
                }
            }
        }
    }

    /// 书架模式：网格展示封面，宽度自适应窗口
    private var shelfContent: some View {
        ScrollView {
            LazyVGrid(
                columns: [GridItem(.adaptive(minimum: 132, maximum: 176), spacing: 20, alignment: .top)],
                alignment: .leading,
                spacing: 24
            ) {
                ForEach(model.books) { book in
                    Button {
                        openBook(book)
                    } label: {
                        BookShelfItem(book: book, cover: model.covers[book.id])
                    }
                    .buttonStyle(PressableButtonStyle())
                    .bookFrameReader(id: book.id)
                    .contextMenu {
                        bookActions(book)
                    }
                }
            }
            .padding(20)
        }
    }

    /// 一本书的右键菜单，列表与书架共用
    @ViewBuilder
    private func bookActions(_ book: BookMeta) -> some View {
        Button("更换封面") {
            coverTarget = book
        }
        Button("导出 EPUB") {
            exportEPUB(book)
        }
        Button("删除", role: .destructive) {
            bookPendingDeletion = book
        }
    }

    /// 把持久化的字符串映射成展示方式枚举
    #if os(iOS)
    /// iOS 顶部栏：大标题与操作按钮同一行，替代系统导航栏
    private var phoneHeader: some View {
        HStack(spacing: 14) {
            Text("书库")
                .font(.largeTitle.bold())
            Spacer(minLength: 8)
            Button {
                toggleViewMode()
            } label: {
                Label(
                    viewMode.wrappedValue == .shelf ? "列表" : "书架",
                    systemImage: viewMode.wrappedValue == .shelf ? "list.bullet" : "square.grid.2x2"
                )
            }
            Button {
                isCreating = true
            } label: {
                Label("新建", systemImage: "plus")
            }
            Button {
                showsInbox = true
            } label: {
                Label("灵感", systemImage: "tray")
            }
        }
        .labelStyle(.iconOnly)
        .font(.title2)
        .padding(.horizontal, 20)
        .padding(.top, 8)
        .padding(.bottom, 4)
    }
    #endif

    /// 在列表与书架之间切换
    private func toggleViewMode() {
        viewMode.wrappedValue = viewMode.wrappedValue == .list ? .shelf : .list
    }

    private var viewMode: Binding<LibraryViewMode> {
        Binding(
            get: { LibraryViewMode(rawValue: viewModeRaw) ?? .list },
            set: { viewModeRaw = $0.rawValue }
        )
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
                .buttonStyle(PressableButtonStyle())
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

/// 点击时轻微缩小并变淡的按钮样式，给「打开一本书」一个即时反馈
private struct PressableButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .opacity(configuration.isPressed ? 0.85 : 1)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

/// 书库的展示方式
private enum LibraryViewMode: String {
    /// 列表：一行一本书
    case list
    /// 书架：网格 + 封面
    case shelf
}

/// 书库列表中的一行：缩略封面 + 书名、章节字数与更新时间
private struct BookRow: View {
    let book: BookMeta
    let cover: Data?

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            BookCoverView(title: book.title, imageData: cover)
                .frame(width: 56, height: 75)
                .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                .shadow(color: .black.opacity(0.12), radius: 2, y: 1)

            VStack(alignment: .leading, spacing: 4) {
                Text(book.title)
                    .font(.headline)
                    .lineLimit(1)
                Text("\(book.chapterCount) 章 · \(book.wordCount) 字")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Text(libraryUpdatedText(book.updatedAt))
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
            }
            Spacer(minLength: 0)
        }
        .padding(.vertical, 6)
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
    }
}

// MARK: - 打开书的动画坐标

private extension View {
    /// 记录这本书在屏幕上的位置，供「封面放大」过渡作为起点
    func bookFrameReader(id: BookID) -> some View {
        background(
            GeometryReader { proxy in
                Color.clear.preference(
                    key: BookFramePreferenceKey.self,
                    value: [id: proxy.frame(in: .global)]
                )
            }
        )
    }
}
