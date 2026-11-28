import Foundation

/// 并发 Lab 的统一日志器。
///
/// 每行都带 `[耗时] T<线程号>`：
/// 耗时用来看「是同时跑的，还是叠加的」；线程号用来看「挂起恢复后有没有换线程」。
final class LabTrace: @unchecked Sendable {

    private let lock = NSLock()
    private let start = Date()
    private var buffer: [String] = []

    /// 当前线程的编号（和日志里的 T 号一致）
    static var threadID: UInt64 {
        var tid: UInt64 = 0
        pthread_threadid_np(nil, &tid)
        return tid
    }

    /// 距 Lab 开始经过的毫秒数
    var elapsedMS: Int {
        Int(Date().timeIntervalSince(start) * 1000)
    }

    func log(_ message: String) {
        let line = String(format: "%5dms  T%-4llu %@", elapsedMS, Self.threadID, message)
        lock.lock()
        buffer.append(line)
        lock.unlock()
        print(line)
    }

    func section(_ title: String) {
        log("──────── \(title)")
    }

    /// 跑完后取全部输出给界面用
    var lines: [String] {
        lock.lock()
        defer { lock.unlock() }
        return buffer
    }
}
