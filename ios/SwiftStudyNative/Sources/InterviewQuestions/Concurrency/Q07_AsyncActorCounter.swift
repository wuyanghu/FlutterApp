// MARK: - 题目 07：Swift 并发 — actor 线程安全计数器
//
// 要求：用 actor 实现一个线程安全的计数器，并写一个函数并发自增 N 次，
//   最终值必须严格等于 N（不能出现数据竞争）。
//
// 本文件为纯声明（无顶层代码），可直接加入 Xcode app target；批量运行见同目录 run.sh。

import Foundation

actor Counter {
    private var n = 0
    func increment() { n += 1 }
    func value() -> Int { n }
}

func concurrentIncrement(_ counter: Counter, times: Int) async {
    await withTaskGroup(of: Void.self) { group in
        for _ in 0..<times {
            group.addTask { await counter.increment() }
        }
    }
}

enum Q07_AsyncActorCounter {
    static func run() {
        let sem = DispatchSemaphore(value: 0)
        Task {
            let counter = Counter()
            await concurrentIncrement(counter, times: 1000)
            let final = await counter.value()
            assert(final == 1000, "❌ 并发自增应严格等于 1000，实际 \(final)")
            print("Q07 PASS：actor 保证并发自增无数据竞争，最终值 = \(final)。")
            sem.signal()
        }
        sem.wait()
    }
}
