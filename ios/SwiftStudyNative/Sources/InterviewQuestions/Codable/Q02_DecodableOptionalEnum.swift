// MARK: - 题目 02：可选枚举 + Codable 健壮性
//
// 给定：
//   enum Gender: String, Decodable { case male, female }
//   struct User: Decodable {
//       let name: String
//       let age: Int?
//       let gender: Gender?
//   }
//
// 问题：当 JSON 里 gender 是 "other" / "unknown" 等“不认识的值”时，
//       整个 User 会解码失败（可选项只防“缺键/显式 null”，不防“非法值”）。
//
// 要求：改造后，遇到未知性别值应被兜住，而不是让整条 User 解码抛错。
//       下面给两种正确改法，并演示一个“反例”：直接加 unowned case 是没用的。
//
// 本文件为纯声明（无顶层代码），可直接加入 Xcode app target；批量运行见同目录 run.sh。

import Foundation

// ❌ 反例（常见误解）：直接加一个 case 并不能兜底未知值
//   unowned 是 ARC 关键字，作 case 名虽能编过，但 rawValue 只是字符串 "unowned"，
//   只匹配 JSON 恰好等于 "unowned" 的值；"other" 等真正未知值仍查表失败 → 仍抛错。
//   而且本文件之所以能跑通，靠的是 User.init 里的 `try?`，这个 case 是死代码。
// enum GenderBad: String, Decodable { case male, female, unowned }

// ✅ 改法 A：User 自定义 init + try?，未知值降级为 nil（保留“未知 = 没填”语义）
enum Gender: String, Decodable { case male, female }

struct User: Decodable {
    let name: String
    let age: Int?
    let gender: Gender?

    private enum CodingKeys: String, CodingKey {
        case name, age, gender
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        name = try c.decode(String.self, forKey: .name)
        age = try c.decodeIfPresent(Int.self, forKey: .age)
        // 未知/非法值：try? 吞错 → nil，而不是让整条 User 解码失败
        gender = try? c.decodeIfPresent(Gender.self, forKey: .gender)
    }
}

// ✅ 改法 B：枚举自带兜底 case，未知值 → .unknown（保留原始信息，不静默吞错）
//   光写 `case unknown` 不够（合成 init 仍按 rawValue 查表），必须自己写 init(from:) 兜底。
enum GenderUnknown: String, Decodable {
    case male, female, unknown

    init(from decoder: Decoder) throws {
        let s = try decoder.singleValueContainer().decode(String.self)
        self = GenderUnknown(rawValue: s) ?? .unknown
    }
}

struct Profile: Decodable {
    let name: String
    let gender: GenderUnknown
}

enum Q02_DecodableOptionalEnum {
    static func run() {
        // —— 改法 A：未知值 → nil ——
        let ok = #"{"name":"A","age":20,"gender":"male"}"#.data(using: .utf8)!
        let u1 = try! JSONDecoder().decode(User.self, from: ok)
        assert(u1.gender == .male)

        let unknown = #"{"name":"B","gender":"other"}"#.data(using: .utf8)!
        let u2 = try! JSONDecoder().decode(User.self, from: unknown)
        assert(u2.gender == nil, "❌ 改法A：未知性别应降级为 nil")

        let noGender = #"{"name":"C"}"#.data(using: .utf8)!
        let u3 = try! JSONDecoder().decode(User.self, from: noGender)
        assert(u3.gender == nil)

        // —— 改法 B：未知值 → .unknown（枚举自带兜底）——
        let p1 = try! JSONDecoder().decode(Profile.self, from: ok)
        assert(p1.gender == .male)

        let p2 = try! JSONDecoder().decode(Profile.self, from: unknown)
        assert(p2.gender == .unknown, "❌ 改法B：未知性别应落 .unknown")

        print("Q02 PASS：改法A 未知值→nil；改法B 未知值→.unknown。")
    }
}
