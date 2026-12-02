import SwiftUI
import DropScriptCore

/// 单本书的编辑窗口：左侧章节列表，右侧编辑区
struct EditorWindow: View {
    @State private var model: EditorModel
    @State private var aiModel: AIPanelModel
    @State private var showsAI = false
    @Environment(\.scenePhase) private var scenePhase

    /// 用书的 ID 构造窗口，并创建编辑模型与 AI 面板模型
    init(bookID: BookID, store: DocumentStore) {
        let editor = EditorModel(bookID: bookID, store: store)
        _model = State(initialValue: editor)
        _aiModel = State(initialValue: AIPanelModel(store: store, contextProvider: { [weak editor] in
            guard let editor else { return nil }
            return AIContext(
                bookTitle: editor.bookTitle,
                chapterTitle: editor.currentChapterTitle,
                body: editor.text
            )
        }))
    }

    var body: some View {
        HStack(spacing: 0) {
            ChapterSidebar(model: model)
                .frame(minWidth: 180, idealWidth: 220, maxWidth: 280)
            Divider()
            ChapterEditorView(model: model)
                .frame(maxWidth: .infinity, maxHeight: .infinity)

            #if os(macOS)
            if showsAI {
                Divider()
                AIPanelView(model: aiModel, onClose: { showsAI = false })
                    .frame(minWidth: 300, idealWidth: 340, maxWidth: 440)
            }
            #endif
        }
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button {
                    showsAI.toggle()
                } label: {
                    Label("AI 助手", systemImage: "sparkles")
                }
            }
        }
        #if os(iOS)
        .sheet(isPresented: $showsAI) {
            AIPanelView(model: aiModel, onClose: { showsAI = false })
        }
        #endif
        .navigationTitle(model.bookTitle.isEmpty ? "未命名" : model.bookTitle)
        .task { await model.load() }
        .onChange(of: scenePhase) { _, newPhase in
            // 切到后台或被遮挡时立即落盘，避免丢稿
            guard newPhase != .active else { return }
            Task { await model.saveNow() }
        }
    }
}
