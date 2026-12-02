import SwiftUI
import DropScriptCore

/// 当前章节的历史版本列表，支持恢复某一次快照
struct SnapshotHistoryView: View {
    let model: EditorModel

    @Environment(\.dismiss) private var dismiss
    @State private var pendingRestore: SnapshotMeta?

    var body: some View {
        NavigationStack {
            List(model.snapshots) { snapshot in
                HStack(alignment: .top, spacing: 12) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(snapshot.preview.isEmpty ? "（空快照）" : snapshot.preview)
                            .lineLimit(2)

                        Text(
                            "\(snapshot.createdAt.formatted(date: .abbreviated, time: .shortened)) · \(snapshot.wordCount) 字 · 修订 \(snapshot.revision)"
                        )
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    }

                    Spacer()

                    Button("恢复") {
                        pendingRestore = snapshot
                    }
                }
                .padding(.vertical, 4)
            }
            .overlay {
                if model.snapshots.isEmpty {
                    ContentUnavailableView(
                        "还没有历史版本",
                        systemImage: "clock.arrow.circlepath",
                        description: Text("写作过程中会自动留下快照")
                    )
                }
            }
            .navigationTitle("历史版本")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("关闭") { dismiss() }
                }
            }
            .task { await model.loadSnapshots() }
            .alert(
                "恢复这个版本？",
                isPresented: Binding(
                    get: { pendingRestore != nil },
                    set: { if !$0 { pendingRestore = nil } }
                )
            ) {
                Button("恢复", role: .destructive) {
                    if let snapshot = pendingRestore {
                        Task {
                            await model.restore(snapshot)
                            dismiss()
                        }
                    }
                    pendingRestore = nil
                }
                Button("取消", role: .cancel) { pendingRestore = nil }
            } message: {
                Text("当前内容会被这个版本覆盖。")
            }
        }
    }
}
