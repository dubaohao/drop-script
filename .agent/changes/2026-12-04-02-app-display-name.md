# 应用显示名改为「Drop Script」

- 日期：2026-12-04
- 范围：project.yml
- 关联提交：（待提交）

## 动机

菜单栏、Dock、Finder 显示的应用名是连写的 `DropScript`，两个单词之间没有空格，读起来像缩写。

## 改动

- `PRODUCT_NAME` 由 `DropScript` 改为 `Drop Script`。
- 显式补 `INFOPLIST_KEY_CFBundleName: Drop Script`，与已有的 `INFOPLIST_KEY_CFBundleDisplayName` 保持一致。

## 取舍

- `CFBundleName` 由 `PRODUCT_NAME` 推导，单独设置 `INFOPLIST_KEY_CFBundleName` 不会覆盖生成结果，因此直接改 `PRODUCT_NAME`。
- 代价是构建产物变为 `Drop Script.app`（文件名带空格）。仓库内没有脚本或代码依赖该文件名；Bundle Identifier（`com.dubaohao.dropscript`）、target 名与 scheme 名保持不变。

## 验证

- `make build` / `make build-ios` 均 BUILD SUCCEEDED。
- 产物 `Drop Script.app` 的 Info.plist：`CFBundleName` / `CFBundleDisplayName` / `CFBundleExecutable` 均为 `Drop Script`。
- 已对产物执行 `lsregister -f` 刷新 LaunchServices 注册。

## 残留

- 系统若仍缓存旧名称，注销重登或重启 Dock 后生效。
