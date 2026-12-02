import SwiftUI
import DropScriptCore

/// 章节编辑区。
/// v0.1 使用系统 TextEditor；v0.2 会把这一处替换成 STTextView，其他层不受影响。
struct ChapterEditorView: View {
    let model: EditorModel

    var body: some View {
        @Bindable var model = model

        Group {
            if model.selectedChapterID == nil {
                ContentUnavailableView(
                    "选择一个章节",
                    systemImage: "doc.text",
                    description: Text("从左侧选择章节，或新建一章开始写")
                )
            } else {
                TextEditor(text: $model.text)
                    .font(.system(.body, design: .monospaced))
                    .lineSpacing(6)
                    .padding()
                    .onChange(of: model.text) { _, _ in
                        model.textDidChange()
                    }
            }
        }
        .frame(minWidth: 320)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button {
                    Task { await model.saveNow() }
                } label: {
                    Label("立即保存", systemImage: "square.and.arrow.down")
                }
                .keyboardShortcut("s", modifiers: .command)
            }
        }
    }
}
