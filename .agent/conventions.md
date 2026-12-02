# 项目约定（唯一真相源）

本文件是 drop-script 的项目约定与架构约束。各 AI 工具（Trae / Cursor / Claude Code 等）的配置文件只做指针，不重复内容。

改动代码前请读完这一页。

## 项目是什么

drop-script 是一个**跨端写书 App**，适配 macOS 与 iPhone。核心定位：

> 为「一个人写完一本书」服务的 Markdown 写作工具。

- 做：长文写作、章节管理、跨设备续写、AI 可读可写
- 不做：杂志级排版、团队协作、教材公式、图文混排画册

## 三条不可动摇的设计原则

1. **文字交给 Markdown，结构交给 App，排版交给导出。**
   不要把排版信息塞进 Markdown，也不要让 App 依赖某种富文本二进制格式。

2. **`Documents/` 只放用户认得的东西，派生数据一律放 `Application Support/`。**
   索引、缓存、AI 会话都是可重建的，绝不能进 iCloud 容器。

3. **上层只认 ID，不认 URL。**
   View 层不允许出现 `URL`。换存储实现时 UI 必须零改动。

## 技术栈

| 项 | 选型 |
| --- | --- |
| UI | SwiftUI 多平台（非 Catalyst），macOS 14+ / iOS 17+ |
| Bundle ID | `com.dubaohao.dropscript` |
| 工程生成 | XcodeGen（`project.yml` 是唯一真相源，`.xcodeproj` 不入库） |
| 核心逻辑 | 本地 SwiftPM 包 `Packages/DropScriptCore` |
| Markdown | 自研轻量语法扫描（`MarkdownSyntax`），apple/swift-markdown 待接入 |
| 编辑器 | STTextView（TextKit 2），只允许出现在 `App/Editor/ChapterEditorView.swift` |

## 目录结构

```
AGENTS.md                            # 通用 AI 入口（指针，勿在此堆内容）
project.yml                          # 工程定义
Packages/DropScriptCore/             # 纯逻辑，无 UI 依赖，可单测
  Sources/DropScriptCore/
    Models/                          # Book / Chapter / InboxItem
    Storage/                         # DocumentStore 协议 + 文件实现
    Markdown/                        # FrontMatter / 大纲 / 字数 / 块级解析 / HTML
    Export/                          # ZIP 写入与 EPUB 生成
    AI/                              # 消息、DeepSeek 流式客户端、提示词构建
App/
  DropScriptApp.swift                # Scene 定义
  AppDependencies.swift              # 依赖容器（存储实现的唯一入口）
  Library/                           # 书库
  Editor/                            # 书内编辑页（章节列表 + 编辑区 + 预览）
  Inbox/                             # 灵感收件箱
  Export/                            # 系统保存面板使用的 FileDocument
  AI/                                # AI 面板、Keychain 与设置页
docs/design.md                       # 完整技术方案
.agent/                              # 本项目所有 AI 相关内容的唯一真相源
  conventions.md                     # 本文件：项目约定
  README.md                          # .agent 目录约定与变更记录模板
  changes/                           # 一条变更一个文件
  skills/                            # 可复用的操作流程（每个技能一个 SKILL.md）
CHANGELOG.md                         # 面向用户的版本变更记录
.trae/rules/project.md               # Trae 专属入口（只做指针）
```

尚未实现：AI 会话持久化（当前对话只存在内存）。

## 常用命令

```bash
make project      # 生成 DropScript.xcodeproj
make build        # 生成并编译 macOS
make test         # 跑 Core 包测试
make clean        # 清理生成物
```

## 本地验证

- `make test` 验证 Core 逻辑
- `make build` / `make build-ios` 验证两端都能编译
- 当前环境下 `xcodebuild` 需在非沙箱模式运行（Swift 宏插件要启动子进程）

## 代码约定

- **所有函数写中文函数级注释**，说明「做什么」而不是「怎么实现」。
- `DropScriptCore` **不允许 import SwiftUI / AppKit / UIKit**，保持可测试。
- ID 一律是 UUID 字符串；书目录与章节文件名都用 ID，真实标题存在 JSON 或 front-matter 里。
- 章节顺序的**唯一真相源**是 `book.json` 的 `chapterOrder` 数组，front-matter 里不许再写 `order`。
- 写文件一律走 `AtomicWriter`（`.atomic` 选项），不允许直接覆盖。
- 状态管理用 `@Observable`，不要引入 TCA 或第三方响应式框架。

## 变更记录

- 每个可以一句话描述清楚的改动，在 `.agent/changes/` 下追加一条记录，模板见 `.agent/README.md`。
- 记录写「动机、取舍、验证、残留」，不重复 git diff 已经能表达的内容。
- 面向用户的改动同步写进 `CHANGELOG.md` 的「未发布」段；发版时移到对应版本号。
- 同一个流程解释过第二次，就把它写成 `.agent/skills/<name>/SKILL.md`。
- 运行日志、崩溃日志不进仓库：macOS 惯例是 `~/Library/Logs/DropScript/`。
  仓库根目录的 `logs/` 已在 `.gitignore` 中排除，仅用于本地临时排查。

## 数据格式

存储根（用户内容）：

```
Documents/
  Books/<bookUUID>/
    book.json
    chapters/<chapterUUID>.md
    assets/
    notes/
  Inbox/20261202-1930-a1b2.md
```

收件箱条目格式（一条一个文件，文件名即 ID）：

```markdown
---
id: 20261202-1930-a1b2
createdAt: 2026-12-02T19:30:00Z
tags: 灵感, 对话
source: manual
---
雨夜那场戏，可以让他在屋檐下数雨滴。
```

- 文件名固定为 `yyyyMMdd-HHmm-<4位十六进制>.md`，由 `FileDocumentStore` 生成，避免同一分钟重名。
- 状态用位置表达：留在 `Inbox/` = 未处理；转为章节后从收件箱删除。
- 标签在 front-matter 中用逗号分隔，解析时同时兼容中英文逗号。

AI（v0.5）：

- 服务商是 DeepSeek，走 OpenAI 兼容的 `/chat/completions` 流式协议。
- API Key 只存系统钥匙串（service `com.dubaohao.dropscript.ai`，account `deepseek`），
  不写 UserDefaults、书稿目录或 iCloud。
- 默认只发送当前章节正文（末尾 12000 字），不发送整本书。
- AI 生成内容默认进 Inbox（`source: ai`、`tags: AI`），不直接改写书稿。
- 对话内容目前只存在内存，不落盘。

派生数据根（永远本地、不同步）：

```
~/Library/Application Support/com.dubaohao.dropscript/
  Library.sqlite
  Caches/
  Snapshots/<bookUUID>/<chapterUUID>/   # 章节历史版本，每章最多 20 份
  MigrationBackups/<时间戳>/            # 首次启用 iCloud 前的本地整目录备份
```

接 iCloud 后（v0.3），用户内容根会切换到 `<iCloud 容器>/Documents`，相对结构不变；
快照与迁移备份仍留在本机 Application Support。

- 启动时由 `StorageBootstrapper` 解析根目录：iCloud 可用就用容器，未登录 / 未授权 / 容器不可用 / 迁移失败都降级本地，绝不打不开。
- 首次启用 iCloud 时由 `StorageMigrator` 把本地书稿复制过去：只复制云端不存在的书与收件箱文件，迁移前先整体备份，幂等可重复执行。
- 冲突版本不合并正文，另存为 `chapters/<chapterID>.conflict-<时间戳>.md`（`book.json` 与收件箱同理），并按文件名排除，不进入章节列表。

## 已知坑（改代码前必看）

1. **中文输入法**：`hasMarkedText == true` 期间不要刷新语法高亮、不要替换文本，否则候选词会跳光标。
2. **Markdown round-trip**：编辑期间保留原始文本，不要每次输入都从 AST 重新序列化，否则格式会被规范化。
3. **语法高亮**：只给可视区附近上色，且属性写入期间要防止 `textViewDidChangeText` 回环。
4. **iCloud**：`.sqlite` 等高频写入文件不能放进同步目录；多设备写同一文件会产生冲突副本。
5. **未登录 iCloud**：必须能降级到本地根，不允许打不开 App；迁移失败也要降级，不能让用户看到空书库。
6. **iCloud 占位文件与冲突**：书稿读写统一走 `CoordinatedIO`（`NSFileCoordinator`），否则第二台设备上未下载的章节会读失败；冲突版本由 `ConflictResolver` 归档为 `.conflict-<时间>` 文件，不得自动合并。
7. **预览与导出共用解析**：预览与 EPUB 都基于 `MarkdownBlocks`，不要为其中一端单独引入第三方渲染库，否则两边排版会不一致。
8. **EPUB 的 mimetype**：`mimetype` 必须是 ZIP 的第一个条目且不压缩，`ZipArchiveWriter` 统一 store-only 就是为此；改动导出顺序会生成打不开的文件。
9. **API Key**：只能进钥匙串；不要为了调试把它写进 UserDefaults、代码、日志或书稿目录。
10. **AI 上下文**：默认只发当前章节，不要把整本书或用户没有主动选择的内容发给模型；AI 产出默认进 Inbox，不直接覆盖正文。

## 当前阶段

v0.5：DeepSeek AI 助手（当前章节上下文、流式对话、回复存入 Inbox、Key 存钥匙串）。
后续可做 AI 会话持久化与全书检索，不要提前实现。
