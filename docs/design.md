# drop-script 技术方案

## 1. 产品定位

**为「一个人写完一本书」服务的 Markdown 写作工具。**

- 做：长文写作、章节管理、跨设备续写、AI 可读可写
- 不做：杂志级排版、团队协作、教材公式、图文混排画册

核心判断：**文字交给 Markdown，结构交给 App，排版交给导出。** 三者物理分离，互不污染。

## 2. 技术栈

| 项 | 选型 |
| --- | --- |
| UI 框架 | SwiftUI 多平台（非 Catalyst） |
| 最低版本 | macOS 14.0 / iOS 17.0 |
| Bundle ID | `com.dubaohao.dropscript` |
| iCloud 容器 | `iCloud.com.dubaohao.dropscript`（v0.3 再接） |
| 工程生成 | XcodeGen（`project.yml` 是唯一真相源） |
| 编辑器内核 | STTextView（TextKit 2，v0.2 起） |
| Markdown 解析 | 轻量自研扫描器（v0.2），apple/swift-markdown 后续接入 |
| 预览渲染 | 自研块级解析 `MarkdownBlocks` + SwiftUI `AttributedString`（v0.4） |
| AI | DeepSeek，OpenAI 兼容流式接口（v0.5） |

## 3. 分层架构

```
SwiftUI Views
     ↓  只认 ID，不认 URL
DocumentStore（协议）
     ↓
FileDocumentStore（actor，本地实现） → 未来 CloudFileStore（iCloud）
```

- UI 层不允许出现 `URL`
- 换存储实现时 UI 零改动
- 变更通知走 `AsyncStream`，为后续 iCloud 外部变更预留通路

## 4. 存储设计

### 4.1 两类内容

```
~/Library/Containers/…/Data/Documents/          ← 用户内容，未来整体搬 iCloud
├── Books/
│   └── <bookUUID>/
│       ├── book.json
│       ├── chapters/<chapterUUID>.md
│       ├── assets/
│       └── notes/<noteUUID>.md
└── Inbox/
    └── 20261202-1930-a1b2.md

~/Library/Application Support/com.dubaohao.dropscript/   ← 派生数据，永远本地
├── Library.sqlite        # 索引、全文搜索
├── ai-sessions.sqlite    # AI 会话（v0.5 暂存在内存，预留）
└── Caches/               # 向量、摘要、缩略图
```

规则：**`Documents/` 里只放用户认得的东西。** `.sqlite` 这类高频写入文件放进同步目录会在多设备写入时损坏。

### 4.2 book.json

```json
{
  "id": "8F3A4C1E-...",
  "title": "雨夜",
  "author": "",
  "createdAt": "2026-12-02T19:57:00Z",
  "updatedAt": "2026-12-02T19:57:00Z",
  "chapterOrder": ["C01-...", "C02-..."],
  "coverPath": null
}
```

`chapterOrder` 是章节顺序的**唯一真相源**。改顺序只动数组，文件名不动。

### 4.3 章节 front-matter

```markdown
---
id: C01-...
title: 第三章 雨夜
status: draft
updatedAt: 2026-12-02T19:57:00Z
revision: 12
wordCount: 2841
---

正文……
```

**`order` 不写进 front-matter**，避免和 `book.json` 出现两份互相矛盾的顺序。

### 4.4 Inbox 条目

```markdown
---
id: N2F1A
createdAt: 2026-12-02T19:30:00Z
tags: 灵感,对话
source: manual
---
雨夜那场戏，可以让他在屋檐下数雨滴。
```

一条一个文件，文件名固定为 `yyyyMMdd-HHmm-<4位十六进制>.md`，稳定且不会因同一分钟创建而重名。
状态用**位置**表达：在 `Inbox/` = 未处理，转为章节后从收件箱删除 = 已采纳，删除文件 = 丢弃。

「转为章节」只做一次写入：用灵感正文新建章节并追加到目标书末，正文不做任何格式改写；
标题默认取正文第一行，用户可以在确认框里修改。

## 5. 编辑器

```
编辑区：STTextView（TextKit 2）+ 可视区语法高亮
结构来源：MarkdownSyntax 扫描 tokens -> 大纲 / 字数 / 后续导出
```

STTextView 只允许出现在 `App/Editor/ChapterEditorView.swift`，其他层不得感知。
高亮只处理可视区前后各一段文本，每次输入按 80ms 合并刷新；输入法处于候选词状态时跳过。

必须自己实现：自动保存防抖、原子写入、快捷键、拖图入 `assets/`、查找替换、专注模式。

两个必踩的坑：

1. `hasMarkedText == true` 期间跳过高亮刷新，否则中文候选词会跳光标
2. 编辑期间保留原始文本，**不要每次输入都从 AST 重新序列化**，否则格式被规范化

## 6. 窗口结构

单窗口导航，书库与编辑页在同一个窗口内切换：

```swift
WindowGroup { LibraryView() }        // 唯一窗口

// LibraryView 内部
NavigationStack(path: $path) {
    // 书列表
    .navigationDestination(for: BookID.self) { EditorWindow(bookID: $0) }
}
```

点书时 `path.append(bookID)` 推入编辑页，返回按钮回到书库。
iOS 与 macOS 行为一致，不需要写平台分支。

编辑页内部是左右两栏：左侧章节列表，右侧编辑区。

## 7. 同步与版本

| 能力 | 方案 | 阶段 |
| --- | --- | --- |
| 跨设备同步 | iCloud Drive 容器，启动时根目录可切换 | v0.3 已实现（需签名与 Team ID） |
| 首次迁移 | 本地书稿复制到 iCloud，迁移前整目录备份 | v0.3 已实现 |
| 冲突处理 | 保留双方，生成 `.conflict-<时间>` 副本，绝不自动合并正文 | v0.3 已实现 |
| 日常版本回滚 | `.snapshots/` 每章保留最近 20 版（存于 Application Support） | v0.2 |
| Git | 不做内置，可选出「导出为仓库」 | 不做 |

### 7.1 根目录解析与降级

启动时由 `StorageBootstrapper` 在后台查询 iCloud 容器（不在主线程阻塞）：

- 可用：用户内容根切到 `<iCloud 容器>/Documents`，相对结构不变；
- 未登录 / 未授权 / 容器不可用：降级到本地根，书库照常打开；
- 迁移有失败：同样降级本地，避免用户只看到云端空书库。

派生数据（快照、迁移备份）始终留在本机 `Application Support`，不进同步目录。

### 7.2 首次迁移

`StorageMigrator` 只复制云端不存在的书目录与收件箱文件，绝不覆盖云端已有内容；
迁移前把本地根整体复制到 `Application Support/com.dubaohao.dropscript/MigrationBackups/<时间戳>/`。
迁移幂等：重复执行没有可复制内容时不会重复复制，也不会生成新备份。

### 7.3 冲突与占位文件

- 读取章节 / `book.json` 前用 `ConflictResolver` 收集 `NSFileVersion` 的未解决冲突，另存为 `.conflict-<时间>` 副本，当前文件保持不变。
- 冲突副本按文件名过滤，不进入章节列表。
- 书稿读写统一走 `CoordinatedIO`（`NSFileCoordinator`）：第二台设备上尚未下载的占位文件会在协调读取时等待下载。

### 7.4 启用 iCloud 的步骤

仓库根目录提供 `DropScript.entitlements` 模板（容器 `iCloud.com.dubaohao.dropscript`）。

1. 在 Apple Developer 后台为本 Bundle ID 开启 iCloud Documents；
2. 在 `project.yml` 删除 `CODE_SIGNING_ALLOWED: NO` / `CODE_SIGNING_REQUIRED: NO` / `CODE_SIGN_IDENTITY`，填 `DEVELOPMENT_TEAM`；
3. 取消 `CODE_SIGN_ENTITLEMENTS: DropScript.entitlements` 的注释；
4. `make project` 重新生成工程。

未完成签名的构建会因拿不到 ubiquity 容器而自动降级到本地存储，不影响日常开发。

## 8. 里程碑

| 版本 | 内容 |
| --- | --- |
| **v0.1** | 书库 + 章节增删排序 + 编辑 + 自动保存 + 重启恢复 |
| v0.2 | 语法高亮、大纲、字数、查找、快照 |
| v0.3 | iCloud 同步、冲突处理、未登录降级 |
| v0.4 | Inbox 流转、预览、EPUB 导出（已实现） |
| v0.5 | AI 读写（读同一份 md，写默认进 Inbox）（已实现） |

## 9. 已知风险

| 风险 | 对策 |
| --- | --- |
| 中文输入法跳光标 | marked 期间跳过重绘 |
| 格式 round-trip 漂移 | 编辑期保留原文，仅结构变化时重解析 |
| iCloud 冲突 | 章节级文件切分小冲突面积 + 保留双方 |
| 写入中断丢稿 | 临时文件 + 原子替换 |
| 大章节卡顿 | 一章一文件 + TextKit 2 viewport 布局 |

## 10. AI 读写（v0.5）

- 服务商：DeepSeek，走 OpenAI 兼容的 `/chat/completions`；默认 `deepseek-chat`，可选 `deepseek-reasoner`。
- 客户端：`DropScriptCore/AI/OpenAICompatibleClient`，用 SSE 逐行解析 `data:`，按增量回传给 UI。
- 上下文：书名、当前章节标题与当前章节正文（末尾 12000 字）；不发送整本书。
- 写入：AI 产出不直接改正文，用户点「存为灵感」写入 `Inbox/`，标记 `source: ai`。
- 安全：API Key 存系统钥匙串，不落书稿目录、不同步 iCloud；会话内容暂不落盘。
- 为什么不做内联改写：写书场景里 AI 建议需要作者判断，先进 Inbox 让「采纳」成为一个显式动作。

## 11. 仍未定

- `drop-script` 是否为最终产品名
- 分发方式（App Store / 直接分发）
- 导出优先级（EPUB / PDF / DOCX）
