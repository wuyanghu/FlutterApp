// MARK: - 题目 12：结构化并发 — Task 与 Task.detached 的上下文继承
//
// 关键区分（面试易错）：
//   • Task{}      与 Task.detached{} 都是「非结构化任务(unstructured)」：
//       都不随父任务取消而自动取消，父任务也不等它们完成。
//   • 只有 async let / 任务组(withTaskGroup) 才是「结构化任务」，才满足
//       “父取消 → 子取消、父等子完成”。
//   • Task{} 与 Task.detached{} 的唯一区别是「上下文继承」：
//       - actor 隔离域：Task{} 继承（可直接访问隔离状态）；Task.detached{} 不继承（需 await）。
//       - 优先级：     Task{} 继承父优先级；Task.detached{} 默认 .medium，不继承。
//       - task-local： Task{} 继承当前绑定；Task.detached{} 不继承。
//
// 结论：默认用 Task{}（继承上下文、简单）；与当前任务无关的独立后台活才用 Task.detached{}。
//
// 注意：Task.currentPriority 读的是「执行时的有效优先级」，会被协作线程池按 QoS 提升，
//      不能用来证明优先级继承关系，因此维度 2/3 只用注释说明，不做运行时断言。
//
// 本文件为纯声明（无顶层代码），可直接加入 Xcode app target；批量运行见同目录 run.sh。

import Foundation

// 维度 1：actor 隔离域继承
actor DemoActor {
    private var n = 0
    func value() -> Int { n }
    func isolatedInc() { n += 1 }                   // actor-isolated 方法

    func demoContextInheritance() {
        // Task{} 继承 DemoActor 的隔离上下文 → 直接访问隔离状态，无需 await
        Task { self.isolatedInc() }
        // Task.detached{} 不继承 → 必须显式 await 跨 actor 调用
        Task.detached { await self.isolatedInc() }
    }
}

// 维度 4：结构化 vs 非结构化（取消传播）用的计数 actor
actor DemoCounter {
    private var n = 0
    func inc() { n += 1 }
    func get() -> Int { n }
}

enum Q12_TaskVsDetached {
    static func run() {
        let sem = DispatchSemaphore(value: 0)
        let groupCounter = DemoCounter()
        let detachedCounter = DemoCounter()

        // outer：承载维度 1（actor 隔离域）与维度 4 里的「结构化」一侧
        let actor = DemoActor()
        let outer = Task(priority: .userInitiated) {
            // —— 维度 1：actor 隔离域继承（运行时断言）——
            await actor.demoContextInheritance()
            try? await Task.sleep(nanoseconds: 30_000_000)    // 等两个自增完成
            let n = await actor.value()
            assert(n == 2, "❌ actor 上下文 demo 应自增 2 次，实际 \(n)")
            print("Q12 · actor：Task{} 直接访问隔离状态，Task.detached 需 await 跨 actor。")

            // —— 维度 4（结构化侧）：任务组子任务，会随 outer 取消而停止 ——
            await withTaskGroup(of: Void.self) { group in
                group.addTask { while !Task.isCancelled { await groupCounter.inc(); try? await Task.sleep(nanoseconds: 5_000_000) } }
            }
            // 组取消后 outer 才走到这里；下面的 Task.detached 独立运行，不受 outer 取消影响
            let detached = Task.detached { while !Task.isCancelled { await detachedCounter.inc(); try? await Task.sleep(nanoseconds: 5_000_000) } }
            _ = detached
        }

        // 协调者：延时后取消 outer，对比“结构化停止 vs 非结构化继续”
        Task {
            try? await Task.sleep(nanoseconds: 60_000_000)
            let g1 = await groupCounter.get()
            let d1 = await detachedCounter.get()
            outer.cancel()                                  // 取消 outer → 结构化组子任务停止；detached 不受影响
            try? await Task.sleep(nanoseconds: 10_000_000)
            let g2 = await groupCounter.get()
            let d2 = await detachedCounter.get()
            // 取消瞬间子任务可能正处在一次 inc() 的「在途」状态，允许多涨 1 次；
            // 用精确相等会因为调度时序偶发失败（g2 == g1 + 1），不是实现问题。
            assert(g1 > 0 && g2 - g1 <= 1, "❌ 结构化子任务应随父取消而停止增长（实测 \(g1)→\(g2)）")
            assert(d2 > d1, "❌ Task.detached 不应受父取消影响，应继续增长")
            print("Q12 · 结构化：group \(g1)→\(g2) 停止；Task.detached \(d1)→\(d2) 继续。")

            // —— 维度 2/3：优先级与 task-local（仅作说明，不做断言）——
            // Task{} 继承父任务的优先级与 task-local 绑定；Task.detached{} 不继承（默认 .medium，需显式指定）：
            //   Task.detached(priority: .utility) { /* ... */ }
            // 因 currentPriority 反映运行时有效 QoS，无法可靠断言继承关系，故此处只用注释说明。

            sem.signal()
        }

        sem.wait()
        print("Q12 PASS：Task{} 继承 actor 上下文；Task.detached 为独立根任务；结构化任务(组/async let)才随父取消。")
    }
}
