// MARK: - 题目 16：LFU 缓存（Least Frequently Used）
//
// 题目：实现一个固定容量的 LFU 缓存，要求：
// 1. get(key) / put(key, value) 均为 O(1)
// 2. 容量满时淘汰「访问频次最低」的那一项
// 3. 频次相同时，淘汰该频次里「最久未使用」的那一项（LFU 内部再套一层 LRU）
// 4. get 命中、put 更新已有 key，都要把频次 +1
// 5. 淘汰时能回调拿到被淘汰的 key/value
//
// 考点：
// - 只用一个字典记 freq 不够：淘汰要「找最小 freq」，遍历就是 O(n)。必须额外维护 minFreq。
// - minFreq 的更新有坑：只有「minFreq 那个桶被搬空」时才推进到 +1；
//   新插入 key 时必须重置回 1，否则会从旧的最小频次开始找，直接淘汰错人。
// - 为什么每个 freq 配一个桶（双向链表）：桶内按进入顺序排队，
//   head 就是「同频次里最久没用的」，天然实现第 3 条，不需要额外比较时间戳。
// - 与 Q15 的 LRU 对照：LRU 只看「最近」，LFU 看「频率」。
//   一个访问过一万次、但最近被冷落的热数据，LRU 会把它淘汰，LFU 不会。
//   代价是 LFU 有「历史包袱」——昨天的爆款会一直占着位置，所以工程上要加频次衰减。

import Foundation

/// 固定容量的 LFU 缓存，get / put 均为 O(1)。
final class LFUCache<Key: Hashable, Value> {

    /// 链表节点：比 LRU 多一个 freq，代表它当前属于哪个桶。
    private final class Node {
        let key: Key
        var value: Value
        var freq: Int
        var prev: Node?
        var next: Node?
        init(key: Key, value: Value, freq: Int) {
            self.key = key
            self.value = value
            self.freq = freq
        }
    }

    /// 同一频次的节点组成的双向链表。
    /// head 是最早进入本桶的（优先淘汰），tail 是刚升上来的。
    private final class Bucket {
        var head: Node?
        var tail: Node?
        var isEmpty: Bool { head == nil }

        func append(_ node: Node) {
            node.prev = tail
            node.next = nil
            tail?.next = node
            tail = node
            if head == nil { head = node }
        }

        func remove(_ node: Node) {
            node.prev?.next = node.next
            node.next?.prev = node.prev
            if head === node { head = node.next }
            if tail === node { tail = node.prev }
            node.prev = nil
            node.next = nil
        }
    }

    private let capacity: Int
    private var nodes: [Key: Node] = [:]        // key -> 节点，O(1) 定位
    private var buckets: [Int: Bucket] = [:]    // freq -> 该频次的桶
    private var minFreq = 0                     // 当前最小频次，淘汰时只看这个桶

    /// 淘汰回调：被挤出去时调用。典型用途是缓存图片下载任务时在这里取消请求。
    var onEvict: ((Key, Value) -> Void)?

    init(capacity: Int) {
        self.capacity = max(0, capacity)
    }

    var count: Int { nodes.count }

    /// 当前最小频次（调试/测试用）
    var minFrequency: Int { minFreq }

    // MARK: - 公开接口

    func get(_ key: Key) -> Value? {
        guard let node = nodes[key] else { return nil }
        promote(node)
        return node.value
    }

    func put(_ key: Key, _ value: Value) {
        guard capacity > 0 else { return }

        // 已存在：更新值 + 提频，不涉及淘汰，也不改变 count
        if let node = nodes[key] {
            node.value = value
            promote(node)
            return
        }

        // 满了先淘汰：minFreq 桶的 head（同频次里最久没用的）
        if nodes.count >= capacity {
            evictOne()
        }

        let node = Node(key: key, value: value, freq: 1)
        nodes[key] = node
        bucket(of: 1).append(node)
        // 新节点的频次一定是 1，所以最小频次必须重置——
        // 不重置的话，下一次 put 会从旧的 minFreq 桶里淘汰，可能桶根本不存在。
        minFreq = 1
    }

    @discardableResult
    func remove(_ key: Key) -> Bool {
        guard let node = nodes[key] else { return false }
        detach(node)
        nodes.removeValue(forKey: key)
        return true
    }

    func contains(_ key: Key) -> Bool { nodes[key] != nil }

    /// 调试/测试用：按频次升序、桶内按「旧 → 新」列出 (key, freq)
    var snapshot: [(key: Key, freq: Int)] {
        var result: [(key: Key, freq: Int)] = []
        for freq in buckets.keys.sorted() {
            var cursor = buckets[freq]?.head
            while let node = cursor {
                result.append((node.key, freq))
                cursor = node.next
            }
        }
        return result
    }

    // MARK: - 内部

    private func bucket(of freq: Int) -> Bucket {
        if let existing = buckets[freq] { return existing }
        let created = Bucket()
        buckets[freq] = created
        return created
    }

    /// 频次 +1：从旧桶摘下，挂到 freq + 1 桶的尾部
    private func promote(_ node: Node) {
        let oldFreq = node.freq
        guard let oldBucket = buckets[oldFreq] else { return }
        oldBucket.remove(node)
        if oldBucket.isEmpty {
            buckets.removeValue(forKey: oldFreq)
            // 只有被搬空的正好是「当前最小频次桶」，最小频次才推进。
            // 否则下一个更小的桶仍然有节点，minFreq 不能动。
            if minFreq == oldFreq { minFreq = oldFreq + 1 }
        }
        node.freq = oldFreq + 1
        bucket(of: node.freq).append(node)
    }

    /// 从最小频次桶淘汰最旧的一个
    private func evictOne() {
        syncMinFreq()
        guard let victimBucket = buckets[minFreq], let victim = victimBucket.head else { return }
        victimBucket.remove(victim)
        if victimBucket.isEmpty { buckets.removeValue(forKey: minFreq) }
        nodes.removeValue(forKey: victim.key)
        onEvict?(victim.key, victim.value)
    }

    /// remove 之后 minFreq 可能指向一个已被删掉的空桶，这里兜一次底
    private func syncMinFreq() {
        if buckets[minFreq]?.isEmpty ?? true {
            minFreq = buckets.keys.min() ?? 0
        }
    }

    private func detach(_ node: Node) {
        let freq = node.freq
        guard let b = buckets[freq] else { return }
        b.remove(node)
        if b.isEmpty {
            buckets.removeValue(forKey: freq)
            if minFreq == freq { minFreq = freq + 1 }
        }
    }
}

// MARK: - 对照组：O(n) 的朴素实现
//
// 面试说「必须 O(1)」时，用来说明差距：这版每次淘汰都要全表扫一遍找最小频次，
// 频次相同时还要比时间戳，所以淘汰是 O(n)。

final class NaiveLFUCache<Key: Hashable, Value> {
    private struct Entry {
        var value: Value
        var freq: Int
        var lastUsed: Int
    }

    private var storage: [Key: Entry] = [:]
    private let capacity: Int
    private var clock = 0

    init(capacity: Int) { self.capacity = max(0, capacity) }

    func get(_ key: Key) -> Value? {
        guard capacity > 0, var entry = storage[key] else { return nil }
        clock += 1
        entry.freq += 1
        entry.lastUsed = clock
        storage[key] = entry
        return entry.value
    }

    func put(_ key: Key, _ value: Value) {
        guard capacity > 0 else { return }
        clock += 1

        if var entry = storage[key] {
            entry.value = value
            entry.freq += 1
            entry.lastUsed = clock
            storage[key] = entry
            return
        }

        if storage.count >= capacity {
            let victim = storage.min(by: { a, b in
                if a.value.freq != b.value.freq { return a.value.freq < b.value.freq }
                return a.value.lastUsed < b.value.lastUsed
            })?.key
            if let victim { storage.removeValue(forKey: victim) }
        }

        storage[key] = Entry(value: value, freq: 1, lastUsed: clock)
    }
}

enum Q16_LFUCache {
    static func run() {
        // ① 基本提频：频次升序排列
        let cache = LFUCache<String, Int>(capacity: 2)
        cache.put("a", 1)
        cache.put("b", 2)
        _ = cache.get("a")            // a.freq = 2
        _ = cache.get("a")            // a.freq = 3
        assert(cache.snapshot.map(\.key) == ["b", "a"],
               "❌ 应按频次升序，实际 \(cache.snapshot)")

        // ② 容量满 → 淘汰最低频的 b
        var evicted: [String] = []
        cache.onEvict = { key, _ in evicted.append(key) }
        cache.put("c", 3)
        assert(evicted == ["b"], "❌ 应淘汰最低频的 b，实际 \(evicted)")
        assert(cache.contains("a") && cache.contains("c") && !cache.contains("b"))
        assert(cache.count == 2, "❌ 容量应恒定 ≤ 2")

        // ③ 同频次 → 淘汰桶内最早进入的那个（LFU 内部再按 LRU）
        let same = LFUCache<String, Int>(capacity: 2)
        same.put("x", 1)              // x 先进 freq1 桶
        same.put("y", 2)              // y 后进，同在 freq1 桶
        var sameEvicted: [String] = []
        same.onEvict = { key, _ in sameEvicted.append(key) }
        same.put("z", 3)
        assert(sameEvicted == ["x"],
               "❌ 同频次应淘汰更早进入的 x，实际 \(sameEvicted)")

        // ④ LFU 与 LRU 的分水岭：高频数据不该被「刚访问一次的」挤掉
        let hot = LFUCache<String, Int>(capacity: 2)
        hot.put("热门", 1)
        hot.put("冷门", 2)
        for _ in 0..<10 { _ = hot.get("热门") }   // 热门 freq = 11
        _ = hot.get("冷门")                        // 冷门刚被访问过，但 freq 只有 2
        var hotEvicted: [String] = []
        hot.onEvict = { key, _ in hotEvicted.append(key) }
        hot.put("新来的", 3)
        assert(hotEvicted == ["冷门"],
               "❌ LFU 应淘汰频次最低的冷门，实际 \(hotEvicted)")
        assert(hot.get("热门") == 1, "❌ 访问过 10 次的热门数据必须活下来（这行换成 LRU 就会被淘汰）")

        // ⑤ 更新已有 key：提频、不增容、不触发淘汰
        let update = LFUCache<String, Int>(capacity: 2)
        update.put("k", 1)
        update.put("j", 2)
        var updateEvicted: [String] = []
        update.onEvict = { key, _ in updateEvicted.append(key) }
        update.put("k", 9)
        assert(update.get("k") == 9)
        assert(update.count == 2, "❌ 更新不应增加元素个数")
        assert(updateEvicted.isEmpty, "❌ 更新已有 key 不该触发淘汰")

        // ⑥ minFreq 只在桶搬空时才推进
        let freq = LFUCache<String, Int>(capacity: 3)
        freq.put("a", 1)
        freq.put("b", 2)              // a、b 都在 freq1 桶
        _ = freq.get("a")             // a→2；freq1 桶还有 b，minFreq 必须仍是 1
        assert(freq.minFrequency == 1, "❌ 桶没搬空，minFreq 不该推进，实际 \(freq.minFrequency)")
        _ = freq.get("b")             // b→2；freq1 桶空了，minFreq 推进到 2
        assert(freq.minFrequency == 2, "❌ 桶搬空后 minFreq 应为 2，实际 \(freq.minFrequency)")
        assert(freq.snapshot.allSatisfy { $0.freq == 2 }, "❌ 不应残留 freq1 的节点")

        // ⑦ 容量 1 边界：每次写入都淘汰上一个
        let tiny = LFUCache<String, Int>(capacity: 1)
        tiny.put("x", 1)
        var tinyEvicted: [String] = []
        tiny.onEvict = { key, _ in tinyEvicted.append(key) }
        tiny.put("y", 2)
        assert(tinyEvicted == ["x"], "❌ 容量 1 应淘汰 x")
        assert(tiny.get("x") == nil && tiny.get("y") == 2)

        // ⑧ 容量 0：全部拒写，不崩
        let zero = LFUCache<String, Int>(capacity: 0)
        zero.put("a", 1)
        assert(zero.count == 0 && zero.get("a") == nil, "❌ 容量 0 应拒写")

        // ⑨ 主动删除
        assert(update.remove("k"))
        assert(!update.remove("k"), "❌ 重复删除应返回 false")

        // ⑩ 与 O(n) 朴素版逐操作对照，两版结果必须一致
        let fast = LFUCache<Int, String>(capacity: 3)
        let slow = NaiveLFUCache<Int, String>(capacity: 3)
        let ops: [(Int, String?)] = [
            (1, "a"), (2, "b"), (3, "c"),
            (1, nil), (1, nil), (2, nil),   // 读：1→freq3，2→freq2
            (4, "d"),                        // 应淘汰 freq1 的 3
            (3, nil),                        // 已淘汰，读不到
            (5, "e"),                        // 应淘汰 freq1 的 4
            (4, nil),                        // 已淘汰，读不到
        ]
        for (key, value) in ops {
            if let value {
                fast.put(key, value)
                slow.put(key, value)
            } else {
                assert(fast.get(key) == slow.get(key),
                       "❌ 两版 get(\(key)) 结果不一致")
            }
        }
        for key in [1, 2, 3, 4, 5] {
            assert(fast.get(key) == slow.get(key), "❌ 两版最终状态不一致：key \(key)")
        }

        print("Q16 PASS：LFU 桶 + minFreq 实现 O(1)；同频次淘汰桶内最旧、高频不被新数据挤掉、minFreq 推进、边界与 O(n) 对照均正确。")
    }
}
