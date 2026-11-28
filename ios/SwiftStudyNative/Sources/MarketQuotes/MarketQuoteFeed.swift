//
//  MarketQuoteFeed.swift
//  SwiftStudy
//
//  行情推送源的模拟：后台队列按固定节奏产出 tick 批次，主线程消费。
//  真实场景是 WebSocket 收包循环 —— 一个网络包往往带多个交易对，所以这里也按"批"投递。
//

import Foundation

// MARK: - 数据模型

struct Quote: Identifiable, Hashable {
    let symbol: String
    var price: Double
    var openPrice: Double
    var changePercent: Double
    var direction: Int          // 1 涨 / -1 跌 / 0 平
    var updatedAt: Date

    var id: String { symbol }
}

struct Tick {
    let symbol: String
    let price: Double
    let direction: Int
}

// MARK: - 推送源

final class QuoteFeed {
    private let queue = DispatchQueue(label: "com.swiftstudy.quote.feed", qos: .userInitiated)
    private var timer: DispatchSourceTimer?
    private var symbols: [String] = []
    private var prices: [Double] = []

    // 下面两个值只在 queue 上读写，外部一律走 computed property
    private var storedInterval: Double
    private var storedTicksPerSecond: Double

    /// 每批投递的间隔（秒）。写入时若正在推送，立刻按新间隔重排定时器。
    /// 它只改节奏：每批大小 = ticksPerSecond × interval，总吞吐不变。
    var interval: Double {
        get { queue.sync { storedInterval } }
        set {
            // 0 或负值会让 DispatchSource 直接崩，兜一下
            let period = max(newValue, 0.001)
            queue.sync { storedInterval = period }
            // 已 resume 的定时器支持就地改调度，不必销毁重建；停止状态等下次 start()
            timer?.schedule(deadline: .now(), repeating: period, leeway: .milliseconds(1))
        }
    }

    /// 每秒产生的 tick 总数，由界面滑块控制
    var ticksPerSecond: Double {
        get { queue.sync { storedTicksPerSecond } }
        set { queue.sync { storedTicksPerSecond = newValue } }
    }

    /// 批次回调，已切回主线程
    var onBatch: (([Tick]) -> Void)?

    init(interval: Double = 0.005, ticksPerSecond: Double = 3000) {
        storedInterval = interval
        storedTicksPerSecond = ticksPerSecond
    }

    func configure(symbols: [String], prices: [Double]) {
        queue.sync {
            self.symbols = symbols
            self.prices = prices
        }
    }

    func start() {
        stop()
        let period = queue.sync { storedInterval }
        let timer = DispatchSource.makeTimerSource(queue: queue)
        timer.schedule(deadline: .now(), repeating: period, leeway: .milliseconds(1))
        timer.setEventHandler { [weak self] in
            self?.fire()
        }
        timer.resume()
        self.timer = timer
    }

    func stop() {
        timer?.cancel()
        timer = nil
    }

    private func fire() {
        guard !symbols.isEmpty else { return }

        let count = max(1, Int((storedTicksPerSecond * storedInterval).rounded()))
        var batch: [Tick] = []
        batch.reserveCapacity(count)

        var localPrices = prices
        for _ in 0..<count {
            let index = Int.random(in: 0..<symbols.count)
            // 三次均匀分布相加，得到一个便宜的近似正态，模拟 tick 级抖动
            let drift = Double.random(in: -1...1) + Double.random(in: -1...1) + Double.random(in: -1...1)
            let old = localPrices[index]
            let new = max(old * (1 + drift * 0.0004), old * 0.5)
            localPrices[index] = new
            batch.append(Tick(symbol: symbols[index],
                              price: new,
                              direction: new > old ? 1 : (new < old ? -1 : 0)))
        }
        prices = localPrices

        DispatchQueue.main.async { [weak self] in
            self?.onBatch?(batch)
        }
    }
}
