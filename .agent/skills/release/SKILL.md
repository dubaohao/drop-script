---
name: release
description: 用户说「发布」「发版」「打个 tag」「出个版本」时使用，按固定顺序完成版本号、CHANGELOG、提交、tag 与 GitHub Release。
---

# 发布版本

## 何时使用

用户明确表示要发布新版本时。日常提交、修 bug、加功能都不要走这个流程。

## 前置检查

- [ ] 工作区干净（`git status` 无改动）
- [ ] `make test` 通过
- [ ] `make build` 与 `make build-ios` 通过
- [ ] `gh auth status` 已登录，`origin` 指向正确仓库

任何一项不通过就先修，不要带问题发版。

## 步骤

### 1. 确定版本号

按语义化版本判断：只修 bug 升 PATCH，加功能升 MINOR，破坏兼容升 MAJOR。

改 `project.yml`：

```yaml
MARKETING_VERSION: "0.2.0"    # 用户看到的版本号
CURRENT_PROJECT_VERSION: "2"  # 构建号，每次发版递增
```

然后 `make project` 重新生成工程。**不要手动改 `.xcodeproj` 里的版本号**——工程是生成物。

### 2. 写 CHANGELOG

把 `[未发布]` 下的内容整理成新的版本段，日期用发布当天：

```markdown
## [0.2.0] - 2026-12-03

### 新增
- ...

## [未发布]
```

只写用户能感知的变化，按「新增 / 变更 / 修复」分类。技术细节留在 `.agent/changes/`。

### 3. 提交

```bash
git add -A
git commit -m "chore(release): 0.2.0"
```

### 4. 打 tag

```bash
git tag -a v0.2.0 -m "0.2.0"
```

tag 统一 `v` 前缀 + 版本号，用 annotated tag（`-a`）。不要用轻量 tag，也不要把变更说明塞进 tag 正文——说明只放 changelog 和 release。

### 5. 推送

```bash
git push origin master
git push origin v0.2.0
```

先推分支再推 tag，避免 tag 指向一个还没推上去的提交。

### 6. 创建 GitHub Release

从 CHANGELOG 的对应版本段提取说明，写入临时文件后创建：

```bash
gh release create v0.2.0 --title "0.2.0" --notes-file /tmp/release-notes.md
```

预发布（beta / rc）加 `--prerelease`。

### 7. 校验

```bash
git tag -n
gh release view v0.2.0
```

## 检查清单

- [ ] `project.yml` 版本号已更新，工程已重新生成
- [ ] `CHANGELOG.md` 有对应版本段，日期正确
- [ ] 提交信息为 `chore(release): X.Y.Z`
- [ ] tag 是 annotated 且指向发布提交
- [ ] 分支与 tag 都已推送
- [ ] Release 说明与 CHANGELOG 一致

## 注意

- **推送与创建 Release 是对外操作**：执行前把版本号和变更摘要给用户确认一次。
- 已推送的 tag 不要移动或重打。发错了就升一个 PATCH 版本重发。
- 当前工程本地构建关闭了代码签名。只发 GitHub Release 不需要签名；
  要打包 `.app` / `.ipa` 分发或上 TestFlight，必须先填 `DEVELOPMENT_TEAM` 并恢复签名。
