//
//  QuoteStore.swift
//  SwiftStudy
//
//  行情列表的状态持有者。这一版刻意保留高频场景下的常见写法，不做任何优化：
//    1. 每个 tick 直接写 @Observable 数组，没有合帧
//    2. 每个 tick 调一次 Date()，批次内本可以只取一次
//    3. 涨幅榜模式下每批全量 sort + 重建索引
//

import Foundation
import Observation

@Observable
final class QuoteStore {
    private(set) var quotes: [Quote] = []

    /// 打开后每批更新都会按涨幅重排
    var sortByChange = false

    @ObservationIgnored private var index: [String: Int] = [:]

    private static let baseSymbols = [
        "BTC", "ETH", "SOL", "BNB", "XRP", "DOGE", "ADA", "AVAX", "LINK", "DOT",
        "MATIC", "LTC", "TRX", "ATOM", "UNI", "APT", "ARB", "OP", "SUI", "TIA",
        "SEI", "INJ", "NEAR", "FIL", "AAVE", "ETC", "HBAR", "RNDR", "FTM", "GRT"
    ]

    func bootstrap(count: Int) {
        var result: [Quote] = []
        result.reserveCapacity(count)

        for i in 0..<count {
            let name = i < Self.baseSymbols.count ? Self.baseSymbols[i] : "ALT\(i)"
            let symbol = "\(name)/USDT"
            // 让不同币种价格量级不同，看起来更像真实行情
            let base = Double.random(in: 0.5...60000)
            let price = (base * 100).rounded() / 100

            result.append(Quote(symbol: symbol,
                                price: price,
                                openPrice: price,
                                changePercent: 0,
                                direction: 0,
                                updatedAt: Date()))
        }

        quotes = result
        rebuildIndex()
    }

    func apply(_ ticks: [Tick]) {
        for tick in ticks {
            guard let i = index[tick.symbol] else { continue }
            quotes[i].price = tick.price
            quotes[i].changePercent = (tick.price - quotes[i].openPrice) / quotes[i].openPrice * 100
            quotes[i].direction = tick.direction
            quotes[i].updatedAt = Date()
        }

        if sortByChange {
            quotes.sort { $0.changePercent > $1.changePercent }
            rebuildIndex()
        }
    }

    private func rebuildIndex() {
        var map: [String: Int] = [:]
        map.reserveCapacity(quotes.count)
        for (i, quote) in quotes.enumerated() {
            map[quote.symbol] = i
        }
        index = map
    }
}
