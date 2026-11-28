import CoreBluetooth
import Foundation

/// 这个 demo 里主从双方约定的 UUID。
enum BLEProtocol {

    /// 16 位 UUID 在代码里直接写四位也能认，但广播时系统会展开成 128 位，
    /// 所以这里统一按 CoreBluetooth 的习惯写短形式。
    static let service = CBUUID(string: "FFF0")

    /// 主机 → 从机：写指令。
    static let rxCharacteristic = CBUUID(string: "FFF1")

    /// 从机 → 主机：notify 推数据。
    static let txCharacteristic = CBUUID(string: "FFF2")

    /// 广播时带的名字。扫描方靠它区分是哪个 App 在广播。
    static let localName = "FlutterApp-BLE"
}

/// 一条日志。带上时间和类别，方便回看时序。
struct BLELogEntry: Identifiable, Hashable {
    enum Kind {
        case info
        case success
        case warning
        case error
    }

    let id = UUID()
    let time: Date
    let text: String
    let kind: Kind

    init(_ text: String, kind: Kind = .info) {
        self.time = Date()
        self.text = text
        self.kind = kind
    }

    var timeText: String {
        Self.formatter.string(from: time)
    }

    private static let formatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "HH:mm:ss.SSS"
        return f
    }()
}

/// 应用层帧格式。
///
/// BLE 保证的是字节流，不是「一次回调 = 一条消息」。所以收发两端都要自己定边界：
/// `[0xA5][长度 2 字节，小端][载荷][校验 1 字节，载荷逐字节异或]`
///
/// 长度字段是为了解决粘包（两条消息挤在一次回调里），缓冲区是为了解决半包
/// （一条消息被拆到两次回调里）。两者都在 `BLEFrameDecoder` 里处理。
enum BLEFrame {
    static let header: UInt8 = 0xA5

    static func encode(_ payload: Data) -> Data {
        let length = UInt16(clamping: payload.count)
        var data = Data([header, UInt8(length & 0xFF), UInt8(length >> 8)])
        data.append(payload)
        data.append(checksum(of: payload))
        return data
    }

    static func checksum(of payload: Data) -> UInt8 {
        payload.reduce(UInt8(0)) { $0 ^ $1 }
    }
}

/// 从字节流里切出完整帧。可以反复喂，内部自己攒缓冲区。
struct BLEFrameDecoder {

    private var buffer = Data()

    /// 喂一段收到的字节，返回这次能解出来的完整载荷（可能是 0 条，也可能多条）。
    mutating func feed(_ data: Data) -> [Data] {
        buffer.append(data)
        var payloads: [Data] = []

        while true {
            // 找帧头。找不到说明这段全是噪声，直接清掉，别让它一直占着缓冲区。
            guard let start = buffer.firstIndex(of: BLEFrame.header) else {
                buffer.removeAll()
                break
            }
            if start > buffer.startIndex {
                buffer.removeSubrange(buffer.startIndex..<start)
            }
            guard buffer.count >= 3 else { break }

            let base = buffer.startIndex
            let length = Int(buffer[base + 1]) | (Int(buffer[base + 2]) << 8)
            let total = 3 + length + 1
            guard buffer.count >= total else { break }

            let payloadStart = base + 3
            let payload = buffer.subdata(in: payloadStart..<(payloadStart + length))
            let checksum = buffer[payloadStart + length]

            if BLEFrame.checksum(of: payload) == checksum {
                payloads.append(payload)
                buffer.removeSubrange(base..<(base + total))
            } else {
                // 校验不过：只丢一个字节重新找帧头，不能整段清空 ——
                // 后面很可能紧跟着一条完好的消息。
                buffer.removeFirst(1)
            }
        }

        return payloads
    }

    mutating func reset() {
        buffer.removeAll()
    }
}
