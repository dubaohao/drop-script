import SwiftUI
import DropScriptCore

/// 单本书的编辑窗口：左侧章节列表，右侧编辑区
struct EditorWindow: View {
    @State private var model: EditorModel
    @Environment(\.scenePhase) private var scenePhase

    /// 用书的 ID 构造窗口，并创建编辑模型
    init(bookID: BookID, store: DocumentStore) {
        _model = State(initialValue: EditorModel(bookID: bookID, store: store))
    }

    var body: some View {
        HStack(spacing: 0) {
            ChapterSidebar(model: model)
                .frame(minWidth: 180, idealWidth: 220, maxWidth: 280)
            Divider()
            ChapterEditorView(model: model)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .navigationTitle(model.bookTitle.isEmpty ? "未命名" : model.bookTitle)
        .task { await model.load() }
        .onChange(of: scenePhase) { _, newPhase in
            // 切到后台或被遮挡时立即落盘，避免丢稿
            guard newPhase != .active else { return }
            Task { await model.saveNow() }
        }
    }
}
