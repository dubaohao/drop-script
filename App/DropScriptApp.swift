import SwiftUI
import DropScriptCore

/// App 入口：先解析存储位置，再显示书库
@main
struct DropScriptApp: App {
    @State private var environment = AppEnvironment()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(environment)
        }
    }
}

/// App 根视图：存储位置解析完成后再显示书库，避免界面先闪一下空书库
struct RootView: View {
    @Environment(AppEnvironment.self) private var environment

    var body: some View {
        Group {
            if let store = environment.store {
                LibraryView(
                    store: store,
                    location: environment.setup?.location,
                    migration: environment.setup?.migration
                )
            } else {
                ProgressView("正在准备书库…")
                    .controlSize(.large)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .task { await environment.bootstrap() }
    }
}
