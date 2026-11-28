import SwiftUI

/// 21 个设计模式的运行入口。每条点下去执行对应 `*Main.main()`，print 结果在 Xcode 控制台。
struct DesignPatternMenuView: View {
    @State private var lastRun: String?

    var body: some View {
        List {
            section("创建型 4", Self.creational)
            section("结构型 7", Self.structural)
            section("行为型 10", Self.behavioral)

            Section {
                Text(lastRun.map { "已执行「\($0)」，print 输出在 Xcode 控制台。" }
                    ?? "点一行即执行对应 *Main 的 main()。")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
        .navigationTitle("设计模式")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func section(_ title: String, _ items: [PatternItem]) -> some View {
        Section(title) {
            ForEach(items) { item in
                Button {
                    item.run()
                    lastRun = item.title
                } label: {
                    HStack {
                        Text(item.title)
                        Spacer(minLength: 8)
                        Text(item.className)
                            .font(.caption.monospaced())
                            .foregroundStyle(.tertiary)
                        Image(systemName: "play.circle.fill")
                            .foregroundStyle(.tint)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
    }

    private struct PatternItem: Identifiable {
        let id = UUID()
        let title: String
        let className: String
        let run: () -> Void

        init(_ title: String, _ className: String, run: @escaping () -> Void) {
            self.title = title
            self.className = className
            self.run = run
        }
    }

    private static let creational: [PatternItem] = [
        .init("工厂方法：女娲造人", "NvWaMain") { NvWaMain().main() },
        .init("抽象工厂：男女两条生产线", "NvWaMain2") { NvWaMain2().main() },
        .init("建造者：按顺序组装车型", "BuilderMain") { BuilderMain().main() },
        .init("原型：克隆同款对象", "PrototypeMain") { PrototypeMain().main() },
    ]

    private static let structural: [PatternItem] = [
        .init("适配器：包装异构的用户信息", "AdapterMain") { AdapterMain().main() },
        .init("桥接：颜色 × 形状两维独立变化", "BridgeMain") { BridgeMain().main() },
        .init("组合：树形结构的统一调用", "CombineMain") { CombineMain().main() },
        .init("装饰：给成绩单层层加码", "DrcorationMain") { DrcorationMain().main() },
        .init("门面：邮局把流程收口", "FacadeMain") { FacadeMain().main() },
        .init("享元：共享内部状态", "FlyweightMain") { FlyweightMain().main() },
        .init("代理：游戏代练先代你打", "DelegateMain") { DelegateMain().main() },
    ]

    private static let behavioral: [PatternItem] = [
        .init("责任链：请求逐个向后传", "ResponseMain") { ResponseMain().main() },
        .init("命令：把操作封装成对象", "CommandMain") { CommandMain().main() },
        .init("解释器：a+b-c 求值", "InterpreterMain") { InterpreterMain().main() },
        .init("中介者：同事之间不直连", "MediatorMain") { MediatorMain().main() },
        .init("备忘录：一键恢复历史状态", "MemoMain") { MemoMain().main() },
        .init("观察者：韩非子的一举一动", "ObserverMain") { ObserverMain().main() },
        .init("状态：行为随状态切换", "StateMain") { StateMain().main() },
        .init("策略：三条锦囊随取随用", "StrategyMain") { StrategyMain().main() },
        .init("模板方法：父类定骨架", "TemplateMain") { TemplateMain().main() },
        .init("访问者：报表与员工解耦", "VisitorMain") { VisitorMain().main() },
    ]
}

#Preview {
    NavigationStack {
        DesignPatternMenuView()
    }
}
