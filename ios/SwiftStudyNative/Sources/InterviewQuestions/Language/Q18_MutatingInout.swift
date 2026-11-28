// MARK: - 题目 18：mutating / nonmutating / inout 的区别
//
// 三者回答的是同一个问题：**改的是哪一份内存，改完要不要写回去。**
//
//   mutating    → 改 self 自己的存储（本质是 self 隐式 inout）
//   nonmutating → 不碰 self，写到外部存储（self 只是壳）
//   inout       → 改调用方那一份，函数返回时写回
//
// 最反直觉的一条：nonmutating setter 让 `let` 实例也能赋值，
// 因为「写入」这件事根本没落在 self 上，const 限制自然管不到。
//
// 本文件为纯声明（无顶层代码），可直接加入 Xcode app target；界面入口见同文件的 Q18_MutatingInoutView。

import SwiftUI

// MARK: - 演示 1：mutating —— 改自己

struct MutatingCounter {
    private(set) var value = 0

    mutating func add(_ delta: Int) {
        value += delta
    }

    // ⬇️ 去掉 mutating 就编译不过：cannot assign to property: 'self' is immutable
    // func tryAdd(_ delta: Int) { value += delta }
}

// MARK: - 演示 2：nonmutating —— 不改自己，写去外部

final class PreferenceStore {
    static let shared = PreferenceStore()
    var volume = 3
}

struct VolumeSetting {
    /// 读写都不落在 self 上，所以这个 setter 可以标 nonmutating。
    var volume: Int {
        get { PreferenceStore.shared.volume }
        nonmutating set { PreferenceStore.shared.volume = newValue }
    }
}

// MARK: - 演示 3：inout —— 改调用方那一份

struct Slot {
    var a = 0
    var b = 0
}

enum InoutDemo {
    static func double(_ x: inout Int) {
        x *= 2
    }

    /// 两个不同存储可以同时 inout；同一个属性传两次会触发独占性检查崩溃。
    static func bumpBoth(_ first: inout Int, _ second: inout Int) {
        first += 1
        second += 1
    }
}

// MARK: - 纯逻辑入口（控制台跑一遍）

enum Q18_MutatingInout {
    static func run() {
        var counter = MutatingCounter()
        counter.add(5)
        print("mutating：counter.value = \(counter.value)")        // 5

        let setting = VolumeSetting()                              // 故意用 let
        setting.volume = 10                                        // 竟然能赋值
        print("nonmutating：store.volume = \(PreferenceStore.shared.volume)")  // 10

        var x = 7
        InoutDemo.double(&x)
        print("inout：x = \(x)")                                   // 14

        var slot = Slot()
        InoutDemo.bumpBoth(&slot.a, &slot.b)
        print("inout 双参：slot = (\(slot.a), \(slot.b))")          // (1, 1)
    }
}

// MARK: - 界面

struct Q18_MutatingInoutView: View {
    @State private var counter = MutatingCounter()
    @State private var slot = Slot()
    @State private var plainInt = 7
    @State private var logs: [String] = []

    var body: some View {
        List {
            Section {
                Text("三者都在回答：改的是哪一份内存，改完要不要写回去。点按钮看数值变化。")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }

            Section("mutating · 改 self 自己的存储") {
                Button("counter.add(5)") {
                    let before = counter.value
                    counter.add(5)
                    log("mutating：counter.value \(before) → \(counter.value)")
                }
                valueLine("counter.value = \(counter.value)")
                Text("换成 `let counter` 就调不动了：没有可写回的地方。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section("nonmutating · 不碰 self，写到外部存储") {
                Button("setting.volume += 1（setting 是 let）") {
                    let before = PreferenceStore.shared.volume
                    let setting = VolumeSetting()          // let，照样能赋值
                    setting.volume = before + 1
                    log("nonmutating：store.volume \(before) → \(PreferenceStore.shared.volume)")
                }
                valueLine("PreferenceStore.shared.volume = \(PreferenceStore.shared.volume)")
                Text("self 没有变，变的是单例 —— 所以 const 限制管不到这次写入。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section("inout · 改调用方那一份，返回时写回") {
                Button("double(&plainInt)") {
                    let before = plainInt
                    InoutDemo.double(&plainInt)
                    log("inout：plainInt \(before) → \(plainInt)")
                }
                Button("bumpBoth(&slot.a, &slot.b)") {
                    let before = "(\(slot.a), \(slot.b))"
                    // slot 是 @State 的包装值，本质是计算属性：一次调用里对它两次写回，
                    // 编译器无法保证写回顺序不踩别名，直接拒绝。先落到局部存储再整体写回。
                    var copy = slot
                    InoutDemo.bumpBoth(&copy.a, &copy.b)
                    slot = copy
                    log("inout 双参：slot \(before) → (\(slot.a), \(slot.b))")
                }
                valueLine("plainInt = \(plainInt)，slot = (\(slot.a), \(slot.b))")
                Text("局部变量的两个不同属性可以同时 inout；@State 的值是计算属性，得先拷出来再写回。")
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
        .navigationTitle("mutating / inout")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            if logs.isEmpty {
                log("起始：counter.value = \(counter.value)，store.volume = \(PreferenceStore.shared.volume)，plainInt = \(plainInt)")
            }
        }
    }

    private func valueLine(_ text: String) -> some View {
        Text(text)
            .font(.system(.subheadline, design: .monospaced))
            .foregroundStyle(.primary)
    }

    private func log(_ line: String) {
        logs.append(line)
    }
}
