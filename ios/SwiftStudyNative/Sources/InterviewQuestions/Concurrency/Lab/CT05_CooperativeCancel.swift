import Foundation

/// CT05：取消是**协作式**的，`cancel()` 不会替你停下任何东西。
///
/// 三组对照，把「什么时候停得下来」说清楚：
///   A. 纯计算循环，不检查标志 → 取消后照样跑（这是最常见的 bug）
///   B. 每轮检查 isCancelled     → 立刻停
///   C. 循环里有 Task.sleep      → 系统挂起点会抛 CancellationError，自然停
///
/// 还有一个坑：`Task.yield()` 只是让出一次线程，**不是**取消检查点。
enum CT05_CooperativeCancel {

    static func run(_ t: LabTrace) async {
        t.section("CT05  取消是协作式的")

        // —— A：不检查，取消无效 ——
        t.log("A. 循环里不检查 isCancelled")
        let a = Task { () -> Int in
            var n = 0
            let deadline = Date().addingTimeInterval(0.25)
            while Date() < deadline {          // 纯计算，没有任何挂起点
                n += 1
            }
            t.log("  A 的子任务跑完了，期间 isCancelled = \(Task.isCancelled)")
            return n
        }
        try? await Task.sleep(for: .milliseconds(50))
        t.log("  cancel() 了，但它是纯计算循环，没有检查点")
        a.cancel()
        _ = await a.value
        t.log("✅ 取消标志置上了，任务却没停 —— 这就是「取消不生效」的来源")

        // —— B：检查，立刻停 ——
        t.log("B. 每轮检查 isCancelled")
        let b = Task { () -> Int in
            var n = 0
            while !Task.isCancelled {
                n += 1
                if n % 30_000 == 0 { await Task.yield() }   // 不占死一根线程
            }
            t.log("  B 检测到取消，主动退出循环")
            return n
        }
        try? await Task.sleep(for: .milliseconds(50))
        t.log("  cancel()")
        b.cancel()
        _ = await b.value
        t.log("✅ 自己检查了标志，才能真的停")

        // —— C：有挂起点，系统帮你抛错 ——
        t.log("C. 循环里 await Task.sleep")
        let c = Task { () -> Int in
            var rounds = 0
            do {
                while true {
                    try await Task.sleep(for: .milliseconds(20))
                    rounds += 1
                }
            } catch {
                t.log("  C 收到 \(type(of: error))，共睡了 \(rounds) 轮")
            }
            return rounds
        }
        try? await Task.sleep(for: .milliseconds(50))
        t.log("  cancel()")
        c.cancel()
        _ = await c.value
        t.log("✅ 系统挂起点会抛 CancellationError，不用自己写检查")

        t.log("结论：长循环要么自己查 isCancelled，要么保证里面有挂起点")
    }
}
