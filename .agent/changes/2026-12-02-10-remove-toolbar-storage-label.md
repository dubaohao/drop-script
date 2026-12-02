# 移除工具栏里被挤扁的存储状态标签

- 日期：2026-12-02
- 范围：App/Library/LibraryView
- 关联提交：（待提交）

## 动机

书库工具栏最右侧的「本地 / iCloud」标签在宽度不足时被压缩成一条灰竖条，
看不出是什么控件；而它表达的信息和顶部提示条（iCloud 不可用时降级本地）重复。

## 改动

- 删除工具栏中的 `storageStatusLabel` 及其定义。
- 存储位置与降级原因仍由顶部提示条展示（`location?.fallbackReason`）。

## 取舍

- 没有改成纯图标：顶部提示条已经覆盖同样信息，再加图标属于重复。
- `location` 属性保留，提示条仍在用。

## 验证

- `make build`：macOS 编译通过。
- `make build-ios`：iOS 模拟器编译通过。
