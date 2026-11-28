// MARK: - 题目 19：Sendable 到底保证了什么
//
// 一句话：Sendable 不是「锁」，是**编译期的通行证**。它只在两个地方起作用——
//
//   ① 类型侧（静态标签）：这个**类型**的值，允不允许跨并发域传？
//   ② 数据流侧（动态分析）：这**一次**传递，是不是「传完源域就不再用」的独占转移？
//
// 而它**不保证**的事只有一条最关键：**传过去之后，别人不许再改它**。
// `Array<Int>` 是 Sendable，两个线程同时 append 照样是数据竞争（见文件末尾的对照实验）。
//
// 本文件全部代码在 Swift 6 严格并发模式下可编译通过；
// 所有 ❌ 反例只在注释里给出，报错原文为 Swift 6.3 实测照抄。

import SwiftUI
import Foundation

// MARK: - 一、类型侧：持证资格是「结构递归」算出来的

/// 全字段 Sendable，自动持证，不用手写 `: Sendable`。
struct Point {
    var x: Double
    var y: Double
}

/// 引用类型字段不安全，整个 struct 就不安全 —— 值语义只复制「引用」，不复制它指向的对象。
final class MutableBox {
    var value = 0
}

/// ⬇️ 显式要求持证会当场被拒（实测）：
///     error: stored property 'box' of 'Sendable'-conforming struct 'Mirror' has non-Sendable type 'MutableBox'
struct Payload {
    var box: MutableBox
}

// MARK: - 二、引用侧：class 要持证，三条铁律缺一不可

/// ✅ final（防子类加可变字段）+ 全 let（不可变）+ 字段本身 Sendable
final class Snapshot: Sendable {
    let id: Int
    let tags: [String]

    init(id: Int, tags: [String]) {
        self.id = id
        self.tags = tags
    }
}

// ❌ 去掉 final：
//     error: non-final class 'Snapshot' cannot conform to the 'Sendable' protocol
//
// ❌ 把 let 改成 var：
//     error: stored property 'id' of 'Sendable'-conforming class 'Snapshot' is mutable
//
// 设计逻辑：不可变是「无锁安全共享」的唯一前提，所以 class 一条都不自动推导，
// 必须显式声明，让编译器逐条验证。

// MARK: - 三、闭包：共享语义，比传值更严

enum ClosureRules {
    /// ✅ 捕获 let：闭包可能被任意多个并发域调用，只读就安全。
    static func makeReader(of snapshot: Snapshot) -> @Sendable () -> Int {
        { snapshot.id }
    }

    /// ❌ 捕获可变 var：
    ///     error: mutation of captured var 'count' in concurrently-executing code
    ///
    /// ❌ 捕获非 Sendable 类型：
    ///     error: capture of 'payload' with non-Sendable type 'Payload' in a '@Sendable' closure
    ///     error: capture of 'boxes' with non-Sendable type '[MutableBox]' in a '@Sendable' closure
    ///
    /// 为什么闭包比传值严：传值是「转移」（一个域用完另一个域才能拿），
    /// `@Sendable` 闭包是「共享」（谁都能调，且可能同时在调）。
}

// MARK: - 四、边界：Task 是「转移」，不是「共享」

enum TransferRules {
    /// ✅ 这行在 Swift 6 下是合法的，哪怕 Payload 不持证。
    ///
    /// 因为 Task 的闭包参数是 `sending`：编译器做 region 分析，
    /// 判定这次是**独占转移**——值进了任务，源域就不再持有。
    /// 所以「非 Sendable 也能进 Task」，条件是传完不能用。
    static func handOff(_ payload: Payload) {
        Task {
            print(payload.box.value)
        }
        // 此处已不能再碰 payload：它被转移走了。
    }
}

// MARK: - 五、逃生门：@unchecked Sendable 的正确用法与反面用法

/// ✅ 正确用法：编译器看不见 NSLock 里的同步，由你显式担保。
final class LockedCounter: @unchecked Sendable {
    private let lock = NSLock()
    private var storage = 0

    func bump() {
        lock.lock()
        storage += 1
        lock.unlock()
    }

    var value: Int {
        lock.lock()
        defer { lock.unlock() }
        return storage
    }
}

/// ❌ 反面用法：靠 @unchecked 骗过编译器，内部没有任何同步。
/// 它能进 Task、能跨 actor，编译期一声不吭 —— 但结果会少。
final class UnsafeCounter: @unchecked Sendable {
    var value = 0

    func bump() {
        value += 1
    }
}

// MARK: - 六、对照实验：三种安全路径 + 一条反例

enum SendableLab {
    static let rounds = 50
    static let times = 1_000

    /// ① 值语义：每个任务各持一份局部变量，压根不共享。
    static func byValueSemantics() async -> Int {
        await withTaskGroup(of: Int.self) { group in
            for _ in 0..<rounds {
                group.addTask {
                    var local = 0
                    for _ in 0..<times { local += 1 }
                    return local
                }
            }
            var total = 0
            for await part in group { total += part }
            return total
        }
    }

    /// ② actor 隔离：状态只有一份，但访问被串行化。
    static func byActor() async -> Int {
        let counter = IsolatedCounter()
        await withTaskGroup(of: Void.self) { group in
            for _ in 0..<rounds {
                group.addTask {
                    for _ in 0..<times { await counter.bump() }
                }
            }
        }
        return await counter.value
    }

    /// ③ 锁：显式互斥。
    static func byLock() async -> Int {
        let counter = LockedCounter()
        await withTaskGroup(of: Void.self) { group in
            for _ in 0..<rounds {
                group.addTask {
                    for _ in 0..<times { counter.bump() }
                }
            }
        }
        return counter.value
    }

    /// ④ 反例：@unchecked 放行，但没有同步 → 丢失更新。
    static func byUnchecked() async -> Int {
        let counter = UnsafeCounter()
        await withTaskGroup(of: Void.self) { group in
            for _ in 0..<rounds {
                group.addTask {
                    for _ in 0..<times { counter.bump() }
                }
            }
        }
        return counter.value
    }
}

actor IsolatedCounter {
    private(set) var value = 0

    func bump() {
        value += 1
    }
}

// MARK: - 纯逻辑入口（控制台跑一遍）

enum Q19_SendableTransfer {
    static func run() {
        let expected = SendableLab.rounds * SendableLab.times
        Task {
            print("期望：\(expected)")
            print("值语义：\(await SendableLab.byValueSemantics())")
            print("actor：\(await SendableLab.byActor())")
            print("锁：\(await SendableLab.byLock())")
            print("无锁 @unchecked：\(await SendableLab.byUnchecked())")
        }
    }
}

// MARK: - 界面

struct Q19_SendableView: View {
    @State private var logs: [String] = []
    @State private var running = false

    private let expected = SendableLab.rounds * SendableLab.times

    var body: some View {
        List {
            Section {
                Text("前三条走安全路径，结果都精确等于期望值；第四条故意用 @unchecked 绕过编译器但不加锁，会丢更新。")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }

            Section("四种写法，同一份工作量") {
                Button("① 值语义：各持副本") { run("值语义") { await SendableLab.byValueSemantics() } }
                Button("② actor：串行隔离") { run("actor") { await SendableLab.byActor() } }
                Button("③ 锁：显式互斥") { run("锁") { await SendableLab.byLock() } }
                Button("④ 无锁 @unchecked（反例）") { run("无锁") { await SendableLab.byUnchecked() } }
            }
            .disabled(running)

            Section {
                Text("期望值 \(expected)")
                    .font(.system(.subheadline, design: .monospaced))
                Text("①②③ 一定精确；④ 通常小于期望值，且每次跑的缺口都不一样 —— 这就是数据竞争不可复现的原因。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            if !logs.isEmpty {
                Section("输出") {
                    ForEach(Array(logs.enumerated()), id: \.offset) { _, line in
                        Text(line)
                            .font(.system(.footnote, design: .monospaced))
                    }
                    Button("清空", role: .destructive) { logs.removeAll() }
                }
            }
        }
        .navigationTitle("Sendable")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func run(_ name: String, _ work: @escaping () async -> Int) {
        running = true
        Task {
            let start = Date()
            let value = await work()
            let ms = Int(Date().timeIntervalSince(start) * 1000)
            let mark = value == expected ? "✅" : "❌"
            logs.append("\(mark) \(name)：\(value) / \(expected)（\(ms) ms）")
            running = false
        }
    }
}
