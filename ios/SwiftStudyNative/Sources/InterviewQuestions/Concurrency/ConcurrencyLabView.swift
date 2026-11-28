import SwiftUI
import Foundation

/// 并发 Lab：6 个可跑的小实验，每个只回答一个问题。
///
/// 点一行跑一次，日志直接显示在下方（同时 print 到 Xcode 控制台）。
/// 每行日志形如 `  315ms  T13830833  子任务结束`：
///   左边是距本次开跑的毫秒数 —— 看「是同时等还是叠加等」；
///   中间是线程号 —— 看「挂起恢复后有没有换线程」。
struct ConcurrencyLabView: View {
    @State private var lines: [String] = []
    @State private var running: String?

    var body: some View {
        List {
            Section {
                ForEach(Self.demos) { demo in
                    Button {
                        start(demo)
                    } label: {
                        HStack(alignment: .firstTextBaseline, spacing: 12) {
                            VStack(alignment: .leading, spacing: 3) {
                                Text(demo.title)
                                    .font(.subheadline)
                                Text(demo.summary)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer(minLength: 0)
                            if running == demo.title {
                                ProgressView()
                            } else {
                                Image(systemName: "play.circle.fill")
                                    .foregroundStyle(.tint)
                            }
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .disabled(running != nil)
                }
            } header: {
                Text("点一条跑一次")
            } footer: {
                Text(running == nil
                     ? "日志在下方，也可以看 Xcode 控制台。"
                     : "正在跑「\(running ?? "")」…")
            }

            Section("输出") {
                if lines.isEmpty {
                    Text("还没跑过。")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(Array(lines.enumerated()), id: \.offset) { _, line in
                        Text(line)
                            .font(.caption2.monospaced())
                            .textSelection(.enabled)
                    }
                }
            }
        }
        .navigationTitle("并发 Lab")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if !lines.isEmpty {
                Button("清空") { lines = [] }
            }
        }
    }

    private func start(_ demo: LabDemo) {
        guard running == nil else { return }
        running = demo.title
        lines = []

        // 视图的 Task 继承 MainActor，所以 await 回来后可以直接改 @State
        Task {
            let trace = LabTrace()
            await demo.run(trace)
            lines = trace.lines
            running = nil
        }
    }

    // MARK: - 清单

    private struct LabDemo: Identifiable {
        let id = UUID()
        let title: String
        let summary: String
        let run: (LabTrace) async -> Void
    }

    private static let demos: [LabDemo] = [
        .init(title: "CT01  await 挂起 ≠ 阻塞",
              summary: "三个 300ms 同时等，总耗时只 300ms；线程号还会变",
              run: CT01_AwaitSuspends.run),

        .init(title: "CT02  串行 await vs 并行 async let",
              summary: "顺序写两个 await 是 600ms，async let 才是 300ms",
              run: CT02_SerialVsParallel.run),

        .init(title: "CT03  Task { } 是非结构化的",
              summary: "父不等它、取消也不传给它 —— 野任务",
              run: CT03_UnstructuredTask.run),

        .init(title: "CT04  async let 是结构化的",
              summary: "块退出前一定收尾：用了就等完，没用就取消掉",
              run: CT04_StructuredAsyncLet.run),

        .init(title: "CT05  取消是协作式的",
              summary: "不检查标志就停不下来；yield 不算检查点",
              run: CT05_CooperativeCancel.run),

        .init(title: "CT06  continuation 桥接回调",
              summary: "漏 resume 会永久挂起，还能看到运行时警告",
              run: CT06_ContinuationBridge.run),
    ]
}
