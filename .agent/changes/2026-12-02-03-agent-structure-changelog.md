# 建立 .agent 单一真相源与 changelog

- 日期：2026-12-02
- 范围：.agent/、.trae/rules/、AGENTS.md、CHANGELOG.md
- 关联提交：（待提交）

## 动机

原来 `AGENTS.md` 和 `.trae/rules/project.md` 各写了一份项目约定，改一处忘一处就会互相矛盾。
而且用户可能换用 Cursor / Claude Code 等其他工具，内容不应该绑死在某个工具的目录里。

## 改动

- 新增 `.agent/conventions.md` 作为项目约定与架构约束的**唯一真相源**
- `AGENTS.md` 与 `.trae/rules/project.md` 退化为指针 + 3 条最易违反的硬约束
- 新增 `.agent/skills/`：`data-migration`、`swiftui-view` 两个操作流程
- 新增根目录 `CHANGELOG.md`，遵循 Keep a Changelog，只记录用户可感知的变化
- `.agent/README.md` 补充工具入口表与 `skills/` 规范

## 取舍

- **没有删除 `.trae/`**：路径被 Trae 写死，改名等于规则失效。
- **入口文件里仍保留 3 条硬约束**：不指望每个工具都会顺着指针去读文件。
- changelog 与 `.agent/changes/` 分工：前者面向用户，后者面向开发者，内容不重复。

## 验证

人工检查了目录结构与三处引用，确认没有残留的 `agent/` 旧路径。

## 残留

- 尚未接入 Cursor / Claude Code，将来新建入口时按 `.agent/README.md` 的表格加指针即可
