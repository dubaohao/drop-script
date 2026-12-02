# 窗口结构：双窗口改为单窗口导航

- 日期：2026-12-02
- 范围：App/DropScriptApp.swift、App/Library/LibraryView.swift、App/Editor/*
- 关联提交：（待提交）

## 动机

实际点过之后发现：书库点开一本书会再弹一个窗口，原来那个书库窗口还留着，
每次都要手动关。写书时只写一本，多窗口没有收益，只有噪音。

原设计（每本书独立窗口）是为了「多本书并排对照」，但这个场景在写书里频率很低。

## 改动

- 删掉 `WindowGroup(for: BookID.self)`，只保留一个 `WindowGroup`
- 书库改用 `NavigationStack(path:)`，点书时 `path.append(bookID)` 推入编辑页
- 编辑页从 `NavigationSplitView` 改成 `HStack`（章节列表 + 编辑区），
  避免在 `NavigationStack` 里嵌套导航容器
- 章节侧栏不再设置自己的 `navigationTitle`，避免和书名的标题冲突

## 取舍

- **没有改成三栏 `NavigationSplitView`（书 | 章 | 正文）**：
  macOS 上更原生，但要重构选中态与 `EditorModel` 的生命周期；
  先用最少的改动满足「同一个窗口」，手感确认后再考虑。
- 放弃了「并排对照两本书」的能力。以后需要可以加右键菜单
  「在新窗口打开」作为 macOS 可选项，默认仍是单窗口。

## 验证

- macOS 编译通过，重启 App 手动点击：点书推入、返回回到书库

## 残留

- 编辑页在 iPhone 竖屏下左右两栏偏挤，后续需要改成侧栏抽屉或分步导航
