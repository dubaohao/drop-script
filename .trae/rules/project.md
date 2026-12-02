# 项目规则（Trae 入口）

本文件只做转发，**内容以 `.agent/conventions.md` 为准**，不要在这里新增规则，避免两处维护。

改动代码前请先读：

- `.agent/conventions.md` — 项目定位、设计原则、代码约定、已知坑
- `.agent/changes/` — 历史变更的动机与取舍

## 三条最容易违反的硬约束

1. `Packages/DropScriptCore` 禁止 `import SwiftUI / AppKit / UIKit`。
2. View 层禁止出现 `URL`，只通过 `DocumentStore` 用 ID 访问数据。
3. `Documents/` 只放用户内容；索引、缓存等派生数据放 `Application Support/`。

## 收尾要求

完成一个可描述的改动后，在 `.agent/changes/` 追加一条记录（模板见 `.agent/README.md`），写清动机、取舍、验证、残留。
