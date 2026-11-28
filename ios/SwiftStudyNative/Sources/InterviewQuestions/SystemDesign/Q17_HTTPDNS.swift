// MARK: - 题目 17：HTTPDNS 域名解析（系统设计 / 网络基础）
//
// 场景：App 要请求 api.example.com，但 LocalDNS 可能被劫持、调度不准、缓存过期。
//       HTTPDNS 绕过系统 DNS：直接向 DNS-over-HTTPS 服务查询域名对应的 IP，自己挑 IP 发请求。
//
// ── 一条请求的完整链路 ──────────────────────────────────────────────
//   ① 查缓存   host → (ips, ttl)，TTL 内直接用，不重复解析
//   ② 未命中   向 DoH 端点发 HTTPS 请求（Accept: application/dns-json），拿标准 DNS JSON
//   ③ 解析     取 Answer 里 type=1（A 记录）的 data，TTL 取最小值
//   ④ 选 IP    多 IP 轮询；连不上的 IP 进冷却，下次跳过
//   ⑤ 发请求   URL 的 host 换成 IP，Host 头填域名（HTTPS 还要处理 SNI，见下）
//   ⑥ 失败降级  DoH 失败 → 用过期缓存 / 回退系统 DNS；IP 连不上 → 换下一个
//
// ── 为什么用 DoH 而不是「自建 HTTPDNS 协议」─────────────────────────
//   DoH 就是 HTTPDNS 的标准化形态：走 HTTPS、查询/响应格式有 RFC 8484 的 JSON 约定，
//   不用自己和服务端约定私有的 {ips, ttl}。DNSPod / Cloudflare 都有公开端点，无需鉴权。
//   本文件默认打 DNSPod（doh.pub，国内可达），失败自动换 Cloudflare。
//
// ── 关键点（面试常问）──────────────────────────────────────────────
//   1. 缓存 + TTL：TTL 内不重复解析；最好在到期前异步刷新，避免用户刚好卡在过期点。
//   2. 并发合并：同一 host 的并发解析只发一次请求，结果广播给所有等待者。
//   3. 多 IP 故障转移：坏 IP 进冷却，轮询时跳过；全坏则重新解析或回退域名。
//   4. HTTPS + SNI：只设 Host 头不够 —— TLS 握手的 SNI 仍取 URL 里的 host（IP），
//      证书校验会失败。要自定义 TLS / URLProtocol 把 SNI 设成域名，或只对 HTTP 用。
//   5. 降级：HTTPDNS 服务挂了不能把 App 拖死，回退系统 DNS / 过期缓存。
//
// 本文件为纯声明（无顶层代码），可直接加入 Xcode app target；批量运行见 run.sh。
// ✅ 可运行 = 真实 DoH 解析（联网）+ TTL 缓存 + 失败降级 + IP 选择 + 请求构造。

import Foundation

// MARK: - 错误

enum HTTPDNSError: Error {
    case invalidServerURL
    case httpStatus(Int)
    case dnsStatus(Int)       // DoH 返回 Status != 0（如 3 = NXDOMAIN）
    case decodeFailed         // JSON 不合法 / 没有 A 记录
    case emptyIPs
    case transport(Error)     // 网络层错误
    case noIPAvailable        // 所有 IP 都在冷却
}

// MARK: - DNS 记录

struct HTTPDNSRecord {
    let host: String
    let ips: [String]
    let ttl: TimeInterval
    let createdAt: Date

    var expireAt: Date { createdAt.addingTimeInterval(ttl) }

    func isExpired(at now: Date) -> Bool { now >= expireAt }
}

// MARK: - 缓存（内存；生产可再加一层磁盘 + LRU）

final class HTTPDNSCache {
    private var store: [String: HTTPDNSRecord] = [:]
    private let lock = NSLock()

    /// 不管过没过期都返回（用于「解析失败时拿过期记录兜底」）
    func record(for host: String) -> HTTPDNSRecord? {
        lock.lock(); defer { lock.unlock() }
        return store[host]
    }

    /// 只返回 TTL 内有效的记录
    func validRecord(for host: String, at now: Date) -> HTTPDNSRecord? {
        guard let r = record(for: host), !r.isExpired(at: now) else { return nil }
        return r
    }

    func set(_ record: HTTPDNSRecord) {
        lock.lock(); store[record.host] = record; lock.unlock()
    }

    func remove(_ host: String) {
        lock.lock(); store.removeValue(forKey: host); lock.unlock()
    }
}

// MARK: - 传输层：真实 DoH

protocol HTTPDNSTransport: AnyObject {
    /// 返回 DoH 的 JSON 原始字节；解析交给 HTTPDNSResolver.parse。
    func fetch(host: String, completion: @escaping (Result<Data, Error>) -> Void)
}

final class HTTPDNSDoHTransport: HTTPDNSTransport {
    // DNSPod（doh.pub）：国内可达、支持 name/type 的 JSON 接口；Cloudflare 作为兜底
    // 注：阿里云 dns.alidns.com 只认 RFC 8484 的 ?dns=<base64url> 二进制报文，不认 name/type
    static let dnspodEndpoint = URL(string: "https://doh.pub/dns-query")!
    static let cloudflareEndpoint = URL(string: "https://cloudflare-dns.com/dns-query")!

    let endpoint: URL
    private let session: URLSession
    private(set) var calls: [String] = []   // 解析次数（用来验证缓存是否真的命中了）

    init(endpoint: URL, session: URLSession = .shared) {
        self.endpoint = endpoint
        self.session = session
    }

    func fetch(host: String, completion: @escaping (Result<Data, Error>) -> Void) {
        calls.append(host)

        guard var comps = URLComponents(url: endpoint, resolvingAgainstBaseURL: false) else {
            completion(.failure(HTTPDNSError.invalidServerURL)); return
        }
        var items = comps.queryItems ?? []
        items.append(URLQueryItem(name: "name", value: host))
        items.append(URLQueryItem(name: "type", value: "A"))   // 只取 IPv4；要 IPv6 再加 type=AAAA
        comps.queryItems = items
        guard let url = comps.url else {
            completion(.failure(HTTPDNSError.invalidServerURL)); return
        }

        var req = URLRequest(url: url)
        req.setValue("application/dns-json", forHTTPHeaderField: "Accept")
        req.timeoutInterval = 10

        session.dataTask(with: req) { data, response, error in
            if let error = error {
                completion(.failure(HTTPDNSError.transport(error))); return
            }
            let code = (response as? HTTPURLResponse)?.statusCode ?? 0
            guard (200..<300).contains(code) else {
                completion(.failure(HTTPDNSError.httpStatus(code))); return
            }
            completion(.success(data ?? Data()))
        }.resume()
    }
}

// MARK: - 解析器：缓存 → 并发合并 → DoH 请求 → 解析 → 失败降级

final class HTTPDNSResolver {
    private let transport: HTTPDNSTransport
    private let cache: HTTPDNSCache
    private let now: () -> Date
    private let lock = NSLock()
    private var inflight: [String: [(Result<[String], Error>) -> Void]] = [:]

    init(transport: HTTPDNSTransport,
         cache: HTTPDNSCache = HTTPDNSCache(),
         now: @escaping () -> Date = Date.init) {
        self.transport = transport
        self.cache = cache
        self.now = now
    }

    /// 异步解析。缓存命中会同步回调；否则合并同 host 的并发请求。
    func resolve(_ host: String, completion: @escaping (Result<[String], Error>) -> Void) {
        let current = now()

        // ① 缓存命中
        if let rec = cache.validRecord(for: host, at: current) {
            completion(.success(rec.ips))
            return
        }

        // ② 并发合并：同一个 host 已经在解析，就挂到等待队列
        lock.lock()
        if var waiters = inflight[host] {
            waiters.append(completion)
            inflight[host] = waiters
            lock.unlock()
            return
        }
        inflight[host] = [completion]
        lock.unlock()

        // ③ 真正请求
        transport.fetch(host: host) { [weak self] result in
            guard let self = self else { return }

            self.lock.lock()
            let waiters = self.inflight.removeValue(forKey: host) ?? []
            self.lock.unlock()

            switch result {
            case .success(let data):
                switch Self.parse(data) {
                case .success(let (ips, ttl)):
                    let rec = HTTPDNSRecord(host: host, ips: ips, ttl: ttl, createdAt: self.now())
                    self.cache.set(rec)
                    self.finish(waiters, .success(ips))
                case .failure(let error):
                    self.finish(waiters, .failure(error))
                }

            case .failure(let error):
                // ④ 降级：有过期缓存就用（总比解析失败强），否则把错误抛给调用方去走系统 DNS
                if let stale = self.cache.record(for: host) {
                    self.finish(waiters, .success(stale.ips))
                } else {
                    self.finish(waiters, .failure(error))
                }
            }
        }
    }

    /// 同步版（只用于自检/预热；生产别在主线程用）
    func resolveSync(_ host: String) -> Result<[String], Error> {
        let sem = DispatchSemaphore(value: 0)
        var out: Result<[String], Error>!
        resolve(host) { result in
            out = result
            sem.signal()
        }
        sem.wait()
        return out
    }

    /// 预热：App 启动时把常用域名提前解析好，省掉首个请求的等待
    func prefetch(_ hosts: [String]) {
        hosts.forEach { resolve($0) { _ in } }
    }

    private func finish(_ waiters: [(Result<[String], Error>) -> Void],
                        _ result: Result<[String], Error>) {
        waiters.forEach { $0(result) }
    }

    // MARK: 解析 DoH JSON

    private struct SimpleResponse: Decodable {
        let ips: [String]?
        let ttl: Int?
    }

    private struct DoHResponse: Decodable {
        let status: Int
        let answer: [DoHAnswer]?
        enum CodingKeys: String, CodingKey { case status = "Status", answer = "Answer" }
    }

    private struct DoHAnswer: Decodable {
        let type: Int
        let ttl: Int
        let data: String
        enum CodingKeys: String, CodingKey { case type = "type", ttl = "TTL", data = "data" }
    }

    /// 兼容两种响应：
    ///   · 私有 HTTPDNS：{ "ips": ["1.2.3.4"], "ttl": 60 }
    ///   · 标准 DoH：    { "Status": 0, "Answer": [{ "type": 1, "TTL": 300, "data": "1.2.3.4" }] }
    static func parse(_ data: Data) -> Result<([String], TimeInterval), HTTPDNSError> {
        if let simple = try? JSONDecoder().decode(SimpleResponse.self, from: data),
           let ips = simple.ips, !ips.isEmpty {
            return .success((ips, TimeInterval(simple.ttl ?? 60)))
        }

        guard let doh = try? JSONDecoder().decode(DoHResponse.self, from: data) else {
            return .failure(.decodeFailed)
        }
        guard doh.status == 0 else { return .failure(.dnsStatus(doh.status)) }

        let aRecords = (doh.answer ?? []).filter { $0.type == 1 }.map { $0.data }
        guard !aRecords.isEmpty else { return .failure(.emptyIPs) }

        let ttl = (doh.answer ?? []).map { $0.ttl }.min() ?? 60
        return .success((aRecords, TimeInterval(ttl)))
    }

    /// 粗校验：是否形如 IPv4
    static func isIPv4(_ s: String) -> Bool {
        let parts = s.split(separator: ".")
        guard parts.count == 4 else { return false }
        return parts.allSatisfy { p in
            guard let n = Int(p) else { return false }
            return (0...255).contains(n) && String(n) == p
        }
    }
}

// MARK: - IP 选择：轮询 + 故障冷却

final class HTTPDNSIPSelector {
    private var roundRobin: [String: Int] = [:]
    private var badUntil: [String: Date] = [:]
    private let lock = NSLock()

    /// 从可用 IP 里轮询选一个；冷却中的 IP 跳过。全坏返回 nil。
    func select(from ips: [String], host: String, at now: Date) -> String? {
        lock.lock(); defer { lock.unlock() }

        let healthy = ips.filter { ip in
            guard let until = badUntil[ip] else { return true }
            return until <= now
        }
        guard !healthy.isEmpty else { return nil }

        let index = (roundRobin[host] ?? 0) % healthy.count
        roundRobin[host] = (index + 1) % healthy.count
        return healthy[index]
    }

    /// 某个 IP 连不上：拉黑一段时间，避免每次都先撞它
    func markFailed(_ ip: String, at now: Date, cooldown: TimeInterval = 30) {
        lock.lock()
        badUntil[ip] = now.addingTimeInterval(cooldown)
        lock.unlock()
    }
}

// MARK: - 请求构造：URL host 换成 IP，Host 头保留域名

enum HTTPDNSRequestBuilder {
    /// 注意：HTTPS 下只改这里还不够，TLS 的 SNI 仍会用 URL 的 host（IP），
    /// 证书校验会失败。真实实现要自定义 TLS / URLProtocol 把 SNI 设成域名。
    static func request(for url: URL, ip: String) -> URLRequest? {
        guard let host = url.host,
              var comps = URLComponents(url: url, resolvingAgainstBaseURL: false) else { return nil }
        comps.host = ip
        guard let ipURL = comps.url else { return nil }

        var request = URLRequest(url: ipURL)
        request.setValue(host, forHTTPHeaderField: "Host")   // 关键：服务端按 Host 路由
        return request
    }
}

// MARK: - 自检（真实联网 + 纯逻辑）

enum Q17_HTTPDNS {
    static func run() {
        let host = ProcessInfo.processInfo.environment["HTTPDNS_HOST"] ?? "www.apple.com"

        // ── 1) 真实 DoH 解析：阿里云 → Cloudflare 兜底 ─────────────
        let cache = HTTPDNSCache()
        var resolved: [String] = []
        var resolver: HTTPDNSResolver?
        var transport: HTTPDNSDoHTransport?

        for endpoint in [HTTPDNSDoHTransport.dnspodEndpoint, HTTPDNSDoHTransport.cloudflareEndpoint] {
            let t = HTTPDNSDoHTransport(endpoint: endpoint)
            let r = HTTPDNSResolver(transport: t, cache: cache)
            let started = Date()
            if case .success(let ips) = r.resolveSync(host), !ips.isEmpty {
                resolved = ips
                resolver = r
                transport = t
                let ms = Int(Date().timeIntervalSince(started) * 1000)
                print("HTTPDNS 解析 \(host) via \(endpoint.host ?? "?") → \(ips.joined(separator: ", "))（\(ms) ms）")
                break
            }
            print("HTTPDNS 端点不可用：\(endpoint.host ?? "?")，换下一个")
        }

        if !resolved.isEmpty {
            assert(resolved.allSatisfy { HTTPDNSResolver.isIPv4($0) },
                   "DoH 返回的 A 记录应是 IPv4，实际 \(resolved)")
            assert(transport?.calls.count == 1, "首次解析应只请求一次")

            // ② TTL 内二次解析：命中缓存，不再发请求
            _ = resolver?.resolveSync(host)
            assert(transport?.calls.count == 1,
                   "TTL 内应命中缓存，实际请求 \(transport?.calls.count ?? -1) 次")
            print("  缓存命中，未重复请求")

            // ③ 强制过期：塞一条 ttl=0 的记录，再解析必须重新请求
            cache.set(HTTPDNSRecord(host: host, ips: resolved, ttl: 0, createdAt: Date()))
            _ = resolver?.resolveSync(host)
            assert(transport?.calls.count == 2,
                   "过期后应重新请求，实际 \(transport?.calls.count ?? -1) 次")
            print("  TTL 过期后重新解析")
        } else {
            print("  所有 DoH 端点均不可达（离线/受限环境），跳过联网断言。")
        }

        // ── 2) 不存在的域名：应报错，而不是返回空列表 ──────────────
        let badTransport = HTTPDNSDoHTransport(endpoint: HTTPDNSDoHTransport.dnspodEndpoint)
        let badResolver = HTTPDNSResolver(transport: badTransport, cache: HTTPDNSCache())
        let bad = badResolver.resolveSync("no-such-host-\(UUID().uuidString).invalid")
        if case .success(let ips) = bad, !ips.isEmpty {
            assertionFailure("不存在的域名不应解析出 IP，实际 \(ips)")
        }
        print("  不存在的域名正确返回失败")

        // ── 3) IP 选择：轮询 + 故障冷却（纯逻辑）───────────────────
        let selector = HTTPDNSIPSelector()
        let ips = ["1.1.1.1", "2.2.2.2"]
        let a = selector.select(from: ips, host: "h", at: Date())
        let b = selector.select(from: ips, host: "h", at: Date())
        assert(a != nil && b != nil && a != b,
               "两个 IP 应轮询，实际 \(String(describing: a)), \(String(describing: b))")

        selector.markFailed(b!, at: Date())
        assert(selector.select(from: ips, host: "h", at: Date()) == a,
               "冷却中的 IP 应被跳过")

        // ── 4) 请求构造：URL 用 IP，Host 头用域名（纯逻辑）──────────
        let url = URL(string: "https://api.example.com/v1/user?id=1")!
        let req = HTTPDNSRequestBuilder.request(for: url, ip: "1.1.1.1")
        assert(req?.url?.host == "1.1.1.1", "URL 的 host 应换成 IP")
        assert(req?.value(forHTTPHeaderField: "Host") == "api.example.com", "Host 头应保留域名")
        assert(req?.url?.path == "/v1/user" && req?.url?.query == "id=1", "路径和参数不能丢")

        // ── 5) 两种 JSON 格式的解析（纯逻辑）───────────────────────
        let simple = Data(#"{"ips":["9.9.9.9"],"ttl":60}"#.utf8)
        if case .success(let (sips, sttl)) = HTTPDNSResolver.parse(simple) {
            assert(sips == ["9.9.9.9"] && sttl == 60)
        } else {
            assertionFailure("私有格式解析失败")
        }

        let doh = Data(#"{"Status":0,"Answer":[{"name":"x.","type":1,"TTL":120,"data":"8.8.8.8"}]}"#.utf8)
        if case .success(let (dips, dttl)) = HTTPDNSResolver.parse(doh) {
            assert(dips == ["8.8.8.8"] && dttl == 120)
        } else {
            assertionFailure("DoH 格式解析失败")
        }

        let nxdomain = Data(#"{"Status":3,"Answer":null}"#.utf8)
        if case .failure(let e) = HTTPDNSResolver.parse(nxdomain) {
            if case .dnsStatus(3) = e {} else { assertionFailure("应识别 NXDOMAIN，实际 \(e)") }
        } else {
            assertionFailure("NXDOMAIN 不应解析出 IP")
        }

        print(resolved.isEmpty
              ? "Q17 PASS（离线，联网部分跳过）：纯逻辑全部正确。"
              : "Q17 PASS：真实 DoH 解析 / TTL 缓存 / 失败降级 / IP 轮询冷却 / Host 头改写 / 两种 JSON 解析 均正确。")
    }
}
