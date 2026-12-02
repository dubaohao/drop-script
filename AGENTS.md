# AGENTS.md

本仓库所有 AI 上下文以 **`.agent/conventions.md`** 为唯一真相源，变更记录在 **`.agent/changes/`**。
改动代码前请先读这两份文件，本文件只做入口。

## 三条最容易违反的硬约束

1. `Packages/DropScriptCore` 禁止 `import SwiftUI / AppKit / UIKit`。
2. View 层禁止出现 `URL`，只通过 `DocumentStore` 用 ID 访问数据。
3. `Documents/` 只放用户内容；索引、缓存等派生数据放 `Application Support/`。

## 导航

| 想了解 | 看哪里 |
| --- | --- |
| 项目定位、原则、约定、已知坑 | `.agent/conventions.md` |
| 完整技术方案 | `docs/design.md` |
| 历史变更的理由与取舍 | `.agent/changes/` |
| 可复用的操作流程 | `.agent/skills/` |
| 版本变更历史 | `CHANGELOG.md` |
| 当前功能状态 | `README.md` |
