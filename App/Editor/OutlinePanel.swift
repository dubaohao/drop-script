import SwiftUI
import DropScriptCore

/// 编辑页右侧的大纲面板，列出当前章节的标题
struct OutlinePanel: View {
    let items: [OutlineItem]
    let onSelect: (OutlineItem) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("大纲")
                .font(.headline)
                .padding(.horizontal, 12)
                .padding(.vertical, 10)

            Divider()

            if items.isEmpty {
                ContentUnavailableView(
                    "没有标题",
                    systemImage: "list.bullet.indent",
                    description: Text("用 # 号添加标题后会出现在这里")
                )
            } else {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 2) {
                        ForEach(items) { item in
                            Button {
                                onSelect(item)
                            } label: {
                                Text(item.title)
                                    .lineLimit(1)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .padding(.leading, CGFloat(item.level - 1) * 12)
                                    .padding(.vertical, 4)
                                    .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(8)
                }
            }
        }
    }
}
