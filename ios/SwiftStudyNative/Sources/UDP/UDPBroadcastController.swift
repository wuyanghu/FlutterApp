import Darwin
import Foundation
import Observation

/// UDP 广播收发：一台设备同时当主机（发）和从机（收），单机就能把链路跑通。
///
/// 和旁边 Bluetooth/ 那套做同一件事：把「箱号 + IP + Port」喊出去，对方据此建 TCP 连接。
/// 这里用 BSD socket 直接发，报文是完整 JSON，不用算 31B、不用压 UInt32。
@Observable
final class UDPBroadcastController {

    /// 监听端口，两台真机要填同一个
    var port: UInt16 = 8899

    /// 广播目标地址；默认受限广播，跨网段时改填子网定向广播
    var broadcastAddress = "255.255.255.255"

    /// 箱号，模拟现场扫码配对拿到的身份
    var boxNo = "A0231"

    /// 本机 Wi-Fi 的 IPv4，回填进报文的 ip 字段
    private(set) var localIP = "—"

    /// 是否正在接收
    private(set) var isReceiving = false

    /// 状态文案
    private(set) var stateText = "未启动"

    /// 已发送条数
    private(set) var sentCount = 0

    /// 已接收条数
    private(set) var receivedCount = 0

    /// 收发日志，最新的在最后
    private(set) var logs: [UDPLogEntry] = []

    /// socket 描述符，-1 表示没开
    @ObservationIgnored private var fd: Int32 = -1

    /// 接收循环所在的队列，不能占主线程
    @ObservationIgnored private let receiveQueue = DispatchQueue(label: "udp.broadcast.receive")

    /// 接收循环的运行标志；stop 时置 false 让循环退出
    @ObservationIgnored private var running = false

    /// 广播序号
    @ObservationIgnored private var sequence = 0

    // MARK: - 启停

    func start() {
        guard fd < 0 else { return }
        logs.removeAll()
        localIP = UDPHost.currentIPv4() ?? "取不到，检查 Wi-Fi"

        let descriptor = socket(AF_INET, SOCK_DGRAM, IPPROTO_UDP)
        guard descriptor >= 0 else {
            record("socket() 失败：\(Self.errnoText())", kind: .error)
            stateText = "创建 socket 失败"
            return
        }
        fd = descriptor

        var yes: Int32 = 1
        // 不打开 SO_BROADCAST，往广播地址 sendto 会被内核直接拒绝（EACCES）
        setsockopt(fd, SOL_SOCKET, SO_BROADCAST, &yes, socklen_t(MemoryLayout<Int32>.size))
        // 反复启停时端口能立刻重新绑上，不必等 TIME_WAIT
        setsockopt(fd, SOL_SOCKET, SO_REUSEADDR, &yes, socklen_t(MemoryLayout<Int32>.size))

        // 1 秒接收超时：stop 时即使 shutdown 没唤醒 recvfrom，循环也能自己退出
        var timeout = timeval(tv_sec: 1, tv_usec: 0)
        setsockopt(fd, SOL_SOCKET, SO_RCVTIMEO, &timeout, socklen_t(MemoryLayout<timeval>.size))

        var addr = Self.makeSockaddrAny(port: port)
        let bindResult = withUnsafePointer(to: &addr) { pointer in
            pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) { sa in
                bind(fd, sa, socklen_t(MemoryLayout<sockaddr_in>.size))
            }
        }
        guard bindResult == 0 else {
            record("bind(:\(port)) 失败：\(Self.errnoText())", kind: .error)
            stateText = "端口绑定失败"
            close(fd)
            fd = -1
            return
        }

        running = true
        isReceiving = true
        stateText = "监听 :\(port)"
        record("开始监听 0.0.0.0:\(port)，本机 \(localIP)", kind: .success)
        record("提示：iOS 14+ 首次访问本地网络会弹权限，Info.plist 需要 NSLocalNetworkUsageDescription")

        receiveQueue.async { [weak self] in
            self?.receiveLoop()
        }
    }

    func stop() {
        guard fd >= 0 else { return }
        running = false
        // shutdown 让阻塞中的 recvfrom 立即返回，不必等满 1 秒超时
        shutdown(fd, SHUT_RD)
        close(fd)
        fd = -1
        isReceiving = false
        stateText = "已停止"
        record("停止接收")
    }

    // MARK: - 发送

    func send() {
        guard fd >= 0 else {
            record("先点「开始」再发", kind: .warning)
            return
        }
        sequence += 1
        let announce = UDPAnnounce(boxNo: boxNo, ip: localIP, port: port, seq: sequence)
        guard let data = try? JSONEncoder().encode(announce) else { return }

        guard var addr = Self.makeSockaddr(ip: broadcastAddress, port: port) else {
            record("广播地址不合法：\(broadcastAddress)", kind: .error)
            return
        }

        let written = data.withUnsafeBytes { raw -> Int in
            guard let base = raw.baseAddress else { return -1 }
            return withUnsafePointer(to: &addr) { pointer in
                pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) { sa in
                    sendto(fd, base, raw.count, 0, sa, socklen_t(MemoryLayout<sockaddr_in>.size))
                }
            }
        }

        if written >= 0 {
            sentCount += 1
            record("→ \(broadcastAddress):\(port)  第 \(sequence) 条  \(data.count) B  [\(boxNo)]", kind: .success)
        } else {
            record("sendto 失败：\(Self.errnoText())", kind: .error)
        }
    }

    // MARK: - 接收循环

    private func receiveLoop() {
        var buffer = [UInt8](repeating: 0, count: 2048)
        while running {
            var from = sockaddr_in()
            var fromLength = socklen_t(MemoryLayout<sockaddr_in>.size)
            let count = buffer.withUnsafeMutableBytes { raw -> Int in
                guard let base = raw.baseAddress else { return -1 }
                return withUnsafeMutablePointer(to: &from) { pointer in
                    pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) { sa in
                        recvfrom(fd, base, raw.count, 0, sa, &fromLength)
                    }
                }
            }
            guard count > 0 else { continue }

            let data = Data(bytes: buffer, count: count)
            let source = Self.ipString(from.sin_addr)
            DispatchQueue.main.async { [weak self] in
                self?.handle(data, from: source)
            }
        }
    }

    private func handle(_ data: Data, from source: String) {
        guard let announce = try? JSONDecoder().decode(UDPAnnounce.self, from: data) else {
            record("← \(source)  \(data.count) B，不是本 demo 的报文", kind: .warning)
            return
        }
        receivedCount += 1
        record("← \(source)  第 \(announce.seq) 条  [\(announce.boxNo)]  \(announce.ip):\(announce.port)", kind: .success)
    }

    // MARK: - socket 辅助

    /// 绑所有网卡用，s_addr 保持 0（INADDR_ANY）
    private static func makeSockaddrAny(port: UInt16) -> sockaddr_in {
        var addr = sockaddr_in()
        addr.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
        addr.sin_family = sa_family_t(AF_INET)
        addr.sin_port = port.bigEndian
        addr.sin_addr.s_addr = 0
        return addr
    }

    /// 把点分十进制 IPv4 填进 sockaddr_in；解析失败返回 nil
    private static func makeSockaddr(ip: String, port: UInt16) -> sockaddr_in? {
        var addr = makeSockaddrAny(port: port)
        let ok = ip.withCString { text in
            withUnsafeMutablePointer(to: &addr.sin_addr) { pointer in
                inet_pton(AF_INET, text, UnsafeMutableRawPointer(pointer))
            }
        }
        return ok == 1 ? addr : nil
    }


    private static func ipString(_ addr: in_addr) -> String {
        var copy = addr
        var buffer = [CChar](repeating: 0, count: Int(INET_ADDRSTRLEN))
        return withUnsafeMutablePointer(to: &copy) { pointer in
            buffer.withUnsafeMutableBufferPointer { raw -> String in
                guard let base = raw.baseAddress,
                      inet_ntop(AF_INET, UnsafeRawPointer(pointer), UnsafeMutableRawPointer(base),
                                socklen_t(INET_ADDRSTRLEN)) != nil else { return "?" }
                return String(cString: base)
            }
        }
    }

    private static func errnoText() -> String {
        String(cString: strerror(errno))
    }

    private func record(_ text: String, kind: UDPLogEntry.Kind = .info) {
        logs.append(UDPLogEntry(text, kind: kind))
        // 日志只留最近 200 条，长时间自动广播不会把内存吃满
        if logs.count > 200 { logs.removeFirst(logs.count - 200) }
    }
}
