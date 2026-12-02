import SwiftUI
import DropScriptCore

/// 编辑窗口左侧的章节列表
struct ChapterSidebar: View {
    let model: EditorModel

    var body: some View {
        List(selection: selection) {
            ForEach(model.chapters) { chapter in
                ChapterRow(chapter: chapter)
                    .tag(chapter.id)
                    .contextMenu {
                        Button("删除", role: .destructive) {
                            Task { await model.deleteChapter(chapter.id) }
                        }
                    }
            }
        }
        .overlay {
            if model.chapters.isEmpty {
                Text("还没有章节")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
        }
        .toolbar {            ToolbarItem(placement: .primaryAction) {
                Button {
                    Task { await model.createChapter() }
                } label: {
                    Label("新建章节", systemImage: "plus")
                }
            }
        }
    }

    /// 把模型里的选中项包装成列表可用的双向绑定
    private var selection: Binding<ChapterID?> {
        Binding(
            get: { model.selectedChapterID },
            set: { newValue in
                guard let newValue else { return }
                Task { await model.select(newValue) }
            }
        )
    }
}

/// 侧栏中的一章：标题与字数
private struct ChapterRow: View {
    let chapter: ChapterMeta

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(chapter.title)
                .lineLimit(1)
            Text("\(chapter.wordCount) 字")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding(.vertical, 2)
    }
}
