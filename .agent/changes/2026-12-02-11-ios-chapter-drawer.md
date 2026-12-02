# iOS 章节侧栏改为抽屉

- 日期：2026-12-02
- 范围：App/Editor/EditorWindow
- 关联提交：（待提交）

## 动机

编辑页原来是「章节侧栏 + 正文」固定并排的桌面布局。iPhone 竖屏宽度约 390pt，
侧栏最少占 180pt，正文只剩约 200pt，几乎无法写作。

## 改动

- `#if os(macOS)`：保留侧栏并排、AI 面板并排。
- iOS：
  - 正文占满宽度，章节侧栏移入 `.sheet`（medium / large 两档）。
  - 工具栏左侧新增「章节」按钮唤起抽屉。
  - 抽屉内用 `NavigationStack`，带「完成」按钮。
  - 选中章节后自动收起抽屉，直接回到正文。

## 取舍

- 用 sheet 而不是自绘抽屉：iOS 原生手势与可访问性都现成，代码改动最小。
- 没有改成 `NavigationSplitView`：会改变现有 `NavigationStack` 的导航结构，
  可能影响「书库 → 编辑页」的路径与返回行为。
- macOS 逻辑完全未动。

## 验证

- `make build`：macOS 编译通过。
- `make build-ios`：iOS 模拟器编译通过。
- 待人工确认：iPhone 上抽屉的唤起、选章自动收起、正文宽度。

## 残留

- AI 面板在 iOS 仍是 sheet，与章节抽屉互不冲突。
- 未在真机上验证键盘弹出时抽屉的避让。
