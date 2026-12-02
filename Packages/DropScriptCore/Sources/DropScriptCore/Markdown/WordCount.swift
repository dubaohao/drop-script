import Foundation

/// 字数统计。
/// 中日韩字符逐字计数，连续的拉丁字母或数字算作一个词，标点与空白不计数。
public enum WordCount {
    /// 统计一段文本的字数
    public static func count(_ text: String) -> Int {
        var total = 0
        var insideLatinWord = false

        for scalar in text.unicodeScalars {
            if isCJK(scalar) {
                if insideLatinWord {
                    total += 1
                    insideLatinWord = false
                }
                total += 1
            } else if scalar.properties.isAlphabetic || scalar.properties.numericType != nil {
                insideLatinWord = true
            } else if insideLatinWord {
                total += 1
                insideLatinWord = false
            }
        }

        if insideLatinWord {
            total += 1
        }
        return total
    }

    /// 判断是否为中日韩文字（含日文假名与韩文）
    private static func isCJK(_ scalar: Unicode.Scalar) -> Bool {
        switch scalar.value {
        case 0x3400...0x4DBF,   // 扩展 A
             0x4E00...0x9FFF,   // 基本汉字
             0x3040...0x30FF,   // 日文假名
             0xAC00...0xD7AF,   // 韩文音节
             0xF900...0xFAFF:   // 兼容汉字
            return true
        default:
            return false
        }
    }
}
