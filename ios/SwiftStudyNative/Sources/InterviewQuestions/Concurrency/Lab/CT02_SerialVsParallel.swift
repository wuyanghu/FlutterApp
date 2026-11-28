import Foundation

/// CT02：两个 `await` 写在一起是**串行**，不是并行。
///
/// 并行必须「先让子任务启动，再一起等」：`async let` 或 `TaskGroup`。
/// 这一条是面试区分度最高的一句 —— 很多人以为「写了 async 就并行」。
enum CT02_SerialVsParallel {

    static func run(_ t: LabTrace) async {
        t.section("CT02  串行 await  vs  并行 async let")

        // —— 串行：第一个返回了才开始第二个 ——
        t.log("先串行：两个各 300ms 的请求，一个一个等")
        let s1 = t.elapsedMS
        _ = await fetch("A", t)
        _ = await fetch("B", t)
        let serial = t.elapsedMS - s1
        t.log("串行总耗时 \(serial)ms  ←  300 + 300")

        // —— 并行：两个先启动，再一起等 ——
        t.log("再并行：同样两个请求，先启动再一起等")
        let s2 = t.elapsedMS
        async let ra = fetch("A", t)
        async let rb = fetch("B", t)
        _ = await ra
        _ = await rb
        let parallel = t.elapsedMS - s2
        t.log("并行总耗时 \(parallel)ms  ←  只有 max(300, 300)")

        if serial - parallel > 150 {
            t.log("✅ 并行比串行省下约 \(serial - parallel)ms —— 省的就是「等待叠加」那一段")
        } else {
            t.log("⚠️ 这次没明显变快，通常是机器太忙，再跑一次")
        }
    }

    private static func fetch(_ name: String, _ t: LabTrace) async -> Int {
        let s = t.elapsedMS
        t.log("  请求 \(name) 发出")
        try? await Task.sleep(for: .milliseconds(300))
        let cost = t.elapsedMS - s
        t.log("  请求 \(name) 返回，用了 \(cost)ms")
        return cost
    }
}
