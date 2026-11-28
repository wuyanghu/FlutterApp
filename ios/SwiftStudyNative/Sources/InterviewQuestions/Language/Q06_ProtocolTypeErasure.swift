// MARK: - 题目 06：协议 + associatedtype 的类型擦除（Type Erasure）
//
// 给定带关联类型的协议：
//   protocol Storage { associatedtype Item; var count: Int { get }; func item(at: Int) -> Item }
// 问题：因为有关联类型，无法直接写成 `let s: Storage`（擦除前不行）。
//
// 要求：实现一个 AnyStorage<Item> 把关联类型“擦除”掉，使任意具体 Storage 都能
//   用统一的 `AnyStorage<Int>` / `AnyStorage<String>` 来持有。
//
// 本文件为纯声明（无顶层代码），可直接加入 Xcode app target；批量运行见同目录 run.sh。

protocol Storage {
    associatedtype Item
    var count: Int { get }
    func item(at index: Int) -> Item
}

// 具体实现：数组容器
struct ArrayStorage<Element>: Storage {
    private let data: [Element]
    init(_ data: [Element]) { self.data = data }
    var count: Int { data.count }
    func item(at index: Int) -> Element { data[index] }
}

// 类型擦除盒子
final class AnyStorage<Item>: Storage {
    private let _count: () -> Int
    private let _item: (Int) -> Item

    init<S: Storage>(_ base: S) where S.Item == Item {
        _count = { base.count }
        _item = { base.item(at: $0) }
    }

    var count: Int { _count() }
    func item(at index: Int) -> Item { _item(index) }
}

enum Q06_ProtocolTypeErasure {
    static func run() {
        let ints: AnyStorage<Int> = AnyStorage(ArrayStorage([10, 20, 30]))
        assert(ints.count == 3)
        assert(ints.item(at: 1) == 20)

        let strs: AnyStorage<String> = AnyStorage(ArrayStorage(["a", "b"]))
        assert(strs.item(at: 0) == "a")

        print("Q06 PASS：AnyStorage 擦除了关联类型，可统一持有 Int/String 容器。")
    }
}
