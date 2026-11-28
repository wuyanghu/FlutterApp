import Darwin
import Foundation

/// 两份 UDP demo 共用的本机地址查询。
enum UDPHost {

    /// 取本机 Wi-Fi（en0）的 IPv4；模拟器上拿到的是 Mac 的地址
    static func currentIPv4() -> String? {
        var list: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&list) == 0, let head = list else { return nil }
        defer { freeifaddrs(list) }

        var cursor = head
        while true {
            let name = String(cString: cursor.pointee.ifa_name)
            if let raw = cursor.pointee.ifa_addr,
               name == "en0",
               raw.pointee.sa_family == sa_family_t(AF_INET) {
                let sin = UnsafeRawPointer(raw).load(as: sockaddr_in.self)
                var address = sin.sin_addr
                var buffer = [CChar](repeating: 0, count: Int(INET_ADDRSTRLEN))
                return withUnsafeMutablePointer(to: &address) { pointer in
                    buffer.withUnsafeMutableBufferPointer { raw -> String in
                        guard let base = raw.baseAddress,
                              inet_ntop(AF_INET, UnsafeRawPointer(pointer), UnsafeMutableRawPointer(base),
                                        socklen_t(INET_ADDRSTRLEN)) != nil else { return "?" }
                        return String(cString: base)
                    }
                }
            }
            guard let next = cursor.pointee.ifa_next else { break }
            cursor = next
        }
        return nil
    }
}

/// 主机喊出去的一条寻址广播：箱号 + 主机地址 + 端口。
struct UDPAnnounce: Codable, Sendable {

    /// 箱号，从机靠它确认是不是自己配的那台主机
    let boxNo: String

    /// 主机在局域网里的 IPv4
    let ip: String

    /// 主机 TCP 服务监听的端口
    let port: UInt16

    /// 第几条广播，日志里能看出有没有丢
    let seq: Int
}

/// 一条收发日志，带时间和类别，方便回看时序。
struct UDPLogEntry: Identifiable, Hashable {

    /// 类别决定日志在列表里的颜色
    enum Kind {
        case info
        case success
        case warning
        case error
    }

    /// 列表用的稳定标识
    let id = UUID()

    /// 记录时间
    let time: Date

    /// 日志内容
    let text: String

    /// 类别
    let kind: Kind

    init(_ text: String, kind: Kind = .info) {
        self.time = Date()
        self.text = text
        self.kind = kind
    }

    /// 显示用的时间串
    var timeText: String {
        Self.formatter.string(from: time)
    }

    /// 复用同一个格式化器，避免每条日志都新建
    private static let formatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "HH:mm:ss.SSS"
        return f
    }()
}
