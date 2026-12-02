# 书库书架视图与自定义封面

- 日期：2026-12-02
- 范围：Packages/DropScriptCore（Models / Storage）、App/Library、CHANGELOG
- 关联提交：（待提交）

## 动机

书库只有列表一种形态，看不到封面，「书」的感觉弱。希望至少支持列表与书架两种展示，
书架里每本书有自己的封面和书名。

## 改动

- `BookMeta` 增加 `coverPath`，把 `Book` 里一直预留的封面字段暴露到书库摘要。
- `DocumentStore` 新增 `coverData(for:)` 与 `setCover(_:for:)`；`FileDocumentStore`
  把封面写入 `assets/cover.<ext>` 并更新 `book.json`，换格式时删除旧文件。
- 新增 `CoverImageFormat`：只读文件头识别 JPEG / PNG / GIF / HEIC，不依赖 UI 框架。
- `LibraryModel` 增加封面缓存 `covers`，`reload()` 时逐本加载；新增写入与导入封面的方法。
- `LibraryView` 增加列表 / 书架切换（分段控件，选择写入 `@AppStorage`），
  书架用自适应 `LazyVGrid` 展示；右键菜单新增「更换封面」。
- 新增 `App/Library/BookShelfView.swift`：书架条目与封面视图。没有自定义封面时，
  用书名首字加由书名稳定哈希决定的渐变色自动生成封面。

## 取舍

- **没有把封面存进 `book.json`**：图片走独立文件、元数据只记相对路径，
  避免 JSON 体积膨胀，也让 iCloud 只同步变化的封面文件。
- **没有重编码图片**：原样保存用户选择的字节，按文件头决定扩展名；
  App 端用 `NSImage` / `UIImage` 解码，避免引入图像处理依赖。
- **自动封面用哈希配色而不是随机色**：同一本书每次打开颜色一致，不会闪烁。
- **封面数据通过 store 读成 `Data`**：View 层不出现文件路径；`fileImporter`
  选中的临时 URL 只在系统面板回调边界出现一次，读完即转为 `Data` 写入 store。

## 验证

- `swift test --package-path Packages/DropScriptCore`：56 个测试通过，
  新增 4 个覆盖默认无封面、写入读回、换格式清理旧文件、文件头识别。
- `make build` 与 `make build-ios` 均 BUILD SUCCEEDED。

## 残留

- 书架封面为固定 3:4 比例，暂不支持不同比例的封面裁切预览。
- 尚未提供删除封面恢复自动生成封面的入口。
- 封面加载在 `reload()` 里串行进行，书很多时可以改成并发。
