// MARK: - 调度层：优先级队列 + 并发控制 + 指数退避重试
//
// 只做三件事：决定「谁能跑」「同时跑几个」「失败了等多久再跑」。
// 真正的收发交给 DLExecuting，所以这里能用 mock 做确定性单测。

import Foundation

final class DLScheduler {
    let maxConcurrent: Int          // 同时在跑的任务上限（等价 Semaphore(N)）
    let maxRetry: Int               // 单个任务最多重试几次，超过就置 failed
    let baseRetryDelay: TimeInterval   // 指数退避基数：首次重试等 1s
    let maxRetryDelay: TimeInterval    // 退避封顶，避免等太久

    private let executor: DLExecuting    // 真正的收发实现：Mock 还是 URLSession 由外部注入
    private var waiting: [DLTask] = []   // 等待队列：已入队、还没抢到槽位的任务，按「优先级 + 入队序」排序
    private var running: [DLTask] = []   // 运行队列：正在执行的任务，个数恒 ≤ maxConcurrent
    private var seqCounter = 0           // 入队序号：同优先级时靠它先进先出（FIFO）
    private let lock = NSLock()          // 保护 waiting / running / seqCounter，所有读写都先加锁
    private let now: () -> Date          // 可注入时钟：测试拨假时间，生产用 Date()
    private let wake: (TimeInterval, @escaping () -> Void) -> Void   // 退避到点后怎么唤醒 pump

    init(maxConcurrent: Int = 3,
         maxRetry: Int = 3,
         executor: DLExecuting,
         baseRetryDelay: TimeInterval = 1,
         maxRetryDelay: TimeInterval = 8,
         now: @escaping () -> Date = Date.init,
         wake: @escaping (TimeInterval, @escaping () -> Void) -> Void = { delay, block in
             DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: block)
         }) {
        self.maxConcurrent = maxConcurrent
        self.maxRetry = maxRetry
        self.executor = executor
        self.baseRetryDelay = baseRetryDelay
        self.maxRetryDelay = maxRetryDelay
        self.now = now
        self.wake = wake
    }

    // ② 入队：单个入队会立刻尝试补位（用户点击下载，要马上响应）
    func enqueue(_ task: DLTask) {
        lock.lock()
        task.seq = seqCounter
        seqCounter += 1
        task.state = .waiting
        waiting.append(task)
        waiting.sort(by: DLTask.order)
        lock.unlock()
        pump()
    }

    /// 批量入队：全部入队完成后才统一调度（App 启动从 SQLite 恢复任务走这条）
    /// —— 与逐个入队的区别：先到先得 vs 先按优先级排序，会影响最初占槽的是谁。
    func enqueueBatch(_ tasks: [DLTask]) {
        lock.lock()
        for t in tasks {
            t.seq = seqCounter
            seqCounter += 1
            t.state = .waiting
            waiting.append(t)
        }
        waiting.sort(by: DLTask.order)
        lock.unlock()
        pump()
    }

    // ⑤ 完成 → 释放槽位，调度下一个
    func didFinish(_ task: DLTask) {
        lock.lock()
        task.state = .completed
        running.removeAll { $0.id == task.id }
        lock.unlock()
        pump()
    }

    // ⑥ 失败 → 按 retryCount 指数退避（1s → 2s → 4s）后回队；次数耗尽才置 failed
    func didFail(_ task: DLTask, error: Error) {
        var scheduledDelay: TimeInterval?
        lock.lock()
        task.error = error
        running.removeAll { $0.id == task.id }
        if task.retryCount < maxRetry {
            task.retryCount += 1
            let delay = Self.retryDelay(for: task.retryCount,
                                        base: baseRetryDelay, cap: maxRetryDelay)
            task.lastRetryDelay = delay
            task.nextRetryAt = now().addingTimeInterval(delay)   // 到点前 pump 不会碰它
            task.state = .waiting
            waiting.append(task)
            waiting.sort(by: DLTask.order)
            scheduledDelay = delay
        } else {
            task.state = .failed
        }
        lock.unlock()
        // 锁外安排唤醒：wake 若同步执行，锁内调用会重入 pump 死锁
        if let delay = scheduledDelay { wake(delay) { [weak self] in self?.pump() } }
        pump()
    }

    func pause(_ task: DLTask) {
        lock.lock()
        guard task.state == .downloading else { lock.unlock(); return }
        task.state = .paused
        running.removeAll { $0.id == task.id }
        lock.unlock()
        executor.cancel(task, produceResumeData: true)   // 换 resumeData，恢复时才能续传
        pump()
    }

    func resume(_ task: DLTask) {
        lock.lock()
        guard task.state == .paused else { lock.unlock(); return }
        task.state = .waiting
        waiting.append(task)
        waiting.sort(by: DLTask.order)
        lock.unlock()
        pump()
    }

    func cancel(_ task: DLTask) {
        lock.lock()
        task.state = .canceled
        let wasRunning = running.contains { $0.id == task.id }
        running.removeAll { $0.id == task.id }
        waiting.removeAll { $0.id == task.id }
        lock.unlock()
        if wasRunning { executor.cancel(task, produceResumeData: false) }
        pump()
    }

    func runningIDs() -> [String] {
        lock.lock(); defer { lock.unlock() }
        return running.map { $0.id }
    }

    func waitingIDs() -> [String] {
        lock.lock(); defer { lock.unlock() }
        return waiting.map { $0.id }
    }

    /// 核心：锁内只改状态，真正的 start 放到锁外执行（防 executor 回调重入导致死锁）。
    /// 只启动「到点」的任务：退避中的任务留在 waiting 里，等 wake / tick 再来。
    private func pump() {
        var toStart: [DLTask] = []
        let current = now()
        lock.lock()
        while running.count < maxConcurrent {
            guard let idx = waiting.firstIndex(where: { t in
                guard let due = t.nextRetryAt else { return true }   // 无退避 = 立即可跑
                return due <= current
            }) else { break }
            let t = waiting.remove(at: idx)
            t.state = .downloading
            running.append(t)
            toStart.append(t)
        }
        lock.unlock()
        toStart.forEach { executor.start($0) }
    }

    /// 外部时钟推进后调用（真实实现由 wake 的定时器触发；测试里手动拨表后调它）
    func tick() { pump() }

    /// 指数退避：第 n 次重试等 base * 2^(n-1) 秒，封顶 cap
    static func retryDelay(for retryCount: Int, base: TimeInterval, cap: TimeInterval) -> TimeInterval {
        guard retryCount > 0 else { return 0 }
        return min(base * pow(2, Double(retryCount - 1)), cap)
    }
}
