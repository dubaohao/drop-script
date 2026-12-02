PROJECT := DropScript.xcodeproj
SCHEME := DropScript
CORE := Packages/DropScriptCore

# 优先用 PATH 里的 xcodegen，没有则回退到 ~/.local/bin
XCODEGEN ?= $(shell command -v xcodegen 2>/dev/null || echo $(HOME)/.local/bin/xcodegen)

.PHONY: help project build build-ios test clean

## 显示可用命令
help:
	@echo "make project    生成 DropScript.xcodeproj"
	@echo "make build      生成工程并编译 macOS 版本"
	@echo "make build-ios  生成工程并编译 iOS 模拟器版本"
	@echo "make test       运行 Core 包单元测试"
	@echo "make clean      清理生成物"

## 由 project.yml 生成 Xcode 工程
project:
	$(XCODEGEN) generate

## 编译 macOS 版本
build: project
	xcodebuild -project $(PROJECT) -scheme $(SCHEME) -destination 'platform=macOS' build

## 编译 iOS 模拟器版本
build-ios: project
	xcodebuild -project $(PROJECT) -scheme $(SCHEME) -destination 'generic/platform=iOS Simulator' build

## 运行 Core 包测试（不依赖 Xcode 工程）
test:
	swift test --package-path $(CORE)

## 清理生成物
clean:
	rm -rf $(PROJECT) $(CORE)/.build
