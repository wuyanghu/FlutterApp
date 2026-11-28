// MARK: - 题目 04：泛型（Generic）Stack + 自定义 reduce
//
// 要求：实现一个泛型栈 Stack<Element>，支持：
//   push(_:), pop() -> Element?, peek() -> Element?, isEmpty, count
// 并自行实现 reduce（不用标准库），把所有元素求和验证。
//
// 本文件为纯声明（无顶层代码），可直接加入 Xcode app target；批量运行见同目录 run.sh。

struct Stack<Element> {
    private var items: [Element] = []

    var isEmpty: Bool { items.isEmpty }
    var count: Int { items.count }

    mutating func push(_ item: Element) { items.append(item) }
    mutating func pop() -> Element? { items.popLast() }
    func peek() -> Element? { items.last }

    // 自己实现的 reduce
    func reduce<T>(_ initial: T, _ combine: (T, Element) -> T) -> T {
        var result = initial
        for item in items {
            result = combine(result, item)
        }
        return result
    }
}

enum Q04_GenericStack {
    static func run() {
        var s = Stack<Int>()
        assert(s.isEmpty)
        s.push(1); s.push(2); s.push(3)
        assert(s.peek() == 3)
        assert(s.pop() == 3)
        assert(s.count == 2)
        let sum = s.reduce(0, +)
        assert(sum == 3, "❌ reduce 求和应为 3，实际 \(sum)")

        // 泛型：换成 String 也能用
        var ws = Stack<String>()
        ws.push("a"); ws.push("b")
        assert(ws.reduce("", +) == "ab")

        print("Q04 PASS：泛型栈 + 自定义 reduce 正确。")
    }
}
