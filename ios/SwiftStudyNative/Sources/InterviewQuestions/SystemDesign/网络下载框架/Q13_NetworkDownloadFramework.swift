// MARK: - 题目 13：网络下载框架（系统设计 / 架构设计）
//
// 场景：内容平台，用户下载视频 / 课程 / 离线包（几 MB ~ 几 GB）。要求：
//       断点续传、并发控制、优先级、暂停恢复、失败重试、杀进程后可恢复。
//
// ── 分层架构（对应《网络下载框架》文档的五层）────────────────────────
//
//   API 层    DLManager        门面：addTask / pause / resume / cancel / restore
//   调度层    DLScheduler      优先级队列 + 并发控制（maxConcurrent，等价 Semaphore(3)）+ 重试
//   执行层    DLExecuting      真正收发：URLSession / Range 续传 / .part 写盘 / rename 收尾
//   存储层    DLFileStore      任务表 JSON 落盘 + 启动恢复（换 SQLite 只换实现）
//   通知层    onProgress       进度回调节流 100ms（切主线程由调用方做）
//
// ── 一个任务的生命周期（6 阶段）────────────────────────────────────
//   ① 创建校验   url 合法性 / 磁盘空间预检 / 网络类型（WiFi?）/ 秒传判断
//   ② 入队调度   优先级排序，同优先级 FIFO；并发未满才取
//   ③ 连接续传   有临时文件 → Range: bytes=N- → 期望 206；无 → 全新 GET
//   ④ 分块写盘   追加写临时文件；进度回调节流 100ms
//   ⑤ 完成校验   MD5 → 临时文件 rename 正式文件（同分区 rename 原子）→ 更新持久化
//   ⑥ 异常重试   超时指数退避 / 断网暂停 / 5xx 重试 N 次 / 404 直接失败
//
// 本目录按职责拆成多个文件，便于阅读：
//   DLTask.swift       任务模型 / 状态机 / 优先级 / .part 路径
//   DLExecuting.swift  执行层：协议 + Mock + Real（URLSession / Range / 预分配 / rename）+ 演示
//   DLScheduler.swift  调度层（并发 / 优先级 / 退避重试）
//   DLManager.swift    API 门面 + 持久化接入 + 启动恢复
//   DLStore.swift      存储层（任务表落盘 + 恢复语义）
//
// ✅ 可运行 = 调度层（并发/优先级/补位/暂停/取消/退避重试）+ 存储层（落盘/恢复/坏记录清零）。
// ✅ 执行层有真实版本 DLRealExecutor（默认不联网，设 DL_REAL_DEMO=1 才跑）。
// 📝 仍未实现：分片并发、MD5 校验、磁盘空间预检、后台下载会话 —— 边界见文末备注。
//
// 设计要点（面试会追问的四条）：
//   1. 状态机集中在调度层，执行层只管收发，不持有业务状态；
//   2. 「锁内改状态、锁外真执行」——executor 可能在回调里重入 scheduler，锁内执行会死锁
//      （和 Q01 EventBus 是同一个道理）；
//   3. 暂停不是销毁：要拿到 resumeData / 已下载字节，恢复时才能续传而不是重下；
//   4. 重试不是立刻重发：按 retryCount 指数退避（1s → 2s → 4s），任务记 nextRetryAt，
//      pump 只启动到点任务，避免服务端抖动时被自己打爆。

import Foundation

// MARK: - 自检

enum Q13_NetworkDownloadFramework {
    static func run() {
        let exec = DLMockExecutor()
        let sch = DLScheduler(maxConcurrent: 2, executor: exec)

        func make(_ id: String, _ p: DLPriority) -> DLTask {
            DLTask(id: id, url: URL(string: "https://example.com/\(id).mp4")!, priority: p)
        }
        let a = make("A", .low), b = make("B", .high), c = make("C", .normal),
            d = make("D", .high), e = make("E", .low)
        // 批量入队（对应 App 启动恢复任务的场景）：全部入队后才调度
        sch.enqueueBatch([a, b, c, d, e])

        // 并发上限 2；高优先级先跑，同优先级 FIFO（B 先于 D）
        assert(sch.runningIDs() == ["B", "D"], "期望 B、D 先跑，实际 \(sch.runningIDs())")
        assert(sch.waitingIDs() == ["C", "A", "E"], "期望等待序 C,A,E，实际 \(sch.waitingIDs())")

        // 完成一个 → 空出的槽位按优先级补位（C 是 waiting 里优先级最高的）
        b.totalBytes = 100
        b.downloadedBytes = 100
        assert(b.progress == 1.0)
        sch.didFinish(b)
        assert(b.state == .completed)
        assert(sch.runningIDs().contains("C"), "期望 C 补位，实际 \(sch.runningIDs())")

        // 暂停：状态转 paused + 必须拿到 resumeData，槽位让给 A
        sch.pause(d)
        assert(d.state == .paused)
        assert(d.resumeData != nil, "暂停必须产出 resumeData，否则恢复时只能重下")
        assert(exec.canceledIDs.contains("D"))
        assert(sch.runningIDs().contains("A"), "期望 A 补位，实际 \(sch.runningIDs())")

        // 恢复：回到等待队列（并发已满，不会立刻跑），上限恒为 2
        sch.resume(d)
        assert(d.state == .waiting)
        assert(sch.runningIDs().count == 2, "并发上限应恒为 2")

        // 取消还在等待的任务
        sch.cancel(e)
        assert(e.state == .canceled)
        assert(!sch.waitingIDs().contains("E"))

        // 抢占语义（面试必问）：高优先级任务来了，会不会打断正在下载的低优先级任务？
        // 本设计选择「不抢占」——已在跑的任务跑完再说，高优先级只影响队列排序。
        //   优点：不会频繁 cancel 产生大量 resumeData，实现简单；
        //   代价：低优先级先占满槽位时，高优先级要等一个跑完才上（若要抢占，需能安全中断并退回等待队列）。
        let execP = DLMockExecutor()
        let schP = DLScheduler(maxConcurrent: 1, executor: execP)
        let p1 = make("P1", .low), p2 = make("P2", .high)
        schP.enqueue(p1)
        schP.enqueue(p2)
        assert(schP.runningIDs() == ["P1"], "不抢占：已在跑的低优先级不会被后来的高优先级打断")
        assert(schP.waitingIDs() == ["P2"])

        // 失败重试 + 指数退避：注入假时钟，手动拨表，验证「1s → 2s → 4s」后才重试
        var fakeNow = Date(timeIntervalSince1970: 1_000_000)
        let exec2 = DLMockExecutor()
        let sch2 = DLScheduler(maxConcurrent: 1, executor: exec2,
                               now: { fakeNow }, wake: { _, _ in })   // 测试里不自动唤醒，手动 tick
        let x = make("X", .normal)
        sch2.enqueue(x)
        assert(sch2.runningIDs() == ["X"])

        let err = NSError(domain: "net", code: -1)

        // 第 1 次失败 → 退避 1s，未到点不得重发
        sch2.didFail(x, error: err)
        assert(x.retryCount == 1)
        assert(x.lastRetryDelay == 1, "第 1 次重试应退避 1s，实际 \(x.lastRetryDelay)")
        assert(x.state == .waiting && sch2.runningIDs().isEmpty, "退避期内不应立刻重发")
        fakeNow = fakeNow.addingTimeInterval(1.0)
        sch2.tick()
        assert(sch2.runningIDs() == ["X"], "到点后应重新调度")

        // 第 2 次失败 → 退避 2s，差 0.1s 也不能发
        sch2.didFail(x, error: err)
        assert(x.lastRetryDelay == 2, "第 2 次重试应退避 2s，实际 \(x.lastRetryDelay)")
        fakeNow = fakeNow.addingTimeInterval(1.9)
        sch2.tick()
        assert(sch2.runningIDs().isEmpty, "差 0.1s 未到点，不应重发")
        fakeNow = fakeNow.addingTimeInterval(0.2)
        sch2.tick()
        assert(sch2.runningIDs() == ["X"])

        // 第 3 次失败 → 退避 4s；重发后第 4 次失败次数耗尽 → failed
        sch2.didFail(x, error: err)
        assert(x.retryCount == 3)
        assert(x.lastRetryDelay == 4, "第 3 次重试应退避 4s，实际 \(x.lastRetryDelay)")
        fakeNow = fakeNow.addingTimeInterval(4.0)
        sch2.tick()
        assert(sch2.runningIDs() == ["X"])
        sch2.didFail(x, error: err)                       // 第 4 次：次数耗尽
        assert(x.state == .failed, "重试次数耗尽应置 failed")
        assert(x.retryCount == 3, "failed 时重试次数不应再增长")

        print("Q13 PASS：并发上限 / 优先级 FIFO / 补位 / 暂停续传 / 取消 / 不抢占 / 重试上限 / 指数退避 均正确。")

        checkPersistence()

        // 可选：真实网络下载演示（默认不跑，避免自检依赖网络）
        if ProcessInfo.processInfo.environment["DL_REAL_DEMO"] == "1" {
            DLRealDownloadDemo.run(urlString: "https://httpbin.org/bytes/4096",
                                   to: NSTemporaryDirectory() + "dl_demo.bin")
        }
    }
}

// MARK: - 持久化自检：写库 → 模拟重启 → 恢复语义
//
// 只验两件事：记录能不能读回来；记录和磁盘上的 .part 对不上时会不会退回从头下。

extension Q13_NetworkDownloadFramework {
    private static func checkPersistence() {
        let dir = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("dl_selftest", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let storeURL = dir.appendingPathComponent("tasks.json")

        // 情况一：.part 里真有 300 字节 → 记录可信，接着续传
        let keep = DLTask(id: "KEEP",
                          url: URL(string: "https://example.com/keep.bin")!,
                          priority: .high,
                          destinationURL: dir.appendingPathComponent("keep.bin"))
        keep.downloadedBytes = 300
        keep.totalBytes = 1000
        keep.etag = "\"v1\""

        // 情况二：记录写 300，但 .part 不在（被系统清了 / 用户手删）→ 只能从头
        let lost = DLTask(id: "LOST",
                          url: URL(string: "https://example.com/lost.bin")!,
                          destinationURL: dir.appendingPathComponent("lost.bin"))
        lost.downloadedBytes = 300
        lost.totalBytes = 1000

        let writer = DLFileStore(fileURL: storeURL)
        writer.save(keep)
        writer.save(lost)
        _ = FileManager.default.createFile(atPath: keep.partURL.path,
                                           contents: Data(repeating: 0, count: 300))

        // 模拟重启：全新的 store 和 manager，只靠磁盘上那份记录恢复
        let mgr = DLManager(maxConcurrent: 5, executor: DLMockExecutor(),
                            store: DLFileStore(fileURL: storeURL))
        let restored = mgr.restore()
        assert(restored.count == 2, "期望恢复 2 条，实际 \(restored.count)")

        let keep2 = restored.first { $0.id == "KEEP" }
        let lost2 = restored.first { $0.id == "LOST" }
        assert(keep2?.downloadedBytes == 300, "有 .part 且够 300 字节 → 应从 300 续传")
        assert(keep2?.etag == "\"v1\"", "ETag 要一起恢复，否则续传会拼坏文件")
        assert(lost2?.downloadedBytes == 0, ".part 不在 → 记录不可信，必须清零重下")

        // 清零的结果要写回库，否则下次启动又拿旧记录去续传
        let after = DLFileStore(fileURL: storeURL).loadAll()
        assert(after.first { $0.id == "LOST" }?.downloadedBytes == 0, "清零后必须回写存储")

        print("Q13 PASS（持久化）：记录读回 / ETag 一并恢复 / .part 缺失时清零重下 均正确。")
    }
}

// MARK: - 📝 设计备注（存储层 / 后台 / 优化；执行层已实现见 DLExecuting.swift）
//
// ── 1) 执行层 ─────────────────────────────────────────────────────
//   已由 DLExecuting.swift 的 DLRealExecutor 实现：URLSession dataTask + Range 续传
//   + .part 分块写盘 + 预分配 + 完成 rename + 进度节流。
//   换成 background(withIdentifier:) 配置还能让 App 被杀后继续下（本类未接）。
//
// ── 2) 响应码分支（阶段③ 的关键判断）─────────────────────────────
//   已实现：200 → 不支持 Range，清空重下 + 预分配；206 → 从已下载字节数续写
//   未实现：412（ETag 变了）、416（Range 越界）—— 两者都该丢掉 .part 从头下。
//          现在依赖失败重试，但重试仍会带旧 Range，416 会一直 416。上线前必须补。
//
// ── 3) 后台下载收尾（AppDelegate）────────────────────────────────
//   func application(_ app: UIApplication,
//                    handleEventsForBackgroundURLSession identifier: String,
//                    completionHandler: @escaping () -> Void) {
//       // 用同一个 identifier 重建 session，系统把事件回吐给你；
//       // 存下 completionHandler，等所有任务处理完再调用 —— 调早了系统会认为你没处理完。
//   }
//
// ── 4) 存储层（阶段①⑤ + 杀进程恢复）—— 已由 DLStore.swift 实现 ─────────
//   任务元数据写 JSON（DLRecord：id, url, destinationPath, downloadedBytes, totalBytes,
//   state, priority, etag, retryCount），整体重写 + .atomic。
//   上千条再换 SQLite 单行 update，只换 DLStoring 的实现，上层不动。
//   App 启动恢复（DLManager.restore）：
//     读库 → 跳过 completed / canceled → 原来 downloading 的降回待下载
//     → 查 .part：在且字节数 ≥ 记录值 → 按记录续传；否则清零重下（并回写）
//     → enqueueBatch 统一按优先级抢槽位
//   完成收尾（DLRealExecutor.promote）：
//     先 close 句柄 → 需要时在这里插 MD5 校验 → .part rename 为正式文件
//
//   为什么记录不能全信：系统清缓存、用户手删、上次 rename 到一半被打断，都会让
//   「记录里的字节数」大于「磁盘上真有的字节数」，照记录发 Range 会被服务端回 416。
//
// ── 5) 优化取舍 ──────────────────────────────────────────────────
//   进度回调节流 100ms（不节流会高频刷新 UI 导致卡顿）
//   下载前磁盘空间预检（不够直接报错，别下到一半）
//   WiFi 才自动下，蜂窝需用户确认
//   失败指数退避：1s → 2s → 4s，避免服务端抖动时被打爆
//   本地空间不足时按 LRU 淘汰已下载内容
