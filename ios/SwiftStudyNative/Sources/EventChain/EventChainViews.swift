//
//  EventChainViews.swift
//  SwiftStudyNative
//
//  事件链实验台的定制视图：每个视图对应文档里的一个机制点，
//  命中 / 截获 / 冒泡过程通过 logger 打到底部日志。
//

import UIKit

/// 日志回调：各实验视图把分发过程打给 VC
typealias EventLogger = (String) -> Void

/// 根视图：hitTest 定位结束后打一条「命中谁」，一次触摸只打一条
final class EventChainRootView: UIView {
    var logger: EventLogger?

    override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
        let hit = super.hitTest(point, with: event)
        if let hit {
            logger?("[hitTest] 命中 \(type(of: hit))")
        }
        return hit
    }
}

/// 扩大热区：pointInside 把判定范围向外扩 12pt（20pt 按钮 → 44pt 热区）
final class ExpandedHitButton: UIButton {
    var logger: EventLogger?

    override func point(inside point: CGPoint, with event: UIEvent?) -> Bool {
        let hotZone = bounds.insetBy(dx: -12, dy: -12)
        let inside = hotZone.contains(point)
        if inside && !bounds.contains(point) {
            logger?("[hitTest] 点在 bounds 外、热区内 → pointInside 扩大命中")
        }
        return inside
    }
}

/// 点击穿透蒙层：hitTest 直接返回 nil，整棵子树不参与命中，点击落到下层
final class PassthroughOverlay: UIView {
    var logger: EventLogger?

    override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
        if bounds.contains(point) {
            logger?("[hitTest] 蒙层 hitTest 返回 nil → 穿透给下层")
        }
        return nil
    }
}

/// 越界转发容器：点在 bounds 外时手动递归子视图（凸起 Tab 场景）
final class OverflowContainer: UIView {
    var logger: EventLogger?

    override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
        // 先走系统流程；点在 bounds 外时 super 会返回 nil
        if let hit = super.hitTest(point, with: event) {
            return hit
        }
        for sub in subviews.reversed() {
            let p = convert(point, to: sub)
            if let hit = sub.hitTest(p, with: event) {
                logger?("[hitTest] 越界点转发给 \(type(of: hit))")
                return hit
            }
        }
        return nil
    }
}

/// 冒泡视图：touchesBegan 打日志后显式上抛 nextResponder，
/// touchesCancelled 用来观察「手势吞掉触摸」
final class BubblyView: UIView {
    var name = "View"
    var logger: EventLogger?

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        logger?("[响应链] \(name).touchesBegan → 上抛 nextResponder")
        next?.touchesBegan(touches, with: event)
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        logger?("[手势] \(name).touchesCancelled —— 触摸被手势吞掉")
        next?.touchesCancelled(touches, with: event)
    }
}