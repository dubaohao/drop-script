import SwiftUI
import DropScriptCore

/// 灵感收件箱：收集零散想法，之后可删除或转为某本书的章节
struct InboxView: View {
    @State private var model: InboxModel
    @State private var isCreating = false
    @State private var itemPendingDeletion: InboxItem?
    @State private var promotingItem: InboxItem?
    @Environment(\.dismiss) private var dismiss

    /// 用存储实现构造收件箱界面
    init(store: DocumentStore) {
        _model = State(initialValue: InboxModel(store: store))
    }

    var body: some View {
        NavigationStack {
            content
                .navigationTitle("灵感收件箱")
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("关闭") { dismiss() }
                    }
                    ToolbarItem(placement: .primaryAction) {
                        Button {
                            isCreating = true
                        } label: {
                            Label("新建灵感", systemImage: "plus")
                        }
                    }
                }
                .task { await model.reload() }
                .sheet(isPresented: $isCreating) {
                    CreateInboxSheet { body, tags in
                        await model.create(body: body, tagsText: tags)
                    }
                }
                .sheet(item: $promotingItem) { item in
                    PromoteSheet(item: item, books: model.books) { bookID, title in
                        await model.promote(item, to: bookID, title: title)
                    }
                }
                .alert(
                    "删除这条灵感？",
                    isPresented: Binding(
                        get: { itemPendingDeletion != nil },
                        set: { if !$0 { itemPendingDeletion = nil } }
                    )
                ) {
                    Button("删除", role: .destructive) {
                        if let item = itemPendingDeletion {
                            Task { await model.delete(item.id) }
                        }
                        itemPendingDeletion = nil
                    }
                    Button("取消", role: .cancel) { itemPendingDeletion = nil }
                } message: {
                    Text("删除后无法恢复。")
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
        .frame(minWidth: 420, minHeight: 480)
    }

    /// 有灵感时显示列表，没有时显示空状态
    @ViewBuilder
    private var content: some View {
        if model.items.isEmpty {
            ContentUnavailableView(
                "收件箱是空的",
                systemImage: "tray",
                description: Text("想到什么先丢进来，之后再决定放进哪本书")
            )
        } else {
            List {
                ForEach(model.items) { item in
                    InboxRow(item: item)
                        .contextMenu {
                            Button("转为章节") { promotingItem = item }
                            Button("删除", role: .destructive) { itemPendingDeletion = item }
                        }
                }
                .onDelete { indexSet in
                    guard let index = indexSet.first, model.items.indices.contains(index) else { return }
                    itemPendingDeletion = model.items[index]
                }
            }
        }
    }
}

/// 收件箱列表的一行：标题、正文摘要、时间与标签
private struct InboxRow: View {
    let item: InboxItem

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(item.displayTitle)
                .font(.headline)

            if item.body != item.displayTitle {
                Text(item.body)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .lineLimit(3)
            }

            HStack(spacing: 8) {
                Text(item.createdAt.formatted(date: .abbreviated, time: .shortened))
                if !item.tags.isEmpty {
                    Text(item.tags.joined(separator: " · "))
                }
                Spacer(minLength: 0)
            }
            .font(.caption)
            .foregroundStyle(.tertiary)
        }
        .padding(.vertical, 4)
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
    }
}

/// 新建灵感：多行正文 + 逗号分隔的标签
private struct CreateInboxSheet: View {
    let onCreate: (String, String) async -> Void

    @State private var bodyText = ""
    @State private var tagsText = ""
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                Section("灵感") {
                    TextEditor(text: $bodyText)
                        .frame(minHeight: 200)
                }
                Section("标签") {
                    TextField("用逗号分隔，可留空", text: $tagsText)
                }
            }
            .navigationTitle("新建灵感")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存") {
                        Task {
                            await onCreate(bodyText, tagsText)
                            dismiss()
                        }
                    }
                    .disabled(bodyText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }
        .frame(minWidth: 480, minHeight: 360)
    }
}

/// 转为章节：选择目标书稿并确认标题
private struct PromoteSheet: View {
    let item: InboxItem
    let books: [BookMeta]
    let onPromote: (BookID, String) async -> Bool

    @State private var selectedBookID: BookID?
    @State private var title: String
    @Environment(\.dismiss) private var dismiss

    /// 用灵感内容初始化默认标题与默认目标书
    init(item: InboxItem, books: [BookMeta], onPromote: @escaping (BookID, String) async -> Bool) {
        self.item = item
        self.books = books
        self.onPromote = onPromote
        _title = State(initialValue: item.displayTitle)
        _selectedBookID = State(initialValue: books.first?.id)
    }

    var body: some View {
        NavigationStack {
            Form {
                if books.isEmpty {
                    Text("还没有书稿，请先回到书库新建一本书。")
                        .foregroundStyle(.secondary)
                } else {
                    Picker("目标书稿", selection: $selectedBookID) {
                        ForEach(books) { book in
                            Text(book.title).tag(Optional(book.id))
                        }
                    }
                    TextField("章节标题", text: $title)
                }
            }
            .navigationTitle("转为章节")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("转换") {
                        guard let bookID = selectedBookID else { return }
                        Task {
                            if await onPromote(bookID, title) {
                                dismiss()
                            }
                        }
                    }
                    .disabled(selectedBookID == nil)
                }
            }
        }
        .frame(minWidth: 420, minHeight: 260)
    }
}
