# drop-script

跨端写书 App，适配 macOS / iPhone。原生 Markdown、纯文本存储、可选的 iCloud 同步。

> 为「一个人写完一本书」服务的 Markdown 写作工具。

## 设计原则

**文字交给 Markdown，结构交给 App，排版交给导出。**

- 书稿是纯文本 `.md`，永远不会被二进制格式锁死，任何编辑器都能打开，AI 也能直接读写
- 章节、目录、大纲由 App 管理，不塞进文件格式里
- 排版只在导出 EPUB / PDF 时处理

## 状态

v0.5 开发中，当前范围：

- [x] 书库：新建／删除书
- [x] 章节：新建／删除／排序
- [x] 编辑：STTextView + 可视区语法高亮
- [x] 编辑：自动保存（防抖 + 原子写入）
- [x] 大纲：从标题生成，点击跳转
- [x] 字数：本章与全书实时统计
- [x] 查找：⌘F 查找与逐项跳转
- [x] 历史版本：自动快照、保留 20 版、可恢复
- [x] iCloud 同步：根目录可切换、首次迁移备份、冲突保留双方、未登录降级
- [x] 灵感收件箱：新建／删除／转为章节
- [x] 预览：编辑区内切换 Markdown 渲染
- [x] 导出 EPUB：书库右键导出 EPUB 3
- [x] AI 助手：基于当前章节与 DeepSeek 对话，回复可存入灵感收件箱

## 快速开始

```bash
brew install xcodegen   # 工程由 project.yml 生成，仓库里不含 .xcodeproj

make project            # 生成 DropScript.xcodeproj
make build              # 编译 macOS 版本
make test               # 运行 Core 包单元测试
```

生成工程后用 Xcode 打开 `DropScript.xcodeproj` 即可。

AI 助手需要在 App 内填写 DeepSeek API Key（编辑页打开 AI 面板 → 设置），Key 只保存在系统钥匙串。

## 目录结构

```
project.yml                     # 工程定义（唯一真相源）
Packages/DropScriptCore/        # 纯逻辑：模型、存储、Markdown，无 UI 依赖
App/                            # SwiftUI 界面
  Library/                      # 书库
  Editor/                       # 书内编辑页（章节列表 + 编辑区）
  Inbox/                        # 灵感收件箱
docs/design.md                  # 完整技术方案
AGENTS.md                       # 给 AI 助手的项目上下文与约定
```

## 数据放在哪

用户内容（启用 iCloud 后根目录切到 iCloud 容器的 `Documents/`，内部结构不变）：

```
Documents/
  Books/<bookUUID>/
    book.json                   # 书名、章节顺序
    chapters/<chapterUUID>.md   # 一章一个文件
    assets/                     # 插图
  Inbox/                        # 碎片灵感，一条一个文件，可转为章节
```

派生数据（永远本地、不同步、可重建）：`~/Library/Application Support/com.dubaohao.dropscript/`，其中 `Snapshots/` 保存章节历史版本，`MigrationBackups/` 保存首次启用 iCloud 前的整目录备份。

## 技术选型

| 项 | 选型 |
| --- | --- |
| UI | SwiftUI 多平台（非 Catalyst） |
| 最低版本 | macOS 14 / iOS 17 |
| 工程 | XcodeGen |
| Markdown 解析 | 轻量自研扫描器（v0.2 语法高亮 / v0.4 块级解析），apple/swift-markdown 后续接入 |
| 编辑器 | STTextView（v0.2 起，隔离在 `ChapterEditorView.swift`） |
| 预览 | `MarkdownBlocks` + SwiftUI `AttributedString` |
| 导出 | 自研 store-only ZIP + EPUB 3 |
| AI | DeepSeek（OpenAI 兼容流式接口），Key 存钥匙串 |

详细取舍见 [docs/design.md](docs/design.md)。
