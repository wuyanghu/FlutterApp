// MARK: - 执行层：协议 + 两个实现
//
// 调度层只依赖 DLExecuting，不关心背后是 URLSession、mock，还是别的传输实现。
// 往下三部分：协议 → Mock（确定性自检）→ Real（真实下载）→ 真实下载演示。

import Foundation

// MARK: - 协议

protocol DLExecuting: AnyObject {
    /// 开始（或继续）一个任务。真实实现里就是发请求 / Range 续传。
    func start(_ task: DLTask)

    /// 取消一个正在执行的任务。
    /// produceResumeData：暂停时要产出续传凭据，取消时不需要。
    func cancel(_ task: DLTask, produceResumeData: Bool)
}

// MARK: - Mock 执行器：只记录、不联网
//
// 调度层的自检要确定性（不依赖网络/时序），所以用它来验证并发、优先级、补位、退避。

final class DLMockExecutor: DLExecuting {
    private(set) var startedIDs: [String] = []   // 依次启动过的 id，用来断言调度顺序
    private(set) var canceledIDs: [String] = []  // 被取消 / 暂停过的 id

    func start(_ task: DLTask) { startedIDs.append(task.id) }

    func cancel(_ task: DLTask, produceResumeData: Bool) {
        canceledIDs.append(task.id)
        if produceResumeData {
            // 真实实现里这份数据来自 URLSession；这里造一个，验证「暂停必须留下续传凭据」
            task.resumeData = Data("resume-\(task.id)".utf8)
        }
    }
}

// MARK: - 真实执行器：URLSession + Range 续传 + 分块写盘
//
// 和 DLMockExecutor 实现同一个 DLExecuting，可互换：
//   · Mock  —— 只记录 id，给调度层做确定性单测；
//   · Real  —— 真的发请求、真的收数据、真的写文件（本段）。
//
// 关键点：
//   1. 续传靠 Range: bytes=N-，服务端返回 206 就追加写；返回 200 说明不支持 Range，从头重下。
//   2. 已下载字节数 downloadedBytes 就是续传凭据（不用系统 resumeData，跨启动也能接着下）。
//   3. 主动取消/暂停不回调 onFail，否则调度层会把它当失败去重试。
//   4. 下载期间只写 `.part`，正式路径上永远不出现半成品；完成时才 rename 过去。
//   5. 拿到总长就先预分配（truncate 撑到最终大小，等价 ftruncate），空间不够当场暴露。

final class DLRealExecutor: NSObject, DLExecuting {
    var onProgress: ((DLTask) -> Void)?      // 进度（后台线程回调；刷新 UI 需切主线程）
    var onFinish: ((DLTask) -> Void)?        // 成功
    var onFail: ((DLTask, Error) -> Void)?   // 失败（主动取消/暂停不回调）

    // 懒建：delegate 要传 self，init 阶段 self 还不能用
    private lazy var session: URLSession = {
        let cfg = URLSessionConfiguration.default
        cfg.timeoutIntervalForRequest = 30
        cfg.timeoutIntervalForResource = 3600
        return URLSession(configuration: cfg, delegate: self, delegateQueue: nil)
    }()

    private var taskById: [Int: DLTask] = [:]               // taskIdentifier → DLTask
    private var running: [String: URLSessionDataTask] = [:] // DLTask.id → dataTask（用于取消）
    private var handles: [Int: FileHandle] = [:]            // taskIdentifier → 落盘句柄
    private var lastProgress: [String: Date] = [:]          // 进度节流，只在 delegate 队列上读写
    // 保护 taskById / running / handles：start 在调用方线程，回调在 delegate 队列
    private let lock = NSLock()

    func start(_ task: DLTask) {
        // 只创建 .part。正式文件由完成时的 rename 产生，中途任何时刻它都不存在
        if !FileManager.default.fileExists(atPath: task.partURL.path) {
            _ = FileManager.default.createFile(atPath: task.partURL.path, contents: nil)
        }

        var req = URLRequest(url: task.url)
        if task.downloadedBytes > 0 {
            // 从第 N 字节开始要，期望 206 Partial Content
            req.setValue("bytes=\(task.downloadedBytes)-", forHTTPHeaderField: "Range")
            // 带上 ETag：服务端文件换过就别续了，否则拼出坏文件
            if let etag = task.etag { req.setValue(etag, forHTTPHeaderField: "If-Match") }
        }

        let t = session.dataTask(with: req)
        lock.lock()
        taskById[t.taskIdentifier] = task
        running[task.id] = t
        lock.unlock()
        t.resume()
    }

    func cancel(_ task: DLTask, produceResumeData: Bool) {
        lock.lock()
        let t = running[task.id]
        running[task.id] = nil
        lock.unlock()
        t?.cancel()
        // 暂停：保留 .part，下次 start 用 Range 从 downloadedBytes 接着要
        // 取消：任务不要了，半成品也不留
        if !produceResumeData {
            try? FileManager.default.removeItem(at: task.partURL)
        }
    }
}

extension DLRealExecutor: URLSessionDataDelegate {
    /// 拿到响应头：区分 200 / 206，决定从哪里开始写。
    func urlSession(_ session: URLSession,
                    dataTask: URLSessionDataTask,
                    didReceive response: URLResponse,
                    completionHandler: @escaping (URLSession.ResponseDisposition) -> Void) {
        lock.lock()
        let task = taskById[dataTask.taskIdentifier]
        lock.unlock()
        guard let task = task else { completionHandler(.cancel); return }

        let http = response as? HTTPURLResponse
        let code = http?.statusCode ?? 0
        let remaining = response.expectedContentLength   // 206 时是「剩余部分」长度

        if code == 200 {
            // 服务端不支持 Range：从 0 重下
            task.downloadedBytes = 0
            task.totalBytes = remaining > 0 ? remaining : 0
        } else if code == 206 {
            // 续传：剩余 + 已下载 = 文件总长
            task.totalBytes = task.downloadedBytes + max(remaining, 0)
        }
        if let etag = http?.value(forHTTPHeaderField: "ETag") { task.etag = etag }

        let handle = try? FileHandle(forWritingTo: task.partURL)
        if code == 200 {
            // 不支持 Range：从 0 重下。顺手预分配 —— truncate 到最终长度（等价 ftruncate(2)），
            // 不写内容只撑开长度：空间不够当场失败，不用下到 90% 才发现；
            // 写入的 offset 也永远落在文件范围内，不会写出空洞
            try? handle?.truncate(atOffset: UInt64(max(0, task.totalBytes)))
        }
        // 206 续传：文件长度已是最终大小，直接从已下载字节数接着写
        try? handle?.seek(toOffset: UInt64(max(0, task.downloadedBytes)))
        handles[dataTask.taskIdentifier] = handle

        completionHandler(.allow)
    }

    /// 每来一块就追加写盘，并更新进度（节流 100ms，避免高频回调拖垮 UI）。
    func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive data: Data) {
        // 别的任务可能正在 start() 里改 taskById，这里必须同锁读，否则字典边读边改会崩
        lock.lock()
        let task = taskById[dataTask.taskIdentifier]
        lock.unlock()
        guard let task = task else { return }
        handles[dataTask.taskIdentifier]?.write(data)
        task.downloadedBytes += Int64(data.count)

        let now = Date()
        if now.timeIntervalSince(lastProgress[task.id] ?? .distantPast) >= 0.1 {
            lastProgress[task.id] = now
            onProgress?(task)
        }
    }

    /// 结束：成功回调 onFinish，失败回调 onFail；主动取消/暂停静默收尾。
    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        let id = task.taskIdentifier
        lock.lock()
        let dlTask = taskById[id]
        let handle = handles[id]
        taskById[id] = nil
        handles[id] = nil
        if let dlTask = dlTask { running[dlTask.id] = nil }
        lock.unlock()
        try? handle?.close()

        guard let dlTask = dlTask else { return }

        if let error = error as NSError? {
            // 主动取消/暂停：调度层已经改过状态，别再报失败，否则会被当成失败重试
            if dlTask.state == .canceled || dlTask.state == .paused { return }
            if error.code == NSURLErrorCancelled { return }
            onFail?(dlTask, error)
        } else if let promoteError = promote(dlTask) {
            // rename 失败也算失败：数据还在 .part 里，下次能续，不用重下
            onFail?(dlTask, promoteError)
        } else {
            onFinish?(dlTask)
        }
    }

    /// 完成收尾：.part → 正式路径。
    /// 同分区 rename 是原子的，别的模块看到的正式文件要么不存在、要么是完整的。
    /// 真要校验 MD5，就放在 moveItem 之前：对不上删掉 .part 重下，绝不 rename。
    private func promote(_ task: DLTask) -> Error? {
        let fm = FileManager.default
        // moveItem 不覆盖已存在的目标，重复下载同一路径时先清掉旧的
        if fm.fileExists(atPath: task.destinationURL.path) {
            try? fm.removeItem(at: task.destinationURL)
        }
        do {
            try fm.moveItem(at: task.partURL, to: task.destinationURL)
            return nil
        } catch {
            return error
        }
    }
}

// MARK: - 真实下载演示（默认不自检；设置 DL_REAL_DEMO=1 才跑）
//
// 走完整链路：DLManager → DLScheduler → DLRealExecutor，进度同时落库。
// 下到一半按 Ctrl-C，再跑一次会从 .part 接着下（这就是持久化的用处）。

enum DLRealDownloadDemo {
    static func run(urlString: String, to path: String) {
        guard let url = URL(string: urlString) else {
            print("  ❌ URL 非法：\(urlString)"); return
        }
        let exec = DLRealExecutor()
        let store = DLFileStore(fileURL: URL(fileURLWithPath:
            NSTemporaryDirectory() + "dl_demo_tasks.json"))
        let manager = DLManager(maxConcurrent: 1, executor: exec, store: store)
        let sem = DispatchSemaphore(value: 0)

        exec.onProgress = { t in
            manager.noteProgress(t)          // 1s 节流落一次库
            print("  进度 \(Int(t.progress * 100))%  \(t.downloadedBytes)/\(t.totalBytes) 字节")
        }
        exec.onFinish = { t in
            manager.noteFinished(t)
            print("  ✅ 下载完成：\(t.destinationURL.path)，共 \(t.downloadedBytes) 字节")
            sem.signal()
        }
        exec.onFail = { t, e in
            manager.noteFailed(t, error: e)
            print("  ❌ 下载失败：\(e)")
            sem.signal()
        }

        print("开始真实下载：\(urlString)")
        let task = manager.addTask(url: url, priority: .high,
                                   destinationURL: URL(fileURLWithPath: path))

        if sem.wait(timeout: .now() + 60) == .timedOut {
            print("  ⏱ 60s 未完成，取消")
            manager.cancel(task.id)
        }
    }
}
