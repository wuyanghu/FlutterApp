// MARK: - 任务模型：状态机 + 优先级 + 进度 + 续传凭据
//
// 一个任务 = 一个下载目标 + 一份进度。调度层只改它的状态，执行层只写它的字节数。

import Foundation

/// 任务状态机。调度层负责迁移，执行层不持有状态。
/// 带 String 原始值是为了能原样落库：杀进程后读回来还是同一个状态。
enum DLState: String {
    case pending      // 刚创建
    case waiting      // 已入队，等槽位（或等重试退避到点）
    case downloading  // 正在下
    case paused       // 暂停（保留续传凭据）
    case completed
    case failed
    case canceled
}

/// 优先级：数值越大越先跑；同优先级按入队顺序 FIFO。
enum DLPriority: Int {
    case low = 0
    case normal = 1
    case high = 2
}

final class DLTask {
    let id: String                   // 任务唯一标识，也是持久化记录的 key
    let url: URL                     // 源地址
    let priority: DLPriority         // 排序依据，只影响排队顺序（不抢占已在跑的任务）
    let destinationURL: URL          // 真实执行器的落盘位置

    var seq: Int = 0                 // 入队序号，用于同优先级 FIFO
    var state: DLState = .pending    // 当前状态；只由 DLScheduler 迁移
    var downloadedBytes: Int64 = 0   // 已下载字节数：进度的分子，也是 Range 续传的起点
    var totalBytes: Int64 = 0        // 文件总大小，算 progress 的分母
    var etag: String?                // 服务端文件指纹，变了就不能续传
    var resumeData: Data?            // URLSession 的续传凭据（可选，真实执行器用 Range）
    var retryCount: Int = 0          // 已重试次数，和 maxRetry 比决定还重不重
    var nextRetryAt: Date?           // 下次允许重试的时间点（指数退避）；未到点 pump 不启动
    var lastRetryDelay: TimeInterval = 0   // 上次失败安排的退避时长（秒），便于观察和测试
    var error: Error?                // 最后一次失败原因，供上层展示

    init(id: String,
         url: URL,
         priority: DLPriority = .normal,
         destinationURL: URL? = nil) {
        self.id = id
        self.url = url
        self.priority = priority
        // 没给落盘路径就放进临时目录，用 URL 最后一段当文件名（为空则用 id）
        self.destinationURL = destinationURL
            ?? FileManager.default.temporaryDirectory
                .appendingPathComponent(url.lastPathComponent.isEmpty ? id : url.lastPathComponent)
    }

    var progress: Double {
        totalBytes > 0 ? Double(downloadedBytes) / Double(totalBytes) : 0
    }

    /// 下载期间的真实落盘位置：正式路径 + `.part`。
    /// 没下完的数据只写在这里，正式路径上不会出现半个文件 —— 别的模块（播放器、预览）
    /// 只看正式路径，自然看不到半成品。完成后 rename 过去（同分区 rename 原子）。
    var partURL: URL {
        destinationURL.appendingPathExtension("part")
    }
}

extension DLTask {
    /// 高优先级在前；同优先级按入队顺序 FIFO
    static func order(_ lhs: DLTask, _ rhs: DLTask) -> Bool {
        if lhs.priority != rhs.priority { return lhs.priority.rawValue > rhs.priority.rawValue }
        return lhs.seq < rhs.seq
    }
}
