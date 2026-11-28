// MARK: - 题目 05：@propertyWrapper（属性包装器）
//
// 要求：实现一个 @Trimmed 属性包装器，让字符串在赋值时自动去掉首尾空白，
//   即 `var name: String` 赋 "  hi  " 后自动变成 "hi"。
//
// 本文件为纯声明（无顶层代码），可直接加入 Xcode app target；批量运行见同目录 run.sh。

import Foundation

@propertyWrapper
struct Trimmed {
    private var value: String

    var wrappedValue: String {
        get { value }
        set { value = newValue.trimmingCharacters(in: .whitespacesAndNewlines) }
    }

    init(wrappedValue: String) {
        self.value = wrappedValue.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

// 名字别叫 Form：同模块的顶层类型会遮蔽 SwiftUI.Form，视图里写 Form { } 会去匹配这里的 init(name:)
struct Contact {
    @Trimmed var name: String
}

enum Q05_PropertyWrapper {
    static func run() {
        var f = Contact(name: "  hello  ")
        assert(f.name == "hello", "❌ 初始化应被 trim，实际 \"\(f.name)\"")
        f.name = "  world \n"
        assert(f.name == "world", "❌ set 时应被 trim，实际 \"\(f.name)\"")
        print("Q05 PASS：@Trimmed 在 get/set/init 三处都自动去空白。")
    }
}
