---
name: swiftui-view
description: 新增、拆分或重构 SwiftUI 界面时使用，确保遵守项目的分层约束并同时通过 macOS 与 iOS 编译。
---

# 新增 SwiftUI 视图

## 何时使用

- 新增界面或界面组件
- 重构现有视图结构
- 调整窗口与导航结构

## 步骤

1. **先确认数据来源**
   视图只能通过 `DocumentStore`（或持有它的 `@Observable` 模型）拿数据。
   View 里出现 `URL`、`FileManager` 就说明分层错了。

2. **模型放 `@Observable` 类**
   - 属性用普通 `var` / `private(set) var`
   - 异步方法标 `@MainActor`
   - 不要引入 TCA 或第三方响应式框架

3. **文件位置**
   放 `App/<Feature>/`，文件名与类型同名。一个文件一个主要类型。

4. **保持双平台一致**
   优先用系统组件，避免 `#if os(...)` 分支。确需差异时集中在一处，并写注释说明原因。

5. **验证两端**
   ```bash
   make build      # macOS
   make build-ios  # iOS 模拟器
   ```

6. **收尾**
   `CHANGELOG.md` 有用户可见变化就补一条；决策有取舍就写进 `.agent/changes/`。

## 检查清单

- [ ] View 中没有 `URL` / `FileManager` / 直接文件读写
- [ ] 模型是 `@Observable`，异步方法标了 `@MainActor`
- [ ] 没有新增第三方依赖
- [ ] macOS 与 iOS 都能编译通过
- [ ] 空状态有处理（列表为空时不让用户看到一片空白）

## 避免

- 在 View 里做防抖、文件写入等副作用逻辑（放模型里）
- 嵌套两个导航容器（`NavigationStack` 里再放 `NavigationSplitView`）
- 为了省事用 `#if os` 复制一整套视图
