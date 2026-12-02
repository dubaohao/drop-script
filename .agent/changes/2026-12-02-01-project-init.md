# 项目初始化

- 日期：2026-12-02
- 范围：全仓库
- 关联提交：Initial scaffold

## 动机

从零搭建 drop-script：一个跨 macOS / iOS 的 Markdown 写书 App。
先把「数据层 + 最小闭环」跑通，编辑器、同步、导出都留到后续版本。

## 改动

- 工程：`project.yml`（XcodeGen），双平台 App target + 本地 SwiftPM 包
- Core 包：`Book` / `Chapter` / `ChapterID` 等模型、`DocumentStore` 协议、
  `FileDocumentStore`（actor）、`FrontMatter` 解析、`WordCount`
- 界面：书库列表、书内编辑页（章节列表 + 编辑区）、自动保存
- 文档：README、AGENTS.md、docs/design.md、.trae/rules
- 构建：Makefile；`.gitignore` 排除生成出来的 `.xcodeproj`

## 取舍

- **不用 SwiftData + CloudKit**：书稿是文档型数据，文件方案可移植性更好，
  且避开 CloudKit 的 schema 限制。索引将来放本地 sqlite，作为派生数据。
- **不内置 Git**：Git 不是同步协议，`.git` 放进 iCloud 容器有损坏风险；
  版本回滚用自家 `.snapshots/` 更符合写作者的使用习惯。
- **v0.1 不接 STTextView**：先用 `TextEditor` 保证能跑，接入点隔离在
  `ChapterEditorView` 一个文件里。

## 验证

- `swift test`：9 个测试通过
- `xcodebuild -destination 'platform=macOS'`：BUILD SUCCEEDED
- `xcodebuild -destination 'generic/platform=iOS Simulator'`：BUILD SUCCEEDED

## 残留

- 章节标题不可编辑、不可拖拽排序
- 语法高亮、大纲、预览未做
- 本地构建关闭了代码签名，真机需要填 `DEVELOPMENT_TEAM`

## 环境备注

- 本机没有 Homebrew，XcodeGen 2.49.0 装在 `~/.local/bin/xcodegen`
- 编译必须在非沙箱模式运行 `xcodebuild`（宏插件要起子进程）
