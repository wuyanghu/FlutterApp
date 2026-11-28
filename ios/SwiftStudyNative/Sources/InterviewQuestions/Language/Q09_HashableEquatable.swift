// MARK: - 题目 09：Equatable / Hashable 自定义
//
// 要求：实现 Person，仅用 id 判断相等（同名不同 id 视为不同人；同 id 不同名视为同一人）。
//   这样把 Person 放进 Set / 当 Dictionary 的 key 时，按 id 去重。
//
// 本文件为纯声明（无顶层代码），可直接加入 Xcode app target；批量运行见同目录 run.sh。

struct Person: Hashable {
    let id: Int
    let name: String

    static func == (lhs: Person, rhs: Person) -> Bool { lhs.id == rhs.id }

    func hash(into hasher: inout Hasher) {
        hasher.combine(id)   // 只混 id
    }
}

enum Q09_HashableEquatable {
    static func run() {
        let a = Person(id: 1, name: "张三")
        let b = Person(id: 1, name: "张三丰")   // 同 id 不同名
        let c = Person(id: 2, name: "张三")

        assert(a == b, "❌ 同 id 应相等")
        assert(a != c, "❌ 不同 id 应不等")

        let set: Set<Person> = [a, b, c]
        assert(set.count == 2, "❌ 按 id 去重后应为 2，实际 \(set.count)")

        var dict: [Person: String] = [:]
        dict[a] = "old"
        dict[b] = "new"   // 同 id → 覆盖 a 的槽位，key 数量不变
        assert(dict.count == 1, "❌ 同 id 应视为同一 key，dict 应有 1 个 key，实际 \(dict.count)")
        assert(dict[a] == "new")

        print("Q09 PASS：自定义 Hashable（只混 id）使 Set/Dict 按 id 去重。")
    }
}
