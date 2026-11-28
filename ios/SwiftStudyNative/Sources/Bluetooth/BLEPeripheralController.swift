import CoreBluetooth
import Foundation
import Observation

/// 从机（peripheral）：广播自己、等主机连上来、往订阅者推数据。
///
/// 两台真机各跑一个角色就能联调；只有一台设备时，用 Mac 上的同款代码当假外设。
@Observable
final class BLEPeripheralController: NSObject, CBPeripheralManagerDelegate {

    private(set) var stateText = "未启动"
    private(set) var isAdvertising = false
    private(set) var subscriberCount = 0

    /// 当前订阅者能收的单包字节上限。发送时按它切，不能按自己想的切。
    private(set) var payloadLimit = 0

    private(set) var sentMessages = 0
    private(set) var sentBytes = 0
    private(set) var logs: [BLELogEntry] = []

    // 回调默认投递到 main（init 时 queue 传 nil），所以下面这些属性只在主线程写，
    // 不需要额外加锁，UI 也能直接读。
    @ObservationIgnored private var manager: CBPeripheralManager?
    @ObservationIgnored private var txCharacteristic: CBMutableCharacteristic?
    @ObservationIgnored private var ticker: Timer?
    @ObservationIgnored private var messageIndex = 0

    // MARK: - 生命周期

    func start() {
        guard manager == nil else { return }
        logs.removeAll()
        // queue 传 nil = 用主队列。换成后台队列的话，下面每一处改 UI 状态都得手动切回 main。
        manager = CBPeripheralManager(delegate: self, queue: nil)
    }

    func stop() {
        ticker?.invalidate()
        ticker = nil
        manager?.stopAdvertising()
        manager?.removeAllServices()
        manager = nil
        isAdvertising = false
        subscriberCount = 0
        stateText = "已停止"
    }

    // MARK: - CBPeripheralManagerDelegate

    func peripheralManagerDidUpdateState(_ peripheral: CBPeripheralManager) {
        switch peripheral.state {
        case .poweredOn:
            stateText = "已就绪"
            log("蓝牙已就绪，开始注册服务", kind: .success)
            publishService()
        case .poweredOff:
            stateText = "蓝牙未开启"
            log("蓝牙关着，去设置里打开", kind: .error)
        case .unauthorized:
            stateText = "没有蓝牙权限"
            log("没有蓝牙权限，检查 Info.plist 的 NSBluetoothAlwaysUsageDescription", kind: .error)
        case .unsupported:
            stateText = "设备不支持蓝牙"
            log("当前环境不支持蓝牙 —— iOS 模拟器就是这一种，必须换真机", kind: .error)
        case .resetting:
            stateText = "蓝牙正在重置"
        case .unknown:
            stateText = "状态未知"
        @unknown default:
            stateText = "未知状态"
        }
    }

    /// 建服务：一个可写的 RX（收主机指令）、一个可通知的 TX（往主机推数据）。
    private func publishService() {
        let rx = CBMutableCharacteristic(
            type: BLEProtocol.rxCharacteristic,
            properties: [.write, .writeWithoutResponse],
            value: nil,
            permissions: [.writeable]
        )

        // notify 特征的 value 必须是 nil：数据在 updateValue 时才给，
        // 写死一个初值会让后续更新失效。
        let tx = CBMutableCharacteristic(
            type: BLEProtocol.txCharacteristic,
            properties: [.notify],
            value: nil,
            permissions: [.readable]
        )
        txCharacteristic = tx

        let service = CBMutableService(type: BLEProtocol.service, primary: true)
        service.characteristics = [rx, tx]
        manager?.add(service)
    }

    func peripheralManager(_ peripheral: CBPeripheralManager, didAdd service: CBService, error: Error?) {
        if let error {
            log("注册服务失败：\(error.localizedDescription)", kind: .error)
            return
        }
        // 广播包里带上 service UUID，扫描方才能按 UUID 过滤到我们。
        // 只靠设备名过滤不可靠：名字可能被截断，也可能压根没带。
        manager?.startAdvertising([
            CBAdvertisementDataLocalNameKey: BLEProtocol.localName,
            CBAdvertisementDataServiceUUIDsKey: [BLEProtocol.service],
        ])
        isAdvertising = true
        log("开始广播，名字 \(BLEProtocol.localName)", kind: .success)
    }

    func peripheralManager(_ peripheral: CBPeripheralManager,
                           central: CBCentral,
                           didSubscribeTo characteristic: CBCharacteristic) {
        subscriberCount += 1
        // 这是对方能收的单包上限，不是我们自己算出来的 MTU。
        payloadLimit = central.maximumUpdateValueLength
        log("主机订阅了通知（CCCD 已写 1），单包上限 \(payloadLimit) 字节", kind: .success)
        startTicking()
    }

    func peripheralManager(_ peripheral: CBPeripheralManager,
                           central: CBCentral,
                           didUnsubscribeFrom characteristic: CBCharacteristic) {
        subscriberCount = max(0, subscriberCount - 1)
        log("主机取消了订阅")
        if subscriberCount == 0 {
            ticker?.invalidate()
            ticker = nil
        }
    }

    func peripheralManager(_ peripheral: CBPeripheralManager, didReceiveWrite requests: [CBATTRequest]) {
        for request in requests {
            guard let data = request.value else { continue }
            var decoder = BLEFrameDecoder()
            for payload in decoder.feed(data) {
                let text = String(data: payload, encoding: .utf8) ?? "\(payload.count) 字节二进制"
                log("收到主机指令：\(text)", kind: .success)
            }
            // 带响应的写必须回包，不回主机会一直等到超时。
            manager?.respond(to: request, withResult: .success)
        }
    }

    // MARK: - 发送

    /// 定时推一条，用来观察 MTU 切包和接收端组包。
    private func startTicking() {
        ticker?.invalidate()
        ticker = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
            self?.sendMessage()
        }
    }

    /// 发一条约 400 字节的消息。远超单包上限，所以必须切包 ——
    /// 这正是「一次 write/notify 塞 1KB 必然失败」的可视化版本。
    func sendMessage() {
        guard let manager, let tx = txCharacteristic else { return }
        guard subscriberCount > 0 else {
            log("还没有订阅者，先让主机连上并订阅", kind: .warning)
            return
        }

        messageIndex += 1
        let body = "第 \(messageIndex) 条：" + String(repeating: "0123456789", count: 38)
        let frame = BLEFrame.encode(Data(body.utf8))
        let limit = max(payloadLimit, 20)

        var offset = 0
        var chunks = 0
        while offset < frame.count {
            let end = min(offset + limit, frame.count)
            let chunk = frame.subdata(in: offset..<end)
            let accepted = manager.updateValue(chunk, for: tx, onSubscribedCentrals: nil)
            if !accepted {
                // 返回 false = 发送队列满了，不是错误。真实项目里要等
                // peripheralManagerIsReady(toUpdateSubscribers:) 回调再续发。
                log("发送队列满，本轮剩余 \(frame.count - offset) 字节留到下一轮", kind: .warning)
                break
            }
            offset = end
            chunks += 1
        }

        sentMessages += 1
        sentBytes += offset
        log("发出第 \(messageIndex) 条：共 \(frame.count) 字节，按 \(limit) 切成 \(chunks) 包")
    }

    // MARK: - 工具

    private func log(_ text: String, kind: BLELogEntry.Kind = .info) {
        logs.append(BLELogEntry(text, kind: kind))
        if logs.count > 200 { logs.removeFirst(logs.count - 200) }
    }
}
