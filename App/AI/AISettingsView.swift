import SwiftUI

/// AI 设置：填写 DeepSeek API Key 与选择模型
struct AISettingsView: View {
    @Bindable var model: AIPanelModel
    @Environment(\.dismiss) private var dismiss
    @State private var keyInput = ""

    var body: some View {
        NavigationStack {
            Form {
                Section("DeepSeek") {
                    SecureField("API Key（sk-…）", text: $keyInput)

                    Picker("模型", selection: $model.model) {
                        ForEach(AIPanelModel.availableModels, id: \.self) { name in
                            Text(name).tag(name)
                        }
                    }

                    Text("Key 只保存在本机钥匙串，不会写入书稿或同步到 iCloud。")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                if model.hasAPIKey {
                    Section {
                        Button("移除已保存的 Key", role: .destructive) {
                            model.clearAPIKey()
                            keyInput = ""
                        }
                    }
                }
            }
            .navigationTitle("AI 设置")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存") {
                        model.saveAPIKey(keyInput)
                        if model.hasAPIKey {
                            dismiss()
                        }
                    }
                }
            }
        }
        .frame(minWidth: 420, minHeight: 300)
        .onAppear {
            keyInput = AIKeychain.load() ?? ""
            model.refreshAPIKey()
        }
    }
}
