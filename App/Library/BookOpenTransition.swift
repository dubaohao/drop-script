import SwiftUI
import DropScriptCore

/// 书架格子在屏幕上的位置，用于「打开书」动画的起点
struct BookFramePreferenceKey: PreferenceKey {
    static var defaultValue: [BookID: CGRect] = [:]

    static func reduce(value: inout [BookID: CGRect], nextValue: () -> [BookID: CGRect]) {
        value.merge(nextValue()) { _, new in new }
    }
}

/// 打开书的过渡层：封面放大到全屏后，右下角折起，折线向左上推进，露出下面的编辑页
struct BookOpenOverlay: View {
    let book: BookMeta
    let cover: Data?
    let startFrame: CGRect
    /// 是否已经放大到全屏
    let expanded: Bool
    /// 折角进度：0 平整，1 折起最大
    let progress: Double
    /// 折角完成后是否已淡出
    let fading: Bool

    var body: some View {
        GeometryReader { proxy in
            let origin = proxy.frame(in: .global).origin
            let rect = expanded
                ? CGRect(origin: .zero, size: proxy.size)
                : startRect(origin: origin, container: proxy.size)

            PageCurl(progress: progress) {
                // 正面：封面
                BookCoverView(title: book.title, imageData: cover)
                    .overlay(alignment: .leading) {
                        LinearGradient(
                            colors: [.black.opacity(0.28), .clear],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                        .frame(width: 26)
                    }
            }
            .frame(width: rect.width, height: rect.height)
            .clipShape(RoundedRectangle(cornerRadius: expanded ? 0 : 8, style: .continuous))
            .opacity(fading ? 0 : 1)
            .offset(x: rect.minX, y: rect.minY)
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
    }

    /// 起点：以书架格子的高度为准，保持封面 3:4 比例；
    /// 拿不到格子位置时退化为屏幕中央的一本小书，保证过渡一定可见
    private func startRect(origin: CGPoint, container: CGSize) -> CGRect {
        if startFrame == .zero {
            let height = min(container.height * 0.4, 300)
            let width = height * 0.75
            return CGRect(
                x: (container.width - width) / 2 - origin.x,
                y: (container.height - height) / 2 - origin.y,
                width: width,
                height: height
            )
        }

        let width = startFrame.height * 0.75
        return CGRect(
            x: startFrame.midX - width / 2 - origin.x,
            y: startFrame.minY - origin.y,
            width: width,
            height: startFrame.height
        )
    }
}

// MARK: - 折角几何

/// 折角边长随进度增长；走到 W + H 时折线越过左上角，封面被完整折走
private func curlLength(in rect: CGRect, progress: Double) -> CGFloat {
    (rect.width + rect.height) * max(0, min(1, progress))
}

/// 折线两端的点：右边上的 A、底边上的 B
private func curlPoints(in rect: CGRect, progress: Double) -> (a: CGPoint, b: CGPoint) {
    let d = curlLength(in: rect, progress: progress)
    return (
        CGPoint(x: rect.maxX, y: rect.maxY - d),
        CGPoint(x: rect.maxX - d, y: rect.maxY)
    )
}

/// 未被折起的封面：整个矩形挖掉右下角的三角形
private struct UncurledShape: Shape {
    var progress: Double

    func path(in rect: CGRect) -> Path {
        let (a, b) = curlPoints(in: rect, progress: progress)
        var path = Path(CGRect(origin: .zero, size: rect.size))
        path.move(to: a)
        path.addLine(to: b)
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        path.closeSubpath()
        return path
    }
}

/// 折起的纸背：折线沿途镜像后落在页面内的三角形
private struct CurlShape: Shape {
    var progress: Double

    func path(in rect: CGRect) -> Path {
        let (a, b) = curlPoints(in: rect, progress: progress)
        let d = curlLength(in: rect, progress: progress)
        var path = Path()
        path.move(to: a)
        path.addLine(to: b)
        path.addLine(to: CGPoint(x: rect.maxX - d, y: rect.maxY - d))
        path.closeSubpath()
        return path
    }
}

/// 折痕本身，用一条亮线让转角更清楚
private struct CreaseShape: Shape {
    var progress: Double

    func path(in rect: CGRect) -> Path {
        let (a, b) = curlPoints(in: rect, progress: progress)
        var path = Path()
        path.move(to: a)
        path.addLine(to: b)
        return path
    }
}

// MARK: - 折角视图

/// 右下角翻折的页面：封面被折线裁开，折起的部分用纸背填充
private struct PageCurl<Content: View>: View, Animatable {
    var progress: Double
    let content: Content

    @Environment(\.colorScheme) private var colorScheme

    init(progress: Double, @ViewBuilder content: () -> Content) {
        self.progress = progress
        self.content = content()
    }

    var animatableData: Double {
        get { progress }
        set { progress = newValue }
    }

    var body: some View {
        ZStack {
            // 未折起的封面，右下角被折线挖空，透出下面的编辑页
            content
                .mask(
                    UncurledShape(progress: progress)
                        .fill(style: FillStyle(eoFill: true))
                )

            // 折起来的纸背，压在被折页面之上；折线越过页面后收掉，避免残留半页
            Rectangle()
                .fill(paperColor)
                .overlay {
                    LinearGradient(
                        colors: [.black.opacity(0.22), .clear],
                        startPoint: .bottomTrailing,
                        endPoint: .topLeading
                    )
                }
                .mask(CurlShape(progress: progress))
                .opacity(backOpacity)
                .shadow(color: .black.opacity(0.38 * backOpacity), radius: 14, x: -8, y: -8)

            // 折痕高光
            CreaseShape(progress: progress)
                .stroke(Color.white.opacity(0.22), lineWidth: 1)
        }
    }

    private var paperColor: Color {
        colorScheme == .dark ? Color(white: 0.22) : Color(white: 0.96)
    }

    /// 折线越过页面后，纸背逐渐收掉，避免留下一大块半页
    private var backOpacity: Double {
        if progress < 0.72 { return 1 }
        return max(0, 1 - (progress - 0.72) / 0.22)
    }
}
