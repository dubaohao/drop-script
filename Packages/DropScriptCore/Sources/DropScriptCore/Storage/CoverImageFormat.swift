import Foundation

/// 封面图片的格式识别。
/// 只读文件头，不依赖任何 UI 框架，保证 Core 层仍可单测。
public enum CoverImageFormat {
    /// 根据图片数据头部返回扩展名；无法识别时返回 nil
    public static func fileExtension(for data: Data) -> String? {
        if data.starts(with: [0xFF, 0xD8, 0xFF]) {
            return "jpg"
        }
        if data.starts(with: [0x89, 0x50, 0x4E, 0x47]) {
            return "png"
        }
        if data.starts(with: [0x47, 0x49, 0x46, 0x38]) {
            return "gif"
        }
        if data.count >= 12 {
            let header = data.subdata(in: 4..<12)
            if let ascii = String(data: header, encoding: .ascii), ascii.hasPrefix("ftyp") {
                let brand = ascii.dropFirst(4)
                if brand.hasPrefix("heic") || brand.hasPrefix("heix") || brand.hasPrefix("mif1") {
                    return "heic"
                }
            }
        }
        return nil
    }
}
