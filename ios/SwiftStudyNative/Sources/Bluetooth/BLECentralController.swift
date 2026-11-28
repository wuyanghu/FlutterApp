import CoreBluetooth
import Foundation
import Observation

/// 主机（central）：扫描、连接、发现服务、订阅通知、收数据。
///
/// 流程严格按 GATT 的顺序走，跳步就会得到「连上了但没数据」：
/// 扫描 → 连接 → 发现服务 → 发现特征 → 订阅（写 CCCD）→ 收 notify。
@Observable
final class BLECentralController: NSObject, CBCentralManagerDelegate, CBPeripheralDelegate {

    private(set) var stateText = "未启动"
    private(set) var isScanning = false
    private(set) var connectedName: String?
    private(set) var notifyEnabled = false
    private(set) var lastRSSI: Int?
    private(set) var maxWriteLength = 0
    private(set) var receivedMessages = 0
    private(set) var receivedBytes = 0
    private(set) var logs: [BLELogEntry] = []

    @ObservationIgnored private var manager: CBCentralManager?
    @ObservationIgnored private var target: CBPeripheral?
    @ObservationIgnored private var rxCharacteristic: CBCharacteristic?
    @ObservationIgnored private var decoder = BLEFrameDecoder()
    @ObservationIgnored private var retryCount = 0
    @ObservationIgnored private var shouldReconnect = false

    /// 断线重连的退避阶梯。固定 1 秒重试会把设备电池耗干，也容易被系统限流。
    private let backoff: [TimeInterval] = [1, 2, 4, 8, 16, 30]

    // MARK: - 生命周期

    func start() {
        guard manager == nil else { return }
        logs.removeAll()
        shouldReconnect = true
        // 启动时给个系统弹窗提示，用户关了蓝牙能立刻看到原因。
        manager = CBCentralManager(
            delegate: self,
            queue: nil,
            options: [CBCentralManagerOptionShowPowerAlertKey: true]
        )
    }

    func stop() {
        shouldReconnect = false
        tickStop()
        if let target, let manager {
            manager.cancelPeripheralConnection(target)
        }
        target = nil
        connectedName = nil
        notifyEnabled = false
        decoder.reset()
        stateText = "已停止"
    }

    private func tickStop() {
        manager?.stopScan()
        isScanning = false
    }

    // MARK: - CBCentralManagerDelegate

    func centralManagerDidUpdateState(_ central: CBCentralManager) {
        switch central.state {
        case .poweredOn:
            stateText = "已就绪"
            startScan()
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

    private func startScan() {
        guard let manager, manager.state == .poweredOn else { return }
        // 一定要带 service UUID。不带过滤器会收到一堆无关设备，
        // 后台扫描更是直接被系统忽略。
        manager.scanForPeripherals(
            withServices: [BLEProtocol.service],
            options: [CBCentralManagerScanOptionAllowDuplicatesKey: false]
        )
        isScanning = true
        log("开始扫描 service \(BLEProtocol.service.uuidString)", kind: .success)
    }

    func centralManager(_ central: CBCentralManager,
                        didDiscover peripheral: CBPeripheral,
                        advertisementData: [String: Any],
                        rssi RSSI: NSNumber) {
        lastRSSI = RSSI.intValue
        // 已经在连或已连上就别重复发起，重复 connect 不会叠加请求。
        guard target == nil else { return }

        let name = peripheral.name ?? (advertisementData[CBAdvertisementDataLocalNameKey] as? String) ?? "未命名"
        log("发现 \(name)，RSSI \(RSSI.intValue) dBm，发起连接")
        target = peripheral
        peripheral.delegate = self
        central.stopScan()
        isScanning = false
        central.connect(peripheral, options: nil)
    }

    func centralManager(_ central: CBCentralManager, didConnect peripheral: CBPeripheral) {
        retryCount = 0
        connectedName = peripheral.name ?? "已连接"
        log("连接成功，开始发现服务", kind: .success)
        peripheral.discoverServices([BLEProtocol.service])
    }

    func centralManager(_ central: CBCentralManager,
                        didFailToConnect peripheral: CBPeripheral,
                        error: Error?) {
        log("连接失败：\(error?.localizedDescription ?? "未知原因")", kind: .error)
        target = nil
        scheduleReconnect()
    }

    func centralManager(_ central: CBCentralManager,
                        didDisconnectPeripheral peripheral: CBPeripheral,
                        error: Error?) {
        connectedName = nil
        notifyEnabled = false
        rxCharacteristic = nil
        decoder.reset()
        // 主动断开（stop() 里调的）不该触发重连，否则用户手动断了又自己连上。
        guard shouldReconnect else {
            log("已主动断开")
            return
        }
        log("连接断开：\(error?.localizedDescription ?? "对端关闭")", kind: .warning)
        scheduleReconnect()
    }

    /// 按阶梯退避重连。重连直接复用拿到的 peripheral 对象，不重新扫描。
    private func scheduleReconnect() {
        guard shouldReconnect, let target, let manager else { return }
        let delay = backoff[min(retryCount, backoff.count - 1)]
        retryCount += 1
        log("\(Int(delay)) 秒后第 \(retryCount) 次重连")
        DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
            guard let self, self.shouldReconnect else { return }
            manager.connect(target, options: nil)
        }
    }

    // MARK: - CBPeripheralDelegate

    func peripheral(_ peripheral: CBPeripheral, didDiscoverServices error: Error?) {
        if let error {
            log("发现服务失败：\(error.localizedDescription)", kind: .error)
            return
        }
        guard let service = peripheral.services?.first(where: { $0.uuid == BLEProtocol.service }) else {
            log("没找到目标服务", kind: .error)
            return
        }
        log("发现服务，继续找特征", kind: .success)
        peripheral.discoverCharacteristics(
            [BLEProtocol.rxCharacteristic, BLEProtocol.txCharacteristic],
            for: service
        )
    }

    func peripheral(_ peripheral: CBPeripheral,
                    didDiscoverCharacteristicsFor service: CBService,
                    error: Error?) {
        if let error {
            log("发现特征失败：\(error.localizedDescription)", kind: .error)
            return
        }
        for characteristic in service.characteristics ?? [] {
            if characteristic.uuid == BLEProtocol.txCharacteristic {
                // 订阅的动作本质是往这个特征的 CCCD 写 1。
                // 不写这一步，设备不会主动推任何数据。
                peripheral.setNotifyValue(true, for: characteristic)
                log("对 TX 特征发起订阅")
            } else if characteristic.uuid == BLEProtocol.rxCharacteristic {
                rxCharacteristic = characteristic
            }
        }
        // 连上之后才拿得到这个值，它决定一次能写多少字节。
        maxWriteLength = peripheral.maximumWriteValueLength(for: .withoutResponse)
        log("单包可写上限 \(maxWriteLength) 字节")
    }

    func peripheral(_ peripheral: CBPeripheral,
                    didUpdateNotificationStateFor characteristic: CBCharacteristic,
                    error: Error?) {
        if let error {
            log("订阅失败：\(error.localizedDescription)", kind: .error)
            return
        }
        notifyEnabled = characteristic.isNotifying
        log(characteristic.isNotifying ? "订阅成功，等设备推数据" : "订阅被取消", kind: .success)
    }

    func peripheral(_ peripheral: CBPeripheral,
                    didUpdateValueFor characteristic: CBCharacteristic,
                    error: Error?) {
        if let error {
            log("收数据出错：\(error.localizedDescription)", kind: .error)
            return
        }
        guard let data = characteristic.value else { return }
        // 一次回调可能是半条消息，也可能是两条粘在一起 —— 全部丢给解码器攒。
        receivedBytes += data.count
        for payload in decoder.feed(data) {
            receivedMessages += 1
            let text = String(data: payload, encoding: .utf8) ?? "\(payload.count) 字节二进制"
            log("收到完整消息 #\(receivedMessages)：\(text)", kind: .success)
        }
    }

    // MARK: - 发送

    /// 给从机发一条指令，用带响应的写（有 ACK，丢了会重传）。
    func sendPing() {
        guard let peripheral = target, let rx = rxCharacteristic else {
            log("还没连上或没找到 RX 特征", kind: .warning)
            return
        }
        let frame = BLEFrame.encode(Data("PING \(Date().timeIntervalSince1970)".utf8))
        peripheral.writeValue(frame, for: rx, type: .withResponse)
        log("发出指令 \(frame.count) 字节（带响应）")
    }

    func peripheral(_ peripheral: CBPeripheral,
                    didWriteValueFor characteristic: CBCharacteristic,
                    error: Error?) {
        if let error {
            log("指令写入失败：\(error.localizedDescription)", kind: .error)
        } else {
            log("从机已确认收到指令", kind: .success)
        }
    }

    // MARK: - 工具

    private func log(_ text: String, kind: BLELogEntry.Kind = .info) {
        logs.append(BLELogEntry(text, kind: kind))
        if logs.count > 200 { logs.removeFirst(logs.count - 200) }
    }
}
