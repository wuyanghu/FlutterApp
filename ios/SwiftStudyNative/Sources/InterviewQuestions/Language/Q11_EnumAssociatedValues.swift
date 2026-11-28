// MARK: - 题目 11：枚举关联值 + 递归（代数数据类型）
//
// 要求：用枚举表示一个算术表达式（数字 / 加法 / 乘法），并实现求值：
//   eval(add(num(2), mul(num(3), num(4)))) == 14
//
// 本文件为纯声明（无顶层代码），可直接加入 Xcode app target；批量运行见同目录 run.sh。

indirect enum Expr {
    case num(Int)
    case add(Expr, Expr)
    case mul(Expr, Expr)
}

func eval(_ e: Expr) -> Int {
    switch e {
    case .num(let n): return n
    case .add(let l, let r): return eval(l) + eval(r)
    case .mul(let l, let r): return eval(l) * eval(r)
    }
}

enum Q11_EnumAssociatedValues {
    static func run() {
        let e = Expr.add(.num(2), .mul(.num(3), .num(4)))
        assert(eval(e) == 14, "❌ 应等于 14，实际 \(eval(e))")
        print("Q11 PASS：关联值 + indirect 递归枚举求值得 14。")
    }
}
