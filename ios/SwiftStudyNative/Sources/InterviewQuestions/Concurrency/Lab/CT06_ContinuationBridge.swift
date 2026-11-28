import Foundation

/// CT06：`withCheckedThrowingContinuation` 把老的回调 API 包成 `await`。
///
/// 它其实没什么魔法 —— 就是把「被挂起任务的续体」交给你，让你在回调里手动恢复：
///   `cont.resume(returning:)` / `cont.resume(throwing:)`
///
/// 铁律：**所有路径必须恰好 resume 一次**
///   漏了 → 任务永远挂起，还泄漏（本 demo 的第 ② 段就是这种）
///   多了 → 直接崩溃（CheckedContinuation 会当场断言，所以这里不跑，只说明）
enum CT06_ContinuationBridge {

    static func run(_ t: LabTrace) async {
        t.section("CT06  continuation 桥接回调")

        // —— ① 正常桥接 ——
        t.log("① 把回调式 API 包成 await")
        let s = t.elapsedMS
        do {
            let data = try await legacyFetch(shouldFail: false)
            t.log("  拿到 \(data)，耗时 \(t.elapsedMS - s)ms")
        } catch {
            t.log("  出错：\(error)")
        }

        // —— ② 漏了 resume ——
        t.log("② 回调里忘了 resume，会怎样")
        let hung = Task { () -> String in
            await withCheckedContinuation { cont in
                // 故意不调用 resume：任务永远停在这里，等一个不会来的结果
            }
        }

        // 给它 300ms，看它能不能回来
        try? await Task.sleep(for: .milliseconds(300))
        if !hung.isCancelled {
            t.log("  300ms 过去了，它还没返回 —— 任务永久挂起，同时泄漏")
            t.log("✅ 所以 resume 必须写在每一条退出路径上，包括失败分支")
        }
        // 注意：这个 hung 任务已经没有救回来的办法，demo 里就让它挂着

        t.log("补充：同一个 continuation resume 两次会直接崩（CheckedContinuation 的运行时断言）")
    }

    /// 模拟一个只给回调的老接口
    private static func legacyFetch(shouldFail: Bool) async throws -> String {
        try await withCheckedThrowingContinuation { cont in
            DispatchQueue.global().asyncAfter(deadline: .now() + 0.2) {
                if shouldFail {
                    cont.resume(throwing: NSError(domain: "demo", code: -1))
                } else {
                    cont.resume(returning: "\"payload\"")
                }
            }
        }
    }
}
