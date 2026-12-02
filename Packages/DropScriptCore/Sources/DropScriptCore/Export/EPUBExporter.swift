import Foundation

/// 把一本书导出为 EPUB 3。
/// 纯逻辑实现，返回 Data 便于单测；App 层只负责选择保存位置。
public enum EPUBExporter {
    /// 生成整本 EPUB 的二进制内容
    /// - Parameters:
    ///   - book: 书的元数据，提供书名、作者与章节顺序
    ///   - chapters: 章节内容，允许包含顺序之外的章节
    ///   - language: 书写语言，写入 `dc:language`
    public static func build(book: Book, chapters: [Chapter], language: String = "zh-CN") -> Data {
        let ordered = order(chapters, by: book)

        var writer = ZipArchiveWriter()
        // mimetype 必须是第一个条目且不压缩，否则部分阅读器会拒绝打开
        writer.addFile(name: "mimetype", data: Data("application/epub+zip".utf8))
        writer.addFile(name: "META-INF/container.xml", data: Data(containerXML().utf8))
        writer.addFile(name: "OEBPS/content.opf", data: Data(contentOPF(book: book, chapters: ordered, language: language).utf8))
        writer.addFile(name: "OEBPS/nav.xhtml", data: Data(navXHTML(chapters: ordered, language: language).utf8))
        writer.addFile(name: "OEBPS/style.css", data: Data(styleCSS().utf8))

        for (index, chapter) in ordered.enumerated() {
            let html = chapterXHTML(chapter: chapter, language: language)
            writer.addFile(name: "OEBPS/text/chapter-\(index + 1).xhtml", data: Data(html.utf8))
        }

        return writer.finalized()
    }

    /// 按 book.json 的 chapterOrder 排序，顺序外章节按传入顺序追加
    private static func order(_ chapters: [Chapter], by book: Book) -> [Chapter] {
        var byID: [ChapterID: Chapter] = [:]
        for chapter in chapters {
            byID[chapter.id] = chapter
        }

        var ordered = book.chapterOrder.compactMap { byID[$0] }
        let known = Set(ordered.map(\.id))
        ordered += chapters.filter { !known.contains($0.id) }
        return ordered
    }

    /// META-INF/container.xml，指向内容清单
    private static func containerXML() -> String {
        """
        <?xml version="1.0" encoding="UTF-8"?>
        <container version="1.0" xmlns="urn:oasis:names:tc:opendocument:xmlns:container">
          <rootfiles>
            <rootfile full-path="OEBPS/content.opf" media-type="application/oebps-package+xml"/>
          </rootfiles>
        </container>
        """
    }

    /// OEBPS/content.opf：元数据、清单与阅读顺序
    private static func contentOPF(book: Book, chapters: [Chapter], language: String) -> String {
        let modified = chapters.map(\.updatedAt).max() ?? book.updatedAt
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime]

        var metadata = """
        <dc:identifier id="bookid">urn:uuid:\(xmlEscape(book.id.rawValue))</dc:identifier>
        <dc:title>\(xmlEscape(book.title))</dc:title>
        <dc:language>\(xmlEscape(language))</dc:language>
        <meta property="dcterms:modified">\(formatter.string(from: modified))</meta>
        """
        if !book.author.isEmpty {
            metadata += "\n    <dc:creator>\(xmlEscape(book.author))</dc:creator>"
        }

        let manifestItems = chapters.enumerated().map { index, _ in
            "    <item id=\"chapter-\(index + 1)\" href=\"text/chapter-\(index + 1).xhtml\" media-type=\"application/xhtml+xml\"/>"
        }.joined(separator: "\n")

        let spineItems = chapters.indices.map { index in
            "    <itemref idref=\"chapter-\(index + 1)\"/>"
        }.joined(separator: "\n")

        return """
        <?xml version="1.0" encoding="UTF-8"?>
        <package xmlns="http://www.idpf.org/2007/opf" version="3.0" unique-identifier="bookid" xml:lang="\(xmlEscape(language))">
          <metadata xmlns:dc="http://purl.org/dc/elements/1.1/">
            \(metadata)
          </metadata>
          <manifest>
            <item id="nav" href="nav.xhtml" media-type="application/xhtml+xml" properties="nav"/>
            <item id="style" href="style.css" media-type="text/css"/>
        \(manifestItems)
          </manifest>
          <spine>
        \(spineItems)
          </spine>
        </package>
        """
    }

    /// OEBPS/nav.xhtml：目录页
    private static func navXHTML(chapters: [Chapter], language: String) -> String {
        let items = chapters.enumerated().map { index, chapter in
            "      <li><a href=\"text/chapter-\(index + 1).xhtml\">\(xmlEscape(chapter.title))</a></li>"
        }.joined(separator: "\n")

        return """
        <?xml version="1.0" encoding="UTF-8"?>
        <!DOCTYPE html>
        <html xmlns="http://www.w3.org/1999/xhtml" xmlns:epub="http://www.idpf.org/2007/ops" xml:lang="\(xmlEscape(language))">
        <head>
          <meta charset="utf-8" />
          <title>目录</title>
          <link rel="stylesheet" type="text/css" href="style.css" />
        </head>
        <body>
          <nav epub:type="toc" id="toc">
            <h1>目录</h1>
            <ol>
        \(items)
            </ol>
          </nav>
        </body>
        </html>
        """
    }

    /// 单章 XHTML：标题 + 渲染后的正文
    private static func chapterXHTML(chapter: Chapter, language: String) -> String {
        let body = MarkdownHTML.fragment(from: chapter.body)

        return """
        <?xml version="1.0" encoding="UTF-8"?>
        <!DOCTYPE html>
        <html xmlns="http://www.w3.org/1999/xhtml" xmlns:epub="http://www.idpf.org/2007/ops" xml:lang="\(xmlEscape(language))">
        <head>
          <meta charset="utf-8" />
          <title>\(xmlEscape(chapter.title))</title>
          <link rel="stylesheet" type="text/css" href="../style.css" />
        </head>
        <body>
          <h1>\(xmlEscape(chapter.title))</h1>
        \(body)
        </body>
        </html>
        """
    }

    /// 极简排版样式：正文可读、代码块保留等宽
    private static func styleCSS() -> String {
        """
        body {
          font-family: -apple-system, "PingFang SC", serif;
          line-height: 1.8;
          margin: 2em;
        }
        h1, h2, h3, h4, h5, h6 {
          line-height: 1.4;
          margin-top: 1.4em;
        }
        blockquote {
          margin: 1em 0;
          padding-left: 1em;
          border-left: 3px solid #ccc;
          color: #555;
        }
        pre {
          background: #f5f5f5;
          padding: 0.8em;
          overflow-x: auto;
        }
        code {
          font-family: ui-monospace, Menlo, monospace;
        }
        """
    }

    /// 转义 XML 文本中的特殊字符
    private static func xmlEscape(_ text: String) -> String {
        MarkdownHTML.escape(text)
    }
}
