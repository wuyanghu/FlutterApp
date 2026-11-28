import Foundation

/// CT01：`await` 是「挂起」，不是「阻塞」。
///
/// 要看清两件事：
///   ① 挂起的瞬间，执行它的线程被还回线程池，可以继续跑别的任务 ——
///      所以三个各等 300ms 的任务，总耗时约 300ms 而不是 900ms，也不是靠开三根线程；
///   ② 恢复时不保证回到原来那根线程 —— 日志里的 T 编号会变。
///
/// 这正是「async 函数不阻塞线程」的全部含义，没有更玄的东西。
enum CT01_AwaitSuspends {

    static func run(_ t: LabTrace) async {
        t.section("CT01  await 挂起 ≠ 阻塞")

        t.log("开始：三个任务各自等 300ms")
        let startTID = LabTrace.threadID

        async let a: Void = wait(300, "A", t)
        async let b: Void = wait(300, "B", t)
        async let c: Void = wait(300, "C", t)
        _ = await a
        _ = await b
        _ = await c

        t.log("三个都回来了，总耗时约 300ms —— 是「同时等」，不是「排队等」")

        let endTID = LabTrace.threadID
        if startTID == endTID {
            t.log("本次起止都在 T\(startTID)（线程号相同只是巧合，不是保证）")
        } else {
            t.log("起止线程不同：T\(startTID) → T\(endTID)，中间被调度器换了线程")
        }
        t.log("✅ 结论：等的时候线程没被占住，交给池子去干别的活了")
    }

    private static func wait(_ ms: Int, _ name: String, _ t: LabTrace) async {
        t.log("  \(name) 开始（T\(LabTrace.threadID)）")
        try? await Task.sleep(for: .milliseconds(ms))
        t.log("  \(name) 结束（T\(LabTrace.threadID)）")
    }
}
