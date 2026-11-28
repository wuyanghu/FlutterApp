// MARK: - 题目 10：高阶函数（map / filter / reduce / flatMap / compactMap）
//
// 要求：
// 1. 自己实现一个 myReduce（不用标准库）。
// 2. 用高阶函数把 [[1,2,nil],[3,nil,4]] 展平、过滤 nil、求和。
//
// 本文件为纯声明（无顶层代码），可直接加入 Xcode app target；批量运行见同目录 run.sh。

extension Array {
    func myReduce<T>(_ initial: T, _ combine: (T, Element) -> T) -> T {
        var result = initial
        for e in self { result = combine(result, e) }
        return result
    }
}

enum Q10_HigherOrderFunctions {
    static func run() {
        let nums = [1, 2, 3, 4]
        assert(nums.myReduce(0, +) == 10)

        let nested: [[Int?]] = [[1, 2, nil], [3, nil, 4]]
        let sum = nested
            .flatMap { $0 }          // [[Int?]] -> [Int?]
            .compactMap { $0 }       // 过滤 nil -> [Int]
            .reduce(0, +)            // 求和
        assert(sum == 10, "❌ 展平过滤求和应为 10，实际 \(sum)")

        print("Q10 PASS：myReduce + flatMap/compactMap/reduce 组合正确。")
    }
}
