import SwiftUI
import DropScriptCore
import STTextView

#if os(macOS)
import AppKit
private typealias EditorColor = NSColor
private typealias EditorFont = NSFont
#else
import UIKit
private typealias EditorColor = UIColor
private typealias EditorFont = UIFont
#endif

/// 章节编辑区：查找栏 + 编辑器 + 字数状态栏
struct ChapterEditorView: View {
    let model: EditorModel

    @State private var isFinding = false
    @State private var query = ""
    @State private var matches: [NSRange] = []
    @State private var activeMatchIndex = 0
    @State private var scrollTarget: NSRange?
    @State private var showSnapshots = false
    @State private var showOutline = false
    @State private var showsPreview = false
    @State private var outlineItems: [OutlineItem] = []
    @FocusState private var isFindFieldFocused: Bool

    var body: some View {
        @Bindable var model = model

        Group {
            if model.selectedChapterID == nil {
                ContentUnavailableView(
                    "选择一个章节",
                    systemImage: "doc.text",
                    description: Text("从左侧选择章节，或新建一章开始写")
                )
            } else {
                VStack(spacing: 0) {
                    if isFinding, !showsPreview {
                        findBar
                        Divider()
                    }

                    // 大纲用内嵌右栏而不是 .inspector：
                    // .inspector 挂在 NavigationStack 的 destination 上会让窗口
                    // 陷入 "Update Constraints in Window" 的布局循环，进入编辑页即卡死。
                    HStack(spacing: 0) {
                        if showsPreview {
                            PreviewPane(markdown: model.text)
                        } else {
                            MarkdownTextView(
                                text: $model.text,
                                documentID: model.selectedChapterID?.rawValue ?? "",
                                findRanges: matches,
                                activeFindRange: activeMatch,
                                scrollTarget: scrollTarget
                            )
                        }

                        if showOutline {
                            Divider()
                            OutlinePanel(items: outlineItems) { item in
                                scrollTarget = item.range
                            }
                            .frame(width: 220)
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)

                    Divider()
                    statusBar
                }
                .onChange(of: model.text) { _, _ in
                    model.textDidChange()
                    if showOutline {
                        outlineItems = MarkdownOutline.headings(in: model.text)
                    }
                    if isFinding {
                        refreshMatches()
                    }
                }
            }
        }
        .frame(minWidth: 320)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button {
                    toggleFind()
                } label: {
                    Label("查找", systemImage: "magnifyingglass")
                }
                .keyboardShortcut("f", modifiers: .command)
            }

            ToolbarItem(placement: .primaryAction) {
                Button {
                    togglePreview()
                } label: {
                    Label(showsPreview ? "编辑" : "预览", systemImage: showsPreview ? "pencil" : "eye")
                }
            }

            ToolbarItem(placement: .primaryAction) {
                Button {
                    showOutline.toggle()
                } label: {
                    Label("大纲", systemImage: "list.bullet.indent")
                }
            }

            ToolbarItem(placement: .primaryAction) {
                Button {
                    showSnapshots = true
                } label: {
                    Label("历史版本", systemImage: "clock.arrow.circlepath")
                }
            }

            ToolbarItem(placement: .primaryAction) {
                Button {
                    Task { await model.saveNow() }
                } label: {
                    Label("立即保存", systemImage: "square.and.arrow.down")
                }
                .keyboardShortcut("s", modifiers: .command)
            }
        }
        .sheet(isPresented: $showSnapshots) {
            SnapshotHistoryView(model: model)
        }
        .onChange(of: showOutline) { _, newValue in
            guard newValue else { return }
            outlineItems = MarkdownOutline.headings(in: model.text)
        }
        .onChange(of: isFinding) { _, newValue in
            guard newValue else {
                matches = []
                return
            }
            isFindFieldFocused = true
            let found = Self.findRanges(of: query, in: model.text)
            matches = found
            scrollTarget = found.first
        }
        .onChange(of: query) { _, newValue in
            activeMatchIndex = 0
            let found = Self.findRanges(of: newValue, in: model.text)
            matches = found
            scrollTarget = found.first
        }
    }

    /// 顶部查找栏：输入、匹配计数与上一处/下一处
    private var findBar: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(.secondary)

            TextField("查找", text: $query)
                .textFieldStyle(.plain)
                .focused($isFindFieldFocused)
                .onSubmit { step(1) }

            if !query.isEmpty {
                Text(matches.isEmpty ? "无结果" : "\(min(activeMatchIndex + 1, matches.count))/\(matches.count)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }

            Button {
                step(-1)
            } label: {
                Image(systemName: "chevron.up")
            }
            .disabled(matches.isEmpty)

            Button {
                step(1)
            } label: {
                Image(systemName: "chevron.down")
            }
            .disabled(matches.isEmpty)

            Button {
                isFinding = false
            } label: {
                Image(systemName: "xmark.circle.fill")
                    .foregroundStyle(.secondary)
            }
            .buttonStyle(.plain)
            .keyboardShortcut(.cancelAction)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(.bar)
    }

    /// 底部状态栏：本章与全书实时字数
    private var statusBar: some View {
        HStack {
            Text("本章 \(model.currentWordCount) 字")
            Spacer()
            Text("全书 \(model.totalWordCount) 字")
        }
        .font(.caption)
        .foregroundStyle(.secondary)
        .monospacedDigit()
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
        .background(.bar)
    }

    /// 当前定位到的匹配项
    private var activeMatch: NSRange? {
        guard !matches.isEmpty else { return nil }
        return matches[min(activeMatchIndex, matches.count - 1)]
    }

    /// 重新计算当前查找词的全部分布
    private func refreshMatches() {
        matches = Self.findRanges(of: query, in: model.text)
    }

    /// 切换编辑与预览；进入预览时收起查找栏
    private func togglePreview() {
        showsPreview.toggle()
        if showsPreview {
            isFinding = false
            isFindFieldFocused = false
        }
    }

    /// 打开或收起查找栏
    private func toggleFind() {
        isFinding.toggle()
        if !isFinding {
            isFindFieldFocused = false
        }
    }

    /// 在匹配项之间前后移动
    private func step(_ delta: Int) {
        let found = matches
        guard !found.isEmpty else { return }

        activeMatchIndex = (activeMatchIndex + delta + found.count) % found.count
        scrollTarget = found[activeMatchIndex]
    }

    /// 在文本中查找全部不重叠的匹配，忽略大小写
    private static func findRanges(of query: String, in text: String) -> [NSRange] {
        guard !query.isEmpty else { return [] }

        let ns = text as NSString
        var results: [NSRange] = []
        var searchRange = NSRange(location: 0, length: ns.length)

        while searchRange.length > 0 {
            let found = ns.range(of: query, options: [.caseInsensitive], range: searchRange)
            guard found.location != NSNotFound else { break }

            results.append(found)
            let next = NSMaxRange(found)
            guard next < ns.length else { break }

            searchRange = NSRange(location: next, length: ns.length - next)
            if results.count >= 2000 { break }
        }
        return results
    }
}

/// 跨平台编辑器主题：字体、颜色与段落样式集中在这里
private enum EditorTheme {
    static let bodySize: CGFloat = 15

    /// 正文默认字体
    static var bodyFont: EditorFont {
        EditorFont.monospacedSystemFont(ofSize: bodySize, weight: .regular)
    }

    /// 正文默认颜色
    static var bodyColor: EditorColor {
        #if os(macOS)
        return .labelColor
        #else
        return .label
        #endif
    }

    /// 次要文字颜色
    static var secondaryColor: EditorColor {
        #if os(macOS)
        return .secondaryLabelColor
        #else
        return .secondaryLabel
        #endif
    }

    /// 强调色
    static var accentColor: EditorColor {
        #if os(macOS)
        return .controlAccentColor
        #else
        return .tintColor
        #endif
    }

    /// 行内代码背景
    static var codeBackground: EditorColor {
        #if os(macOS)
        return NSColor.quaternaryLabelColor.withAlphaComponent(0.2)
        #else
        return .secondarySystemFill
        #endif
    }

    /// 查找命中背景
    static var findBackground: EditorColor {
        EditorColor.systemYellow.withAlphaComponent(0.35)
    }

    /// 当前查找命中背景
    static var activeFindBackground: EditorColor {
        EditorColor.systemOrange.withAlphaComponent(0.55)
    }

    /// 正文基础属性
    static var baseAttributes: [NSAttributedString.Key: Any] {
        [
            .font: bodyFont,
            .foregroundColor: bodyColor,
            .paragraphStyle: paragraphStyle
        ]
    }

    /// 统一的行距
    static var paragraphStyle: NSParagraphStyle {
        let style = NSMutableParagraphStyle()
        style.lineSpacing = 5
        return style
    }

    /// 标题字号随级别递减
    static func headingSize(level: Int) -> CGFloat {
        switch level {
        case 1: return 24
        case 2: return 20
        case 3: return 17
        default: return bodySize
        }
    }
}

/// SwiftUI 包装的 STTextView。
/// 全项目只有这个文件直接依赖 STTextView，换编辑器时只需改这里。
private struct MarkdownTextView: View {
    @Binding var text: String
    let documentID: String
    let findRanges: [NSRange]
    let activeFindRange: NSRange?
    let scrollTarget: NSRange?

    var body: some View {
        MarkdownTextViewRepresentable(
            text: $text,
            documentID: documentID,
            findRanges: findRanges,
            activeFindRange: activeFindRange,
            scrollTarget: scrollTarget
        )
    }
}

// MARK: - macOS

#if os(macOS)
private struct MarkdownTextViewRepresentable: NSViewRepresentable {
    @Binding var text: String
    let documentID: String
    let findRanges: [NSRange]
    let activeFindRange: NSRange?
    let scrollTarget: NSRange?

    /// 创建负责文本同步与高亮的协调器
    func makeCoordinator() -> EditorCoordinator {
        let binding = _text
        return EditorCoordinator { binding.wrappedValue = $0 }
    }

    /// 创建可滚动的 STTextView 并完成基础配置
    func makeNSView(context: Context) -> NSScrollView {
        let scrollView = STTextView.scrollableTextView()
        scrollView.hasVerticalScroller = true
        scrollView.autohidesScrollers = true
        scrollView.contentInsets = NSEdgeInsets(top: 16, left: 16, bottom: 16, right: 16)

        guard let textView = scrollView.documentView as? STTextView else {
            return scrollView
        }

        textView.isHorizontallyResizable = false
        textView.textContainer.lineFragmentPadding = 0
        textView.isAutomaticSpellingCorrectionEnabled = false
        textView.isAutomaticTextReplacementEnabled = false
        textView.isAutomaticQuoteSubstitutionEnabled = false
        textView.isContinuousSpellCheckingEnabled = false

        context.coordinator.attach(to: textView, scrollView: scrollView)
        context.coordinator.sync(
            text: text,
            documentID: documentID,
            findRanges: findRanges,
            activeFindRange: activeFindRange,
            scrollTarget: scrollTarget
        )
        return scrollView
    }

    /// 把 SwiftUI 的最新状态同步给协调器
    func updateNSView(_ scrollView: NSScrollView, context: Context) {
        context.coordinator.sync(
            text: text,
            documentID: documentID,
            findRanges: findRanges,
            activeFindRange: activeFindRange,
            scrollTarget: scrollTarget
        )
    }

    /// 视图销毁时移除滚动监听
    static func dismantleNSView(_ scrollView: NSScrollView, coordinator: EditorCoordinator) {
        coordinator.detach()
    }
}
#else
private struct MarkdownTextViewRepresentable: UIViewRepresentable {
    @Binding var text: String
    let documentID: String
    let findRanges: [NSRange]
    let activeFindRange: NSRange?
    let scrollTarget: NSRange?

    /// 创建负责文本同步与高亮的协调器
    func makeCoordinator() -> EditorCoordinator {
        let binding = _text
        return EditorCoordinator { binding.wrappedValue = $0 }
    }

    /// 创建 STTextView 并关闭会影响中文写作的自动替换
    func makeUIView(context: Context) -> STTextView {
        let textView = STTextView()
        textView.isHorizontallyResizable = false
        textView.textContainerInset = UIEdgeInsets(top: 16, left: 16, bottom: 16, right: 16)
        textView.autocorrectionType = .no
        textView.autocapitalizationType = .none
        textView.smartQuotesType = .no
        textView.smartDashesType = .no
        textView.smartInsertDeleteType = .no
        textView.keyboardDismissMode = .interactive

        context.coordinator.attach(to: textView)
        context.coordinator.sync(
            text: text,
            documentID: documentID,
            findRanges: findRanges,
            activeFindRange: activeFindRange,
            scrollTarget: scrollTarget
        )
        return textView
    }

    /// 把 SwiftUI 的最新状态同步给协调器
    func updateUIView(_ textView: STTextView, context: Context) {
        context.coordinator.sync(
            text: text,
            documentID: documentID,
            findRanges: findRanges,
            activeFindRange: activeFindRange,
            scrollTarget: scrollTarget
        )
    }

    /// 视图销毁时移除滚动监听
    static func dismantleUIView(_ textView: STTextView, coordinator: EditorCoordinator) {
        coordinator.detach()
    }
}
#endif

// MARK: - 协调器

/// 连接 SwiftUI 与 STTextView：同步文本、按可视区做语法高亮、响应查找与大纲跳转
@MainActor
private final class EditorCoordinator: NSObject, STTextViewDelegate {
    private let onChange: (String) -> Void
    private weak var textView: STTextView?

    #if os(macOS)
    private weak var scrollView: NSScrollView?
    #else
    private var offsetObservation: NSKeyValueObservation?
    #endif

    private var lastDocumentID = ""
    private var lastScrollTarget: NSRange?
    private var lastKnownText = ""
    private var findRanges: [NSRange] = []
    private var activeFindRange: NSRange?
    private var isApplyingModelText = false
    private var isHighlighting = false
    private var highlightGeneration = 0

    /// 用文本回写闭包构造协调器
    init(onChange: @escaping (String) -> Void) {
        self.onChange = onChange
        super.init()
    }

    /// 绑定文本视图并安装滚动监听
    func attach(to textView: STTextView) {
        self.textView = textView
        textView.textDelegate = self
        textView.allowsUndo = true
        textView.font = EditorTheme.bodyFont
        textView.textColor = EditorTheme.bodyColor
        textView.defaultParagraphStyle = EditorTheme.paragraphStyle

        #if !os(macOS)
        offsetObservation = textView.observe(\.contentOffset, options: [.new]) { [weak self] _, _ in
            Task { @MainActor in
                self?.scheduleHighlight(after: 0.05)
            }
        }
        #endif
    }

    #if os(macOS)
    /// macOS：额外监听滚动视图的可见区域变化
    func attach(to textView: STTextView, scrollView: NSScrollView) {
        attach(to: textView)
        self.scrollView = scrollView
        scrollView.contentView.postsBoundsChangedNotifications = true
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(viewportDidScroll),
            name: NSView.boundsDidChangeNotification,
            object: scrollView.contentView
        )
    }

    /// 滚动时重新给新出现的可视区上色
    @objc private func viewportDidScroll() {
        scheduleHighlight(after: 0.05)
    }
    #endif

    /// 移除监听与代理，避免视图销毁后继续回调
    func detach() {
        #if os(macOS)
        NotificationCenter.default.removeObserver(self)
        #else
        offsetObservation = nil
        #endif
        textView?.textDelegate = nil
        highlightGeneration += 1
    }

    /// 接收 SwiftUI 的最新参数，按需更新文本、查找高亮与滚动位置
    func sync(
        text: String,
        documentID: String,
        findRanges: [NSRange],
        activeFindRange: NSRange?,
        scrollTarget: NSRange?
    ) {
        guard let textView else { return }

        self.findRanges = findRanges
        self.activeFindRange = activeFindRange

        if documentID != lastDocumentID {
            lastDocumentID = documentID
            applyModelText(text, to: textView, resetSelection: true)
        } else if (textView.text ?? "") != text, !hasMarkedText {
            applyModelText(text, to: textView, resetSelection: false)
        }

        if let scrollTarget, scrollTarget != lastScrollTarget {
            lastScrollTarget = scrollTarget
            reveal(scrollTarget, in: textView)
        }

        scheduleHighlight(after: 0.02)
    }

    /// 输入法正在拼写候选词时不要改动文本或属性
    private var hasMarkedText: Bool {
        #if os(macOS)
        return textView?.hasMarkedText() ?? false
        #else
        return textView?.markedTextRange != nil
        #endif
    }

    /// 用外部状态替换编辑器全文；切换章节时回到文首
    private func applyModelText(_ text: String, to textView: STTextView, resetSelection: Bool) {
        isApplyingModelText = true
        textView.text = text
        lastKnownText = text
        isApplyingModelText = false

        if resetSelection {
            textView.undoManager?.removeAllActions()
            textView.textSelection = NSRange(location: 0, length: 0)
            textView.scrollRangeToVisible(NSRange(location: 0, length: 0))
        }
        scheduleHighlight(after: 0.05)
    }

    /// 选中并滚动到指定范围，供查找与大纲使用
    private func reveal(_ range: NSRange, in textView: STTextView) {
        let length = ((textView.text ?? "") as NSString).length
        guard range.location >= 0, range.location <= length else { return }

        let target = NSIntersectionRange(range, NSRange(location: 0, length: length))
        guard target.length > 0 || range.length == 0 else { return }

        textView.textSelection = target
        textView.scrollRangeToVisible(target)
        scheduleHighlight(after: 0.05)
    }

    /// 合并短时间内的多次刷新请求，避免每个按键都重算高亮
    private func scheduleHighlight(after delay: TimeInterval) {
        highlightGeneration += 1
        let generation = highlightGeneration

        DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
            Task { @MainActor in
                guard let self, generation == self.highlightGeneration else { return }
                self.highlightNow()
            }
        }
    }

    /// 只给可视区域附近上色，长章节也不会因全量刷新而卡顿
    private func highlightNow() {
        guard let textView, !hasMarkedText else { return }

        let text = textView.text ?? ""
        guard !text.isEmpty else { return }

        let ns = text as NSString
        let visible = visibleRange(in: textView, text: ns)
        guard visible.length > 0 else { return }

        isHighlighting = true
        defer { isHighlighting = false }

        textView.setAttributes(EditorTheme.baseAttributes, range: visible)

        for token in MarkdownSyntax.tokens(in: text) {
            let target = NSIntersectionRange(token.range, visible)
            guard target.length > 0 else { continue }
            textView.addAttributes(style(for: token.kind), range: target)
        }

        for range in findRanges {
            let target = NSIntersectionRange(range, visible)
            guard target.length > 0 else { continue }
            textView.addAttributes([.backgroundColor: EditorTheme.findBackground], range: target)
        }

        if let activeFindRange {
            let target = NSIntersectionRange(activeFindRange, visible)
            if target.length > 0 {
                textView.addAttributes([.backgroundColor: EditorTheme.activeFindBackground], range: target)
            }
        }

        // 新输入的字符统一用基础样式，避免继承标题的大字号
        textView.typingAttributes = EditorTheme.baseAttributes
    }

    /// 计算需要上色的范围：可视区前后各扩一段，并对齐到行边界
    private func visibleRange(in textView: STTextView, text: NSString) -> NSRange {
        guard text.length > 0 else { return NSRange(location: 0, length: 0) }

        guard let viewport = textView.textLayoutManager.textViewportLayoutController.viewportRange else {
            return text.lineRange(for: NSRange(location: 0, length: min(text.length, 4000)))
        }

        let raw = NSRange(viewport, in: textView.textContentManager)
        let start = max(0, raw.location - 800)
        let end = min(text.length, NSMaxRange(raw) + 800)
        guard end > start else { return NSRange(location: 0, length: 0) }

        return text.lineRange(for: NSRange(location: start, length: end - start))
    }

    /// 不同语法片段对应的显示样式
    private func style(for kind: MarkdownTokenKind) -> [NSAttributedString.Key: Any] {
        switch kind {
        case let .heading(level):
            return [.font: EditorFont.monospacedSystemFont(ofSize: EditorTheme.headingSize(level: level), weight: .bold)]
        case .bold:
            return [.font: EditorFont.monospacedSystemFont(ofSize: EditorTheme.bodySize, weight: .bold)]
        case .italic:
            return [.obliqueness: 0.18]
        case .inlineCode:
            return [
                .foregroundColor: EditorTheme.accentColor,
                .backgroundColor: EditorTheme.codeBackground
            ]
        case .codeFence:
            return [.foregroundColor: EditorTheme.secondaryColor]
        case .link:
            return [
                .foregroundColor: EditorTheme.accentColor,
                .underlineStyle: NSUnderlineStyle.single.rawValue
            ]
        case .blockquoteMarker, .listMarker:
            return [.foregroundColor: EditorTheme.accentColor]
        case .horizontalRule:
            return [.foregroundColor: EditorTheme.secondaryColor]
        }
    }

    /// 用户输入后回写 SwiftUI 绑定，并安排一次高亮
    func textViewDidChangeText(_ notification: Notification) {
        guard !isApplyingModelText, !isHighlighting, let textView else { return }

        let current = textView.text ?? ""
        guard current != lastKnownText else { return }

        lastKnownText = current
        onChange(current)
        scheduleHighlight(after: 0.08)
    }
}
