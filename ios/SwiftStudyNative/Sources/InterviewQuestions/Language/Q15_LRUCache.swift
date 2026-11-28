// MARK: - 题目 15：LRU 缓存（Least Recently Used）
//
// 题目：实现一个固定容量的 LRU 缓存，要求：
// 1. get(key) / put(key, value) 均为 O(1)
// 2. 容量满时淘汰「最久未被使用」的那一项
// 3. get 命中的元素要变成「最近使用」
// 4. 淘汰时能回调拿到被淘汰的 key/value（用于释放资源，如取消图片下载）
//
// 考点：
// - 为什么用**双向链表 + 字典**：链表负责维护「使用顺序」、O(1) 摘除头部；
//   字典负责按 key O(1) 定位节点。缺任一个都做不到 O(1)。
// - 为什么必须是 class 而不是 struct：节点是可变引用类型（要改 prev/next），
//   而 struct 赋值即整份拷贝——拷贝后两个实例共享同一批节点，
//   一边改链表另一边跟着变，等于两个缓存串味。理由同 Q01 的 EventBus 必须 class。
// - 单链表为什么不行：删除「已知节点的下一个」需要前驱，O(n)。

import Foundation

/// 固定容量的 LRU 缓存。
/// 用 class 而非 struct：内部节点是可变引用，struct 拷贝会共享节点导致状态串味（见文件头）。
final class LRUCache<Key: Hashable, Value> {
    /// 链表节点。必须是 class：要原地改 prev/next，struct 每次都值拷贝做不到。
    private final class Node {
        let key: Key
        var value: Value
        var prev: Node?
        var next: Node?
        init(key: Key, value: Value) {
            self.key = key
            self.value = value
        }
    }

    private let capacity: Int
    private var nodes: [Key: Node] = [:]   // key -> 节点，O(1) 定位
    private var head: Node?                // 最近使用（MRU）
    private var tail: Node?                // 最久未使用（LRU，淘汰首选）

    /// 淘汰回调：被挤出去时调用，参数是被淘汰的 key/value。
    /// 典型用途：缓存的是图片下载任务时，在这里取消请求以释放网络/内存。
    var onEvict: ((Key, Value) -> Void)?

    init(capacity: Int) {
        self.capacity = capacity
    }

    // MARK: - 链表基础操作（都是 O(1)）

    /// 把节点从链表中摘出（不销毁节点本身）
    private func unlink(_ node: Node) {
        node.prev?.next = node.next
        node.next?.prev = node.prev
        // 摘的正好是头/尾时，要同步移动 head/tail 指针，
        // 否则 tail 会指向已脱链的节点，淘汰时会删错东西。
        if head === node { head = node.next }
        if tail === node { tail = node.prev }
        node.prev = nil
        node.next = nil
    }

    /// 把节点插到链表最前面（成为最近使用）
    private func linkToFront(_ node: Node) {
        node.prev = nil
        node.next = head
        head?.prev = node
        head = node
        if tail == nil { tail = node }   // 第一个节点同时也是尾部
    }

    // MARK: - 公开接口

    var count: Int { nodes.count }

    /// 写入。已存在则更新值并提升为最近使用；不存在则插入，超容量淘汰 LRU。
    func put(_ key: Key, _ value: Value) {
        if let existing = nodes[key] {
            existing.value = value
            unlink(existing)
            linkToFront(existing)      // 更新也算「用过」，提到最前
            return
        }

        let node = Node(key: key, value: value)
        nodes[key] = node
        linkToFront(node)

        // 超容量：淘汰尾部（最久未使用）
        if nodes.count > capacity, let victim = tail {
            unlink(victim)
            nodes.removeValue(forKey: victim.key)
            onEvict?(victim.key, victim.value)
        }
    }

    /// 读取。命中即提升为最近使用；未命中返回 nil。
    func get(_ key: Key) -> Value? {
        guard let node = nodes[key] else { return nil }
        unlink(node)
        linkToFront(node)
        return node.value
    }

    /// 主动删除某项（返回是否删掉了）
    @discardableResult
    func remove(_ key: Key) -> Bool {
        guard let node = nodes[key] else { return false }
        unlink(node)
        nodes.removeValue(forKey: key)
        return true
    }

    func contains(_ key: Key) -> Bool { nodes[key] != nil }

    /// 从「最近使用」到「最久未使用」的 key 顺序（调试/测试用）
    var keysFromMRUToLRU: [Key] {
        var result: [Key] = []
        var cursor = head
        while let node = cursor {
            result.append(node.key)
            cursor = node.next
        }
        return result
    }
}

// MARK: - 对照组：O(n) 的朴素实现
//
// 面试常问「你怎么保证 O(1)」——答案就是「双向链表 + 字典」。
// 下面这版功能一样，但每次淘汰要遍历找最小时间戳，O(n)，用来说明差距。

final class NaiveLRUCache<Key: Hashable, Value> {
    private var storage: [Key: (value: Value, lastUsed: Int)] = [:]
    private let capacity: Int
    private var clock = 0

    init(capacity: Int) { self.capacity = capacity }

    func put(_ key: Key, _ value: Value) {
        clock += 1
        storage[key] = (value, clock)
        if storage.count > capacity,
           let oldest = storage.min(by: { $0.value.lastUsed < $1.value.lastUsed })?.key {
            storage.removeValue(forKey: oldest)   // O(n) 扫描找最久未用
        }
    }

    func get(_ key: Key) -> Value? {
        guard let entry = storage[key] else { return nil }
        clock += 1
        storage[key] = (entry.value, clock)
        return entry.value
    }
}

enum Q15_LRUCache {
    static func run() {
        // ① 基本读写 + get 提升新鲜度
        let cache = LRUCache<String, Int>(capacity: 3)
        cache.put("a", 1)
        cache.put("b", 2)
        cache.put("c", 3)
        assert(cache.count == 3)
        assert(cache.get("a") == 1)
        // 读 a 之后顺序应为 a, c, b（b 变成最久未用）
        assert(cache.keysFromMRUToLRU == ["a", "c", "b"],
               "❌ 顺序错: \(cache.keysFromMRUToLRU)")

        // ② 容量满 → 淘汰最久未用的 b
        var evicted: [String] = []
        cache.onEvict = { key, _ in evicted.append(key) }
        cache.put("d", 4)
        assert(evicted == ["b"], "❌ 应淘汰 b，实际 \(evicted)")
        assert(!cache.contains("b"))
        assert(cache.contains("a") && cache.contains("c") && cache.contains("d"))
        assert(cache.count == 3, "❌ 容量应恒定 ≤ 3")

        // ③ 更新已有 key 不触发淘汰，且不增加容量
        cache.put("a", 100)
        assert(cache.get("a") == 100)
        assert(cache.count == 3, "❌ 更新不应增加元素个数")
        assert(evicted == ["b"], "❌ 更新已有 key 不该触发淘汰")

        // ④ 重复淘汰直到只剩最近的
        cache.put("e", 5)   // 淘汰 c（此时 LRU 是 c）
        cache.put("f", 6)   // 淘汰 d
        assert(evicted == ["b", "c", "d"], "❌ 实际 \(evicted)")
        assert(cache.keysFromMRUToLRU == ["f", "e", "a"])

        // ⑤ 主动删除
        assert(cache.remove("a"))
        assert(!cache.remove("a"), "❌ 重复删除应返回 false")
        assert(cache.count == 2)

        // ⑥ 未命中返回 nil，不改变顺序
        let before = cache.keysFromMRUToLRU
        assert(cache.get("不存在") == nil)
        assert(cache.keysFromMRUToLRU == before, "❌ 未命中不该动链表")

        // ⑦ 容量为 1：每次写入都淘汰上一个（边界）
        let tiny = LRUCache<String, Int>(capacity: 1)
        tiny.put("x", 1)
        var tinyEvicted: [String] = []
        tiny.onEvict = { k, _ in tinyEvicted.append(k) }
        tiny.put("y", 2)
        assert(tinyEvicted == ["x"], "❌ 容量1 应淘汰 x")
        assert(tiny.get("x") == nil && tiny.get("y") == 2)

        // ⑧ O(n) 对照组：结果必须和 O(1) 版一致
        let fast = LRUCache<Int, String>(capacity: 2)
        let slow = NaiveLRUCache<Int, String>(capacity: 2)
        let ops: [(Int, String?)] = [
            (1, .some("one")), (2, .some("two")), (1, nil),  // 读 1 → 1 最新
            (3, .some("three")),                                // 应淘汰 2
            (2, nil),                                           // 已淘汰，读不到
        ]
        for (k, v) in ops {
            if let v { fast.put(k, v); slow.put(k, v) }
            else { assert(fast.get(k) == slow.get(k), "❌ 两版 get 结果不一致") }
        }
        assert(fast.get(1) == "one" && fast.get(3) == "three")
        assert(fast.get(2) == nil)

        print("Q15 PASS：LRU 双向链表+字典 O(1)；get 提升新鲜度、容量满淘汰最久未用、淘汰回调、边界与 O(n) 对照均正确。")
    }
}
