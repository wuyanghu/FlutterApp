//
//  StateVsStateObjectDemo.swift
//  SwiftStudy
//
//  @StateObject / @State 持有对象时的三种组合，用同一套计数和实例号做对照。
//  只看三件事：实例换了没有、一共造过几个、改值能不能刷新界面。
//
//  读法：@State 那两栏会列出好几个实例号（每个都是一次 View 初始化造出来的），
//  但界面用的始终是第一个——其余造完就没人要了。
//
//  打开 Xcode 底部控制台还能看到 init/deinit 的成对打印，对照看更直观。
//

import SwiftUI

// MARK: - 构造计数 + 实例号历史（三种组合共用一份账本）
enum ConstructLog {
    static private(set) var created: [String: Int] = [:]
    static private(set) var serials: [String: [String]] = [:]
    static private(set) var destroyed: [String: Int] = [:]

    static func record(_ tag: String, serial: String) {
        created[tag, default: 0] += 1
        serials[tag, default: []].append(serial)
    }

    static func count(_ tag: String) -> Int {
        created[tag] ?? 0
    }

    static func destroy(_ tag: String) {
        destroyed[tag, default: 0] += 1
    }

    static func destroyedCount(_ tag: String) -> Int {
        destroyed[tag] ?? 0
    }

    // 只列最近 6 个，多了会撑破一行
    static func history(_ tag: String) -> String {
        let all = serials[tag] ?? []
        let shown = all.count > 6 ? Array(all.suffix(5)) : all
        let prefix = all.count > 6 ? "… " : ""
        return prefix + shown.map { "#\($0)" }.joined(separator: " ")
    }

    static func reset() {
        created.removeAll()
        serials.removeAll()
        destroyed.removeAll()
    }
}

// MARK: - 旧世界：ObservableObject + @Published
final class Ticker: ObservableObject {
    @Published var value = 0

    // 实例号用来判断「现在用的是不是同一个对象」，光看构造次数会误以为被重建了
    let serial = String(UUID().uuidString.prefix(4))
    private let tag: String

    init(tag: String) {
        self.tag = tag
        ConstructLog.record(tag, serial: serial)
        print("[Ticker][\(tag)] init   #\(serial)   累计创建 \(ConstructLog.count(tag))")
    }

    // 被丢弃的实例最终会走到这里：条数对得上说明没有泄漏；deinit 常滞后一轮重建才发生
    deinit {
        ConstructLog.destroy(tag)
        print("[Ticker][\(tag)] deinit #\(serial)   累计销毁 \(ConstructLog.destroyedCount(tag))")
    }
}

// MARK: - 新世界：@Observable
@Observable
final class ModernTicker {
    var value = 0
    let serial = String(UUID().uuidString.prefix(4))
    private let tag: String

    init(tag: String) {
        self.tag = tag
        ConstructLog.record(tag, serial: serial)
        print("[ModernTicker][\(tag)] init   #\(serial)   累计创建 \(ConstructLog.count(tag))")
    }

    deinit {
        ConstructLog.destroy(tag)
        print("[ModernTicker][\(tag)] deinit #\(serial)   累计销毁 \(ConstructLog.destroyedCount(tag))")
    }
}

// MARK: - 外层：负责制造「重建子视图」的机会
struct StateVsStateObjectDemo: View {
    @State private var rebuilds = 0

    // 每次进入本页把计数清零，否则反复进出后数字会一直叠加上去
    init() {
        ConstructLog.reset()
    }

    var body: some View {
        VStack(spacing: 0) {
            InnerDemo()

            Divider()

            Button {
                rebuilds += 1
                print("========== 第 \(rebuilds) 次重建 ==========")
            } label: {
                Label("重建子视图（已 \(rebuilds) 次）", systemImage: "arrow.clockwise")
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 4)
            }
            .buttonStyle(.borderedProminent)
            .padding()
        }
        .navigationTitle("对象持有方式对比")
        .navigationBarTitleDisplayMode(.inline)
    }
}

// MARK: - 内层：三种组合并排
private struct InnerDemo: View {
    // 初值表达式被包成 autoclosure：SwiftUI 需要时才执行，已有实例就不执行
    @StateObject private var byStateObject = Ticker(tag: "StateObject")

    // 初值在 View 初始化时直接执行：每重建一次就 new 一个，新的被丢弃，留的仍是第一个
    @State private var byState = Ticker(tag: "State")

    @State private var byStateModern = ModernTicker(tag: "StateModern")

    var body: some View {
        List {
            Section {
                row(serial: byStateObject.serial,
                    value: byStateObject.value,
                    tag: "StateObject",
                    action: { byStateObject.value += 1 })
            } header: {
                Text("@StateObject + ObservableObject")
            } footer: {
                Text("只造过一个，@Published 变化自动刷新。持有 ObservableObject 的正解。")
            }

            Section {
                row(serial: byState.serial,
                    value: byState.value,
                    tag: "State",
                    action: { byState.value += 1 })
            } header: {
                Text("@State + ObservableObject")
            } footer: {
                Text("实例一直是最初那个、值也没重置，但每点一次重建就多造一个（看「已造过」）。而且改 value 界面不动——没人订阅 objectWillChange。")
            }

            Section {
                row(serial: byStateModern.serial,
                    value: byStateModern.value,
                    tag: "StateModern",
                    action: { byStateModern.value += 1 })
            } header: {
                Text("@State + @Observable（iOS 17）")
            } footer: {
                Text("刷新回来了，靠 Observation 按属性追踪。但「已造过」照样在涨——iOS 17 只换了通知机制，没有解决初值表达式重复执行。")
            }
        }
    }

    private func row(serial: String,
                     value: Int,
                     tag: String,
                     action: @escaping () -> Void) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text("实例 #\(serial)")
                    .monospaced()
                Spacer()
                Text("构造 \(ConstructLog.count(tag)) 次")
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
            Text("已造过：\(ConstructLog.history(tag))")
                .font(.caption2)
                .foregroundColor(.secondary)
            Text("value = \(value)")
                .font(.callout)
            Button("改 value") { action() }
        }
    }
}

// MARK: - Preview
#Preview {
    NavigationStack {
        StateVsStateObjectDemo()
    }
}
