import SwiftUI
import DropScriptCore

/// App 入口：一个书库窗口，加上每本书一个独立编辑窗口
@main
struct DropScriptApp: App {
    @State private var library = LibraryModel()

    var body: some Scene {
        WindowGroup {
            LibraryView()
                .environment(library)
        }
    }
}
