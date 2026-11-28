// MARK: - 题目 14：actor 重入（reentrancy）陷阱与解法
//
// 要求：演示 actor 方法「检查—等待—写入」因 `await` 挂起被其他任务插入，
//   导致前提失效（经典 TOCTOU）；并给出两种修法，对应面试话术：
//   - 必须等待网络时，在恢复后重新校验（re-check after await）；
//   - 尽量把「检查 + 写入」收敛到不含挂起点的同步片段。
//
// 本文件为纯声明（无顶层代码），可直接加入 Xcode app target；批量运行见同目录 run.sh。

import Foundation

// ── 错误示范：检查与扣款之间跨 await，被重入插入 ────────────────────────────
actor BuggyAccount {
    private var balance = 100
    func withdraw(_ amount: Int) async -> Bool {
        guard balance >= amount else { return false }   // ① 检查
        try? await Task.sleep(nanoseconds: 50_000_000)   // ② 网络等待：挂起点 → 其他任务可插入
        balance -= amount                                // ③ 写入：恢复时 balance 可能已被改
        return true
    }
    func currentBalance() -> Int { balance }
}

// ── 修法一：恢复后重新校验（话术：必须等待网络时用 in-flight/版本号，恢复后重校验）──
actor SafeAccount {
    private var balance = 100
    func withdraw(_ amount: Int) async -> Bool {
        guard balance >= amount else { return false }
        try? await Task.sleep(nanoseconds: 50_000_000)  // 网络等待仍在关键区外
        guard balance >= amount else { return false }   // ④ 恢复后重新校验，重入后前提可能变
        balance -= amount
        return true
    }
    func currentBalance() -> Int { balance }
}

// ── 修法二：把「检查 + 写入」收敛到不含挂起点的同步关键区（话术首选）──────────
actor BestAccount {
    private var balance = 100
    // 同步关键区：检查 + 扣款一次完成，中间无 await
    private func _deductIfEnough(_ amount: Int) -> Bool {
        guard balance >= amount else { return false }
        balance -= amount
        return true
    }
    func withdraw(_ amount: Int) async -> Bool {
        try? await Task.sleep(nanoseconds: 50_000_000)  // 网络等待放在关键区之外
        return _deductIfEnough(amount)                   // 落回 actor，同步原子执行
    }
    func currentBalance() -> Int { balance }
}

enum Q14_ActorReentrancy {
    static func run() {
        let sem = DispatchSemaphore(value: 0)

        Task {
            // 1) BuggyAccount：两次提款都通过初次检查 → 透支到 -60
            let buggy = BuggyAccount()
            await withTaskGroup(of: Bool.self) { group in
                for _ in 0..<2 { group.addTask { await buggy.withdraw(80) } }
                var ok = 0
                for await r in group { if r { ok += 1 } }
                assert(ok == 2, "BuggyAccount 应两次都成功（都越过初次检查），实际 \(ok)")
            }
            let buggyBal = await buggy.currentBalance()
            assert(buggyBal < 0, "❌ BuggyAccount 应透支为负，实际 \(buggyBal)")
            print("Q14 [buggy]  余额 = \(buggyBal)（透支，演示重入 TOCTOU）")

            // 2) SafeAccount：恢复后重校验 → 第二次被拦，余额 20
            let safe = SafeAccount()
            await withTaskGroup(of: Bool.self) { group in
                for _ in 0..<2 { group.addTask { await safe.withdraw(80) } }
                var ok = 0
                for await r in group { if r { ok += 1 } }
                assert(ok == 1, "SafeAccount 应只成功一次，实际 \(ok)")
            }
            let safeBal = await safe.currentBalance()
            assert(safeBal == 20, "❌ SafeAccount 余额应剩 20，实际 \(safeBal)")
            print("Q14 [safe]   余额 = \(safeBal)（恢复后重校验挡住第二次）")

            // 3) BestAccount：同步关键区 → 同样只成功一次，余额 20
            let best = BestAccount()
            await withTaskGroup(of: Bool.self) { group in
                for _ in 0..<2 { group.addTask { await best.withdraw(80) } }
                var ok = 0
                for await r in group { if r { ok += 1 } }
                assert(ok == 1, "BestAccount 应只成功一次，实际 \(ok)")
            }
            let bestBal = await best.currentBalance()
            assert(bestBal == 20, "❌ BestAccount 余额应剩 20，实际 \(bestBal)")
            print("Q14 [best]   余额 = \(bestBal)（检查+写入收敛到同步关键区）")

            print("Q14 PASS：重入 TOCTOU 已复现，两种修法均把余额守住为 20。")
            sem.signal()
        }
        sem.wait()
    }
}
