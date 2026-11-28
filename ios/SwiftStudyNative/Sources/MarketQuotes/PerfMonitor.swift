//
//  PerfMonitor.swift
//  SwiftStudy
//
//  用 CADisplayLink 统计实际帧率，同时汇总每秒 tick 数。
//  只做观测，不参与渲染；对外发布的属性每秒刷新一次，避免自己成为新的性能负担。
//

import UIKit
import Observation

final class DisplayLinkProxy: NSObject {
    var onFrame: ((CFTimeInterval) -> Void)?

    @objc func handle(_ link: CADisplayLink) {
        onFrame?(link.timestamp)
    }
}

@Observable
final class PerfMonitor {
    private(set) var fps: Double = 0
    private(set) var ticksPerSecond: Double = 0

    @ObservationIgnored private let proxy = DisplayLinkProxy()
    @ObservationIgnored private var link: CADisplayLink?

    @ObservationIgnored private var frameCount = 0
    @ObservationIgnored private var tickCount = 0
    @ObservationIgnored private var windowStart: CFTimeInterval = 0

    /// UIKit 侧用这个回调拿每秒结果；SwiftUI 侧直接读上面的属性
    @ObservationIgnored var onUpdate: ((_ fps: Double, _ ticksPerSecond: Double) -> Void)?

    func start() {
        guard link == nil else { return }

        proxy.onFrame = { [weak self] timestamp in
            self?.tick(timestamp)
        }
        let link = CADisplayLink(target: proxy, selector: #selector(DisplayLinkProxy.handle(_:)))
        link.add(to: .main, forMode: .common)
        self.link = link
    }

    func stop() {
        link?.invalidate()
        link = nil
        proxy.onFrame = nil
        fps = 0
        ticksPerSecond = 0
        frameCount = 0
        tickCount = 0
        windowStart = 0
    }

    /// 主线程调用，累加本批 tick 数
    func recordTicks(_ count: Int) {
        tickCount += count
    }

    private func tick(_ timestamp: CFTimeInterval) {
        frameCount += 1

        if windowStart == 0 {
            windowStart = timestamp
            return
        }

        let elapsed = timestamp - windowStart
        guard elapsed >= 1.0 else { return }

        fps = Double(frameCount) / elapsed
        ticksPerSecond = Double(tickCount) / elapsed
        onUpdate?(fps, ticksPerSecond)
        frameCount = 0
        tickCount = 0
        windowStart = timestamp
    }
}
