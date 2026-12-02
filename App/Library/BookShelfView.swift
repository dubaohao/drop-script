import SwiftUI
import DropScriptCore

#if os(macOS)
import AppKit
private typealias CoverPlatformImage = NSImage
#else
import UIKit
private typealias CoverPlatformImage = UIImage
#endif

/// 书架网格中的一本书：封面、书名与章节／字数摘要
struct BookShelfItem: View {
    let book: BookMeta
    let cover: Data?

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            BookCoverView(title: book.title, imageData: cover)
                .aspectRatio(3.0 / 4.0, contentMode: .fit)
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                .shadow(color: .black.opacity(0.16), radius: 4, y: 2)

            Text(book.title)
                .font(.subheadline.weight(.medium))
                .lineLimit(2)
                .multilineTextAlignment(.leading)

            Text("\(book.chapterCount) 章 · \(book.wordCount) 字")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
    }
}

/// 书封面视图：有自定义图片时显示图片，否则用书名首字与稳定配色自动生成
struct BookCoverView: View {
    let title: String
    let imageData: Data?

    var body: some View {
        ZStack {
            if let imageData, let image = CoverPlatformImage(data: imageData) {
                Image(coverImage: image)
                    .resizable()
                    .scaledToFill()
            } else {
                generatedCover
            }
        }
        .clipped()
    }

    /// 自动生成的封面：首字 + 由书名决定的固定渐变，同一本书每次颜色一致
    private var generatedCover: some View {
        LinearGradient(
            colors: [
                Color(hue: hue, saturation: 0.52, brightness: 0.78),
                Color(
                    hue: (hue + 0.07).truncatingRemainder(dividingBy: 1),
                    saturation: 0.62,
                    brightness: 0.5
                )
            ],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
        .overlay(alignment: .bottomLeading) {
            Text(String(title.prefix(1)))
                .font(.system(size: 44, weight: .bold, design: .serif))
                .foregroundStyle(.white.opacity(0.92))
                .padding(12)
                .lineLimit(1)
        }
    }

    /// 用书名的稳定哈希取色相，保证同一本书的自动封面颜色不变
    private var hue: Double {
        var hash: UInt = 5381
        for scalar in title.unicodeScalars {
            hash = hash &* 33 &+ UInt(scalar.value)
        }
        return Double(hash % 360) / 360
    }
}

private extension Image {
    /// 用平台原生图片初始化，屏蔽 macOS 与 iOS 的类型差异
    init(coverImage: CoverPlatformImage) {
        #if os(macOS)
        self.init(nsImage: coverImage)
        #else
        self.init(uiImage: coverImage)
        #endif
    }
}
