import SwiftUI
import DropScriptCore

/// 单本书的编辑窗口：左侧章节列表，右侧编辑区
struct EditorWindow: View {
    @State private var model: EditorModel
    @State private var aiModel: AIPanelModel
    @State private var showsAI = false
    /// iOS 上章节侧栏以抽屉（sheet）形式出现
    @State private var showsChapters = false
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
            // macOS 宽度充足，章节侧栏与正文并排
            #if os(macOS)
            ChapterSidebar(model: model)
                .frame(minWidth: 180, idealWidth: 220, maxWidth: 280)
            Divider()
            #endif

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
            // iOS 屏幕窄，章节侧栏收进抽屉，用工具栏按钮唤起
            #if os(iOS)
            ToolbarItem(placement: .topBarLeading) {
                Button {
                    showsChapters = true
                } label: {
                    Label("章节", systemImage: "list.bullet")
                }
            }
            #endif
            ToolbarItem(placement: .primaryAction) {
                Button {
                    showsAI.toggle()
                } label: {
                    Label("AI 助手", systemImage: "sparkles")
                }
            }
        }
        #if os(iOS)
        .sheet(isPresented: $showsChapters) {
            NavigationStack {
                ChapterSidebar(model: model)
                    .navigationTitle(model.bookTitle.isEmpty ? "未命名" : model.bookTitle)
                    .toolbar {
                        ToolbarItem(placement: .confirmationAction) {
                            Button("完成") { showsChapters = false }
                        }
                    }
                    // 选中章节后自动收起抽屉，直接回到正文
                    .onChange(of: model.selectedChapterID) {
                        showsChapters = false
                    }
            }
            .presentationDetents([.medium, .large])
        }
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
