// MARK: - API 层：门面（业务只跟它打交道）
//
// 对外只暴露 addTask / pause / resume / cancel / restore，内部把活派给 DLScheduler，
// 顺带把状态变化落到存储层 —— 业务不该知道「写到哪个文件」这件事。

import Foundation

final class DLManager {
    private let scheduler: DLScheduler              // 排队 / 并发 / 重试都归它管
    private let store: DLStoring?                   // 可空：只跑内存任务的场景不需要落库
    private var tasks: [String: DLTask] = [:]       // id → 任务，pause/resume/cancel 靠它查
    private var lastPersist: [String: Date] = [:]   // 进度落库节流，按 task.id 记
    private let persistInterval: TimeInterval       // 两次进度落库的最小间隔（秒）
    private let now: () -> Date                     // 可注入时钟，测节流时拨假时间

    init(maxConcurrent: Int = 3,
         executor: DLExecuting,
         store: DLStoring? = nil,
         persistInterval: TimeInterval = 1,
         now: @escaping () -> Date = Date.init) {
        self.scheduler = DLScheduler(maxConcurrent: maxConcurrent, executor: executor)
        self.store = store
        self.persistInterval = persistInterval
        self.now = now
    }

    /// ① 创建 → 校验 → ② 入队
    @discardableResult
    func addTask(url: URL,
                 priority: DLPriority = .normal,
                 destinationURL: URL? = nil) -> DLTask {
        // 真实实现在这里做：磁盘空间预检 / 网络类型判断（蜂窝需确认）/ 秒传判断
        let task = DLTask(id: UUID().uuidString,
                          url: url,
                          priority: priority,
                          destinationURL: destinationURL)
        tasks[task.id] = task
        // 先落库再入队：中途崩溃最多多一条 pending 记录（重启后重下，无害），
        // 反过来则任务直接消失
        persist(task)
        scheduler.enqueue(task)
        return task
    }

    func pause(_ id: String) {
        guard let task = tasks[id] else { return }
        scheduler.pause(task)
        persist(task)
    }

    func resume(_ id: String) {
        guard let task = tasks[id] else { return }
        scheduler.resume(task)
        persist(task)
    }

    func cancel(_ id: String) {
        guard let task = tasks[id] else { return }
        scheduler.cancel(task)
        store?.remove(id)                                      // 用户明确不要了，记录删掉
        try? FileManager.default.removeItem(at: task.partURL)  // 半成品一并清掉，别占着空间
        tasks[id] = nil
        lastPersist[id] = nil
    }

    // MARK: - 执行层回调接到这里

    /// 进度：按 persistInterval 节流落库。
    /// 每条进度都写盘的话要频繁全量重写 JSON；1s 一次最坏丢 1 秒进度，
    /// 重启后从记录值续传，重复下这一小段而已。
    func noteProgress(_ task: DLTask) {
        let current = now()
        if let last = lastPersist[task.id],
           current.timeIntervalSince(last) < persistInterval { return }
        lastPersist[task.id] = current
        persist(task)
    }

    func noteFinished(_ task: DLTask) {
        scheduler.didFinish(task)
        persist(task)
    }

    func noteFailed(_ task: DLTask, error: Error) {
        scheduler.didFail(task, error: error)
        persist(task)
    }

    // MARK: - 启动恢复

    /// App 启动调一次：把上次没下完的任务捡回来。
    /// completed / canceled 直接跳过；其余（pending / waiting / downloading / paused）重新排队。
    @discardableResult
    func restore() -> [DLTask] {
        guard let store = store else { return [] }

        var restored: [DLTask] = []
        for record in store.loadAll() {
            guard let state = DLState(rawValue: record.state),
                  state != .completed, state != .canceled else { continue }
            guard let (task, part) = DLRestore.makeTask(record) else { continue }
            // .part 不可信时把清零后的值写回，免得下次启动又拿旧记录去续传
            if part == .restart { store.save(task) }
            tasks[task.id] = task
            restored.append(task)
        }
        // 一次性全部入队再调度：按优先级排序后统一抢槽位（逐个 enqueue 会先到先得）
        scheduler.enqueueBatch(restored)
        return restored
    }

    func runningIDs() -> [String] { scheduler.runningIDs() }

    private func persist(_ task: DLTask) {
        store?.save(task)
    }
}
