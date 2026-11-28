// MARK: - 题目 03：@escaping 闭包 & 循环引用
//
// 现象：下面这段代码有循环引用，Subscriber 永不释放：
//   class Subscriber {
//       let bus: MiniEventBus
//       init(bus: MiniEventBus) {
//           self.bus = bus
//           bus.subscribe("e") { [self] in self.handled = true }  // bus→闭包→self→bus
//       }
//   }
//
// 要求：修复循环引用（用捕获列表 [weak self]），并保证事件仍能正确触发。
//
// 注：为避免与 Q01 的 EventBus 重名（同一模块里会“重复声明”），这里用 MiniEventBus。
// 本文件为纯声明（无顶层代码），可直接加入 Xcode app target；批量运行见同目录 run.sh。

import Foundation

protocol MiniEventBus {
    func subscribe(_ event: String, handler: @escaping () -> Void)
    func publish(_ event: String)
}

final class MiniBus: MiniEventBus {
    private var handlers: [String: [() -> Void]] = [:]
    func subscribe(_ event: String, handler: @escaping () -> Void) { handlers[event, default: []].append(handler) }
    func publish(_ event: String) { (handlers[event] ?? []).forEach { $0() } }
}

// 泄漏版本（仅演示，不要这样写）
class LeakySubscriber {
    var handled = false
    let bus: MiniEventBus
    init(bus: MiniEventBus) {
        self.bus = bus
        bus.subscribe("e") { [self] in self.handled = true }   // ❌ 循环引用
    }
}

// 修复版本：捕获 [weak self]
class SafeSubscriber {
    var handled = false
    let bus: MiniEventBus
    init(bus: MiniEventBus) {
        self.bus = bus
        bus.subscribe("e") { [weak self] in self?.handled = true }   // ✅
    }
}

enum Q03_EscapingClosureRetainCycle {
    static func run() {
        let bus = MiniBus()
        let s = SafeSubscriber(bus: bus)
        bus.publish("e")
        assert(s.handled, "❌ 修复后事件应触发 handled")
        print("Q03 PASS：用 [weak self] 打破 bus→闭包→self→bus 循环引用，事件仍正常。")
    }
}
