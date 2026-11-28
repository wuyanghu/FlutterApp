import Foundation

/// CT03：`Task { }` 是**非结构化**的。
///
/// 「非结构化」不是贬义，是可以精确描述的两件事：
///   ① 父函数不等它 —— 父返回时子任务可能还在后台跑；
///   ② 父任务被取消，它不理会 —— 取消不会传染给它。
///
/// 所以它也叫「野任务」：生命周期没人管，出错没人接。
/// `Task.detached` 同样是野任务，区别只是不继承上下文（见 Q12）。
enum CT03_UnstructuredTask {

    static func run(_ t: LabTrace) async {
        t.section("CT03  Task { } 非结构化：父不等、取消不传")

        // —— ① 父不等待 ——
        t.log("① 父函数里起一个 Task { }，它会等吗")
        let s = t.elapsedMS
        await startAndForget(t)
        let cost = t.elapsedMS - s
        t.log("父函数返回，只花了 \(cost)ms（子任务还要再跑 300ms）")
        if cost < 100 {
            t.log("✅ 父没有等它 —— 此刻子任务还在后台跑")
        }

        // 给后台那个子任务收尾的时间，否则日志会串到下一段
        try? await Task.sleep(for: .milliseconds(400))

        // —— ② 父取消不传染 ——
        t.log("② 取消父任务，里面的 Task { } 会被取消吗")
        let outer = Task { () -> Bool in
            let inner = Task { () -> Bool in
                try? await Task.sleep(for: .milliseconds(300))
                return Task.isCancelled
            }
            return await inner.value
        }
        try? await Task.sleep(for: .milliseconds(80))
        t.log("  取消父任务 outer.cancel()")
        outer.cancel()

        let innerCancelled = await outer.value
        t.log("  内部 Task { } 的 isCancelled = \(innerCancelled)")
        if !innerCancelled {
            t.log("✅ 非结构化：取消不传染，它完全不知道自己该停")
        }

        t.log("结论：要用结构化（async let / TaskGroup），别默认写 Task { }")
    }

    private static func startAndForget(_ t: LabTrace) async {
        Task {
            t.log("  子任务开始（它启动后，父函数马上就返回了）")
            try? await Task.sleep(for: .milliseconds(300))
            t.log("  子任务结束")
        }
    }
}
