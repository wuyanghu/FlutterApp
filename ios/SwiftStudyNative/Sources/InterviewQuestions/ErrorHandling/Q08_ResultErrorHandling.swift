// MARK: - 题目 08：错误处理 — Result 与 throws
//
// 要求：实现一个字符串转 Int 的解析函数，空字符串返回 .empty、非数字返回 .notANumber，
//   成功返回数字。用 Result 表达，并演示 flatMap 串联。
//
// 本文件为纯声明（无顶层代码），可直接加入 Xcode app target；批量运行见同目录 run.sh。

import Foundation

enum ParseError: Error, Equatable {
    case empty
    case notANumber
}

func parse(_ s: String) -> Result<Int, ParseError> {
    if s.isEmpty { return .failure(.empty) }
    guard let n = Int(s) else { return .failure(.notANumber) }
    return .success(n)
}

enum Q08_ResultErrorHandling {
    static func run() {
        let ok = parse("42")
        assert(try! ok.get() == 42)

        let empty = parse("")
        assert(empty == .failure(.empty))

        let bad = parse("abc")
        assert(bad == .failure(.notANumber))

        // flatMap 串联：解析后再翻倍
        let doubled = parse("21").flatMap { n in .success(n * 2) }
        assert(try! doubled.get() == 42)

        print("Q08 PASS：自定义错误 + Result 分支/串联正确。")
    }
}
