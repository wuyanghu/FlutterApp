// MARK: - 题目 01：值类型 vs 引用类型（EventBus）
//
// 协议如下，要求实现一个「事件总线」：
//   protocol EventBus {
//       func subscribe(_ event: String, handler: @escaping () -> Void)
//       func publish(_ event: String)
//   }
//
// 要求：
// 1. 给出一个正确的 class 实现（引用类型，共享同一份状态）。
// 2. 说明为什么 EventBus 必须是 class 而不是 struct？
//    （提示：struct 是值类型，方法要改自身需 mutating，但协议方法不是 mutating；
//     即便能改，传参时会整份拷贝，订阅写进副本，原 bus 收不到。）
//
// 本文件为纯声明（无顶层代码），可直接加入 Xcode app target；批量运行见同目录 run.sh。

import Foundation

protocol EventBus {
    func subscribe(_ event: String, handler: @escaping () -> Void)
    func publish(_ event: String)
}

// 最简实现：直接同步操作字典。事件总线标准语义是「同步投递」——publish 在哪个线程，
// handler 就在哪个线程执行；subscribe 也同步登记，避免异步注册导致的竞态丢事件。
// 说明：这里不引入 DispatchQueue。若需多线程并发安全，应另加锁（DispatchQueue barrier 或 NSLock）。
final class EventBusImpl: EventBus {
    typealias Token = UUID
    private var handlers: [String: [Token: () -> Void]] = [:]

    // 满足协议：返回 Void
    func subscribe(_ event: String, handler: @escaping () -> Void) {
        _ = subscribeToken(event, handler: handler)
    }

    // 额外能力：返回 token 以便精确退订（标签不同，避免与协议方法重载歧义）
    func subscribeToken(_ event: String, handler: @escaping () -> Void) -> Token {
        let token = UUID()
        handlers[event, default: [:]][token] = handler   // 同步登记
        return token
    }

    func publish(_ event: String) {
        let snapshot = handlers[event].map { Array($0.values) } ?? []
        snapshot.forEach { $0() }   // 先取快照再调用：handler 内再 publish 不会改到正在遍历的数组
    }

    func unsubscribe(_ token: Token, for event: String) {
        handlers[event]?.removeValue(forKey: token)
    }
}

// 若强行写成 struct 会怎样（以下为“错误示范”，仅作说明，编译不通过）：
//
//   struct BadBus: EventBus {
//       private var handlers: [String: [() -> Void]] = [:]
//       func subscribe(_ event: String, handler: @escaping () -> Void) {
//           handlers[event, default: []].append(handler)  // ❌ 缺 mutating，且违反协议
//       }
//   }
// 即使改成 `mutating func subscribe`，调用方 `func f(bus: BadBus)` 传参是拷贝，
// 订阅写进副本，原 bus 看不到 → 订阅静默丢失。结论：必须是 class。

// MARK: 补强方案：Combine 式订阅对象（解决 subscribe 无法退订导致的泄漏）

/// 订阅句柄。持有者释放时自动退订（deinit），不依赖调用方记得调 cancel()。
/// 思路同 Combine 的 AnyCancellable、Foundation 的 NotificationCenter 订阅token。
final class BusSubscription {
    private let onCancel: () -> Void
    private var cancelled = false

    init(onCancel: @escaping () -> Void) {
        self.onCancel = onCancel
    }

    func cancel() {
        guard !cancelled else { return }   // 幂等，重复调用安全
        cancelled = true
        onCancel()
    }

    deinit { cancel() }                     // 兜底：忘记 cancel 也不会泄漏
}

extension EventBusImpl {
    /// 返回订阅句柄的订阅方式：调用方把它存成一个属性，
    /// 生命周期结束（deinit）自动退订，不会像协议 subscribe 那样永久堆积。
    func subscribeAutoCancel(_ event: String, handler: @escaping () -> Void) -> BusSubscription {
        let token = subscribeToken(event, handler: handler)
        // 闭包捕获 token（值类型，安全）；只 weak 捕获 self，避免总线自己被句柄拖住
        return BusSubscription { [weak self] in
            self?.unsubscribe(token, for: event)
        }
    }
}

// MARK: 验证补强方案真的能释放被订阅者

/// 被订阅方：用来检测它是否被事件总线泄漏
final class DemoSubscriber {
    var onTickCount = 0
    func onTick() { onTickCount += 1 }
}

// MARK: - 题目 01 主体

enum Q01_ValueReferenceType {
    static func run() {
        let bus = EventBusImpl()
        var calls = 0
        bus.subscribe("tick") { calls += 1 }
        bus.publish("tick")
        bus.publish("tick")
        assert(calls == 2, "❌ 期望收到 2 次，实际 \(calls)")

        // MARK: 补强验证：subscribeAutoCancel 能在句柄释放时自动退订，不泄漏

        // 场景①：协议 subscribe（拿不到 token）→ 无法退订 → 被订阅者被永久持有
        let leakyBus = EventBusImpl()
        weak var weakLeaky: DemoSubscriber?
        do {
            let sub = DemoSubscriber()
            weakLeaky = sub
            leakyBus.subscribe("tick") { [sub] in sub.onTick() }   // 闭包强引用 sub
        }
        assert(weakLeaky != nil, "❌ 协议 subscribe 无法退订，sub 理应仍被持有（这正是泄漏）")

        // 场景②：subscribeAutoCancel → 句柄释放即自动退订 → sub 释放
        let goodBus = EventBusImpl()
        weak var weakGood: DemoSubscriber?
        do {
            let sub = DemoSubscriber()
            weakGood = sub
            let handle = goodBus.subscribeAutoCancel("tick") { [sub] in sub.onTick() }
            goodBus.publish("tick")
            assert(sub.onTickCount == 1, "❌ 应收到 1 次")
            withExtendedLifetime(handle) { }   // 确保句柄在本作用域内不被提前释放
        }
        assert(weakGood == nil, "❌ subscribeAutoCancel 应在句柄释放时自动退订，不泄漏")

        print("Q01 PASS：EventBus 用 class 实现；subscribeAutoCancel 用 deinit 兜底自动退订，不泄漏。")
    }
}
