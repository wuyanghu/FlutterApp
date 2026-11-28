import Foundation

/// CT04：`async let` 是**结构化**的。
///
/// 结构化的定义只有一句：**块退出时，块里起的子任务一定已经结束**。
/// 「结束」有两种方式，都要跑一遍才看得清：
///   ① 你用了它的结果 → 父必须等它跑完（隐式等待）；
///   ② 你没用它的结果 → 编译器不等，直接**取消**它。
///
/// 两种情况都不是「子任务飘到块外面继续跑」—— 这才是它和 `Task { }` 的本质区别。
enum CT04_StructuredAsyncLet {

    static func run(_ t: LabTrace) async {
        t.section("CT04  async let 结构化：块退出前一定收尾")

        // —— ① 用结果：父必须等 ——
        t.log("① await 了它的结果")
        let s1 = t.elapsedMS
        async let a = child("A", t)
        let valueA = await a
        let costA = t.elapsedMS - s1
        t.log("父函数拿到结果 \(valueA)，耗时 \(costA)ms —— 这 300ms 躲不掉")

        // —— ② 不用结果：作用域退出时取消 ——
        t.log("② 声明了却完全不用结果")
        let s2 = t.elapsedMS
        await declareButIgnore(t)
        let costB = t.elapsedMS - s2
        t.log("父函数返回，只花了 \(costB)ms")
        if costB < 100 {
            t.log("✅ 编译器没等它，而是直接取消了（子任务 isCancelled = true）")
            t.log("   「忘了用」= 白起一个请求，但不会变成野任务")
        }

        // —— ③ 父取消传染 ——
        t.log("③ 取消父任务，async let 子任务会被取消吗")
        let outer = Task { () -> Bool in
            async let inner: Bool = {
                try? await Task.sleep(for: .milliseconds(300))
                return Task.isCancelled
            }()
            return await inner
        }
        try? await Task.sleep(for: .milliseconds(80))
        t.log("  取消父任务 outer.cancel()")
        outer.cancel()

        let innerCancelled = await outer.value
        t.log("  async let 子任务 isCancelled = \(innerCancelled)")
        if innerCancelled {
            t.log("✅ 结构化：取消沿父子层级传染，父停子也停")
        }
    }

    private static func child(_ name: String, _ t: LabTrace) async -> Int {
        t.log("  子任务 \(name) 开始")
        try? await Task.sleep(for: .milliseconds(300))
        t.log("  子任务 \(name) 结束")
        return 1
    }

    /// 声明一个 async let 但从不使用它的结果。
    ///
    /// 这里会故意留一个编译警告：
    ///   warning: initialization of immutable value 'ignored' was never used
    /// 这个警告本身也是考点 —— 编译器只警告、不报错，抓不住这个失误。
    private static func declareButIgnore(_ t: LabTrace) async {
        async let ignored = child("B", t)
    }
}
