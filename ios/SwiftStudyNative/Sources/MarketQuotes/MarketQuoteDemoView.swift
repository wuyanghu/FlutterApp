//
//  MarketQuoteDemoView.swift
//  SwiftStudy
//
//  行情列表高刷的「未优化基线」：先用最直觉的写法把推送直接怼到列表上，
//  观察主线程被压满之后 FPS 掉到多少。后续优化都以这一版为对照。
//
//  刻意保留的开销（优化时的清单）：
//    1. 每个 tick 直接写 @Observable 数组 → 每批触发一次整表重建
//    2. 每行每次重建都新建 NumberFormatter / DateFormatter
//    3. 每行一个 .animation(value: price) → 高频起动画事务
//    4. 涨幅榜模式每批全量排序 + 重建索引 → 行顺序抖动
//    5. List 一次性渲染全部行，没有可见区域裁剪之外的手段
//

import SwiftUI

struct MarketQuoteDemoView: View {
    @State private var store = QuoteStore()
    @State private var feed = QuoteFeed()
    @State private var perf = PerfMonitor()

    @State private var isRunning = false
    @State private var ticksPerSecond: Double = 3000
    /// 每批的投递间隔（毫秒）。它决定每秒刷几次界面，和「每秒推送多少条」是两件事。
    @State private var intervalMs: Double = 5
    @State private var sortByChange = false

    /// 交易对数量，控制单屏渲染压力
    private let symbolCount = 80

    var body: some View {
        VStack(spacing: 0) {
            perfBar
            Divider()
            quoteList
            Divider()
            controlBar
        }
        .navigationTitle("行情列表高刷")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear(perform: bootstrap)
        .onDisappear(perform: stopFeed)
        .onChange(of: ticksPerSecond) { _, value in
            feed.ticksPerSecond = value
        }
        .onChange(of: intervalMs) { _, value in
            feed.interval = value / 1000
        }
        .onChange(of: sortByChange) { _, value in
            store.sortByChange = value
        }
    }

    // MARK: - 指标栏

    private var perfBar: some View {
        HStack(spacing: 20) {
            metric(title: "FPS", value: String(format: "%.0f", perf.fps), tint: fpsTint)
            metric(title: "推送", value: String(format: "%.0f/s", perf.ticksPerSecond), tint: .primary)
            metric(title: "交易对", value: "\(store.quotes.count)", tint: .primary)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
    }

    private var fpsTint: Color {
        if perf.fps >= 55 { return Color(red: 0.11, green: 0.66, blue: 0.42) }
        if perf.fps >= 40 { return Color(red: 0.90, green: 0.60, blue: 0.10) }
        return Color(red: 0.86, green: 0.24, blue: 0.24)
    }

    private func metric(title: String, value: String, tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(.system(size: 10))
                .foregroundStyle(.secondary)
            Text(value)
                .font(.system(size: 15, weight: .medium))
                .monospacedDigit()
                .foregroundStyle(tint)
        }
    }

    // MARK: - 列表

    private var quoteList: some View {
        List(store.quotes) { quote in
            QuoteRowView(quote: quote)
                .listRowInsets(EdgeInsets(top: 6, leading: 16, bottom: 6, trailing: 16))
                .listRowSeparator(.hidden)
        }
        .listStyle(.plain)
    }

    // MARK: - 控制栏

    private var controlBar: some View {
        VStack(spacing: 10) {
            sliderRow(title: "推送频率",
                      value: $ticksPerSecond,
                      range: 200...6000,
                      step: 100,
                      text: "\(Int(ticksPerSecond))/s")

            sliderRow(title: "刷新间隔",
                      value: $intervalMs,
                      range: 5...200,
                      step: 5,
                      text: intervalText)

            HStack(spacing: 12) {
                Button {
                    sortByChange.toggle()
                } label: {
                    Text(sortByChange ? "排序：涨幅榜" : "排序：固定")
                        .font(.system(size: 13))
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(Color(.secondarySystemBackground))
                        .clipShape(Capsule())
                }
                .buttonStyle(.plain)

                Spacer(minLength: 0)

                Button {
                    isRunning ? stopFeed() : startFeed()
                } label: {
                    Text(isRunning ? "暂停" : "继续")
                        .font(.system(size: 13, weight: .medium))
                        .padding(.horizontal, 18)
                        .padding(.vertical, 6)
                        .background(Color(.secondarySystemBackground))
                        .clipShape(Capsule())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
    }

    private func sliderRow(title: String,
                           value: Binding<Double>,
                           range: ClosedRange<Double>,
                           step: Double,
                           text: String) -> some View {
        HStack(spacing: 10) {
            Text(title)
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
                .frame(width: 56, alignment: .leading)

            Slider(value: value, in: range, step: step)

            Text(text)
                .font(.system(size: 12))
                .monospacedDigit()
                .frame(width: 92, alignment: .trailing)
        }
    }

    /// 直接显示「间隔 + 等效批次」，避免只看到 ms 却不知道每秒刷几次
    private var intervalText: String {
        String(format: "%.0fms·%.0f批/s", intervalMs, 1000 / intervalMs)
    }

    // MARK: - 生命周期

    private func bootstrap() {
        store.bootstrap(count: symbolCount)
        store.sortByChange = sortByChange

        feed.ticksPerSecond = ticksPerSecond
        feed.interval = intervalMs / 1000
        feed.configure(symbols: store.quotes.map(\.symbol),
                       prices: store.quotes.map(\.price))
        feed.onBatch = { batch in
            perf.recordTicks(batch.count)
            store.apply(batch)
        }

        perf.start()
        startFeed()
    }

    private func startFeed() {
        feed.start()
        isRunning = true
    }

    private func stopFeed() {
        feed.stop()
        isRunning = false
    }
}

// MARK: - 单行

struct QuoteRowView: View {
    let quote: Quote

    // 未优化点：这两个会在每次重建时重新构造
    private let priceFormatter: NumberFormatter = {
        let formatter = NumberFormatter()
        formatter.numberStyle = .decimal
        formatter.minimumFractionDigits = 2
        formatter.maximumFractionDigits = 2
        return formatter
    }()

    private let timeFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "HH:mm:ss.SSS"
        return formatter
    }()

    var body: some View {
        let priceText = priceFormatter.string(from: NSNumber(value: quote.price)) ?? "—"
        let timeText = timeFormatter.string(from: quote.updatedAt)
        let percentText = (quote.changePercent >= 0 ? "+" : "") + String(format: "%.2f%%", quote.changePercent)

        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text(quote.symbol)
                    .font(.system(size: 15, weight: .semibold))
                Text(timeText)
                    .font(.system(size: 11))
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
            }

            Spacer(minLength: 8)

            VStack(alignment: .trailing, spacing: 3) {
                Text(priceText)
                    .font(.system(size: 16, weight: .medium))
                    .monospacedDigit()
                    .foregroundStyle(tint)
                Text(percentText)
                    .font(.system(size: 12))
                    .monospacedDigit()
                    .foregroundStyle(tint)
            }
        }
        .padding(.vertical, 2)
        .padding(.horizontal, 4)
        .background(tint.opacity(quote.direction == 0 ? 0 : 0.10))
        .clipShape(RoundedRectangle(cornerRadius: 6))
        .animation(.easeOut(duration: 0.35), value: quote.price)
    }

    /// 涨红跌绿
    private var tint: Color {
        switch quote.direction {
        case 1: return Color(red: 0.86, green: 0.24, blue: 0.24)
        case -1: return Color(red: 0.11, green: 0.66, blue: 0.42)
        default: return .primary
        }
    }
}

#Preview {
    NavigationStack {
        MarketQuoteDemoView()
    }
}
