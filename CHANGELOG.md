# Changelog

格式参考 [Keep a Changelog](https://keepachangelog.com/zh-CN/1.1.0/)，版本号遵循[语义化版本](https://semver.org/lang/zh-CN/)。

变更的**理由与取舍**写在 `.agent/changes/`，本文件只记录**用户能感知到的变化**。

## [未发布]

### 新增

- AI 助手：编辑页打开 AI 面板，基于当前章节与 DeepSeek 对话，回复流式输出
- AI 回复可一键存入灵感收件箱（来源标记为 `ai`），再决定放进哪本书
- AI 设置：填写 DeepSeek API Key 并选择 `deepseek-chat` / `deepseek-reasoner`；Key 保存在系统钥匙串
- 灵感收件箱：随手记录零散想法，可删除或转为任意一本书的章节；转为章节后自动从收件箱移除
- 编辑器预览：工具栏可在编辑与预览之间切换，预览按标题、段落、列表、引用、代码块排版
- EPUB 导出：书库中右键一本书选择「导出 EPUB」，生成 EPUB 3 文件，包含书名、作者、目录与各章正文
- iCloud 同步：登录 iCloud 且完成签名的构建会把书稿存进 iCloud 容器，未登录或不可用时自动降级本地
- 首次启用 iCloud 时自动迁移本地书稿，迁移前把整个数据目录备份到 `Application Support`
- 冲突处理：多设备同时改同一章时保留双方，生成 `.conflict-<时间>` 副本，不进入章节列表
- 书库显示当前存储位置（iCloud / 本地）与降级原因
- 编辑器换成 STTextView（TextKit 2），支持中文输入法与撤销
- 语法高亮：标题、加粗、斜体、行内代码、代码块、链接、引用、列表与分隔线；只处理可视区，长章节不卡顿
- 大纲：从当前章节标题生成，点击跳转到对应位置
- 实时字数：底部状态栏显示本章与全书字数
- 查找：`⌘F` 打开查找栏，支持忽略大小写与上一处／下一处
- 历史版本：章节自动生成快照（每章最多 20 版），可查看并恢复

### 变更

- 书稿文件读写改用 `NSFileCoordinator` 协调，兼容 iCloud 尚未下载的占位文件
- 迁移备份、章节快照等派生数据始终留在本机，不进入 iCloud
- 从书库打开一本书时在同一窗口内导航，不再每次新开窗口
- 快照存放在 `Application Support` 下，不进入书稿目录、不随 iCloud 同步
- 收件箱条目按 `yyyyMMdd-HHmm-<4位十六进制>.md` 命名，front-matter 记录创建时间、标签与来源

### 修复

- 未开启 App 沙盒时书稿会散落到用户的「文稿」根目录，改为写入 `~/Documents/DropScript/`

## [0.1.0] - 2026-12-02

首个可运行版本。

### 新增

- 书库：新建、打开、删除书
- 章节：新建、删除；顺序由 `book.json` 的 `chapterOrder` 决定
- 编辑：Markdown 纯文本编辑、500ms 防抖自动保存、切后台立即落盘、`⌘S` 手动保存
- 存储：每章一个 `.md`（带 front-matter），每书一个 `book.json`，写入使用原子替换
- 核心包 `DropScriptCore`：模型、`DocumentStore` 协议、文件实现、front-matter 解析、中英文字数统计（9 个单元测试）
- 工程：XcodeGen 双平台（macOS 14 / iOS 17），Makefile 快捷命令
- 文档：README、`.agent/conventions.md`、`docs/design.md`

### 已知限制

- 章节标题不可编辑、不可拖拽排序
- 没有语法高亮、大纲和预览
- 本地构建关闭了代码签名，真机运行需在 `project.yml` 填 `DEVELOPMENT_TEAM`
- 尚未接入 iCloud 同步、导出与 AI
