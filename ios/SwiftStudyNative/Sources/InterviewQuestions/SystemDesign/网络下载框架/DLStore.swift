// MARK: - 存储层：任务表落盘 + 启动恢复
//
// 解决的问题：进程被杀之后，「下到哪儿了」不能只活在内存里。
// 落盘的是任务元数据（几十条），文件本身的字节在 .part 里，不进这个文件。
//
// 为什么用 JSON 而不是 SQLite：任务量级是几十条，整体重写一次几毫秒；
// 涨到几千条再换 SQLite（单行 update，不必全量重写）。换的时候只写一个新的
// DLStoring 实现，调度层和 DLManager 一行不动。

import Foundation

/// 一条任务的持久化快照：恢复时需要的全部信息，不多存一个字段。
struct DLRecord: Codable {
    var id: String                // 主键，同一个 id 反复 save 只留最新一条
    var url: String               // URL 本身不是 Codable，存 absoluteString
    var destinationPath: String   // 正式文件路径；.part 由它加后缀推出来，不单独存
    var downloadedBytes: Int64    // 上次写库时下到哪，恢复时还要和磁盘核对
    var totalBytes: Int64         // 服务端给的总长，0 表示没拿到 Content-Length
    var state: String             // DLState.rawValue
    var priority: Int             // DLPriority.rawValue
    var etag: String?             // 续传要带上，变了就不能拼
    var retryCount: Int           // 跨启动保留，否则每次重启都白送一次重试额度

    init(_ task: DLTask) {
        id = task.id
        url = task.url.absoluteString
        destinationPath = task.destinationURL.path
        downloadedBytes = task.downloadedBytes
        totalBytes = task.totalBytes
        state = task.state.rawValue
        priority = task.priority.rawValue
        etag = task.etag
        retryCount = task.retryCount
    }
}

protocol DLStoring: AnyObject {
    func loadAll() -> [DLRecord]
    func save(_ task: DLTask)
    func remove(_ id: String)
}

/// 一个 JSON 文件装整张任务表。任务少，全量重写比维护索引更省事。
final class DLFileStore: DLStoring {
    private let fileURL: URL                    // 任务表落在哪个文件
    private let lock = NSLock()                 // 保护 cache 和写文件：delegate 回调是多线程的
    private var cache: [String: DLRecord] = [:] // 内存镜像：读走它，写先改它再整体刷盘

    /// 默认落在 Application Support/DLStore/tasks.json —— 沙盒里可写，也不会被系统当缓存清掉
    static func defaultFileURL() -> URL {
        let base = FileManager.default
            .urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSTemporaryDirectory())
        let dir = base.appendingPathComponent("DLStore", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("tasks.json")
    }

    init(fileURL: URL? = nil) {
        self.fileURL = fileURL ?? Self.defaultFileURL()
        load()
    }

    func loadAll() -> [DLRecord] {
        lock.lock(); defer { lock.unlock() }
        return Array(cache.values)
    }

    func save(_ task: DLTask) {
        lock.lock(); defer { lock.unlock() }
        cache[task.id] = DLRecord(task)
        flushLocked()
    }

    func remove(_ id: String) {
        lock.lock(); defer { lock.unlock() }
        cache[id] = nil
        flushLocked()
    }

    /// `.atomic` 是先写临时文件再 rename —— 掉电时要么旧版本要么新版本，
    /// 不会留下半个 JSON（和 .part → 正式文件是同一个道理）。
    private func flushLocked() {
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        guard let data = try? encoder.encode(Array(cache.values)) else { return }
        try? data.write(to: fileURL, options: .atomic)
    }

    private func load() {
        guard let data = try? Data(contentsOf: fileURL),
              let list = try? JSONDecoder().decode([DLRecord].self, from: data) else { return }
        for record in list { cache[record.id] = record }   // 重复 id 以最后一条为准，不崩
    }
}

// MARK: - 恢复语义：记录写的字节数，未必是磁盘上真有的

enum DLRestore {
    enum PartState {
        case resumable   // .part 在，且不小于记录值 → 接着下
        case restart     // .part 没了 / 比记录短 → 记录不可信，从头下
    }

    /// 用记录重建任务。原状态是 downloading 的那批（杀进程时的在途任务）也一律回到
    /// pending —— 进程都没了，谈不上「正在下」，交给调度层重新排队。
    static func makeTask(_ record: DLRecord) -> (task: DLTask, part: PartState)? {
        guard let url = URL(string: record.url) else { return nil }

        let task = DLTask(id: record.id,
                          url: url,
                          priority: DLPriority(rawValue: record.priority) ?? .normal,
                          destinationURL: URL(fileURLWithPath: record.destinationPath))
        task.etag = record.etag
        task.totalBytes = record.totalBytes
        task.retryCount = record.retryCount

        let part = partState(for: record)
        // 文件被清过就别信记录：从 0 开始，否则 Range 起点跳到文件末尾之外，服务端回 416
        task.downloadedBytes = (part == .resumable) ? record.downloadedBytes : 0
        return (task, part)
    }

    /// 判据是「磁盘上真有这么多字节」，不是「记录里写了这么多字节」
    static func partState(for record: DLRecord) -> PartState {
        let partURL = URL(fileURLWithPath: record.destinationPath).appendingPathExtension("part")
        let size = fileSize(partURL)
        return (size > 0 && size >= record.downloadedBytes) ? .resumable : .restart
    }

    static func fileSize(_ url: URL) -> Int64 {
        guard let attrs = try? FileManager.default.attributesOfItem(atPath: url.path),
              let size = attrs[.size] as? Int64 else { return 0 }
        return size
    }
}
