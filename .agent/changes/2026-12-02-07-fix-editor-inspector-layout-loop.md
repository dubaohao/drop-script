# 修复进入编辑页时窗口布局死循环

- 日期：2026-12-02
- 范围：App/Editor/ChapterEditorView.swift
- 关联提交：（待提交）

## 动机

实际运行后点进任意一本书，窗口立刻卡住。Xcode 断在
`+[NSApplication _crashOnException:]`，控制台最后一条是 AppKit 的断言：

```
The window has been marked as needing another Update Constraints in Window pass,
but it has already had more Update Constraints in Window passes than there are views in the window.
```

即 Auto Layout 在自己的更新循环里反复要求再来一轮，主线程被占满，不是存储或数据的问题。

## 改动

- 编辑页的大纲面板不再使用 `.inspector(isPresented:)`，改为编辑器区域内嵌的右栏
  （展开时占 220pt 宽，见 `ChapterEditorView` 的 `HStack`）。
- 大纲按钮、内容与点击跳转行为保持不变。

## 取舍

- **没有删掉大纲功能**：问题出在 `.inspector` 与 `NavigationStack` destination 的组合，
  而不是大纲本身，内嵌栏能保留全部能力。
- **没有改成 `.sheet`**：大纲需要常驻可见、边写边看，弹出面板会打断写作。

## 验证

- `make build`：macOS 编译通过。
- `make build-ios`：iOS 模拟器编译通过。
- 待人工验证：点进书、展开/收起大纲、返回书库。

## 残留

- 若卡死仍在，下一个怀疑点是编辑页里多组 `.toolbar`（侧栏、编辑区、窗口各一组）
  在 push 时合并到窗口 toolbar，同样可能触发约束循环。
