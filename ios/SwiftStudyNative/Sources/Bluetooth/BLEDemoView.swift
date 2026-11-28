import SwiftUI

/// BLE 联调页：一台设备当从机广播，另一台当主机接收。
///
/// 模拟器上没有蓝牙（`CBManagerState.unsupported`），必须两台真机。
/// 只有一台设备时，用 Mac 上同样的代码当假外设。
struct BLEDemoView: View {

    private enum Role: String, CaseIterable, Identifiable {
        case peripheral = "从机（广播）"
        case central = "主机（接收）"

        var id: String { rawValue }
    }

    @State private var role: Role = .peripheral
    @State private var running = false

    @State private var peripheral = BLEPeripheralController()
    @State private var central = BLECentralController()

    var body: some View {
        VStack(spacing: 0) {
            Picker("角色", selection: $role) {
                ForEach(Role.allCases) { item in
                    Text(item.rawValue).tag(item)
                }
            }
            .pickerStyle(.segmented)
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .onChange(of: role) { _, _ in
                restart()
            }

            statusCard
                .padding(.horizontal, 16)
                .padding(.top, 12)

            actionBar
                .padding(.horizontal, 16)
                .padding(.top, 12)

            logList
                .padding(.top, 12)
        }
        .navigationTitle("蓝牙 BLE")
        .navigationBarTitleDisplayMode(.inline)
        .onDisappear {
            // 页面退出必须收手：从机不收会一直处在对外广播状态，白耗电。
            stopAll()
        }
    }

    // MARK: - 状态卡

    private var statusCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Circle()
                    .fill(running ? Color.green : Color.secondary)
                    .frame(width: 8, height: 8)
                Text(role == .peripheral ? peripheral.stateText : central.stateText)
                    .font(.subheadline.weight(.medium))
                Spacer()
                Text(role == .peripheral ? "广播中 \(peripheral.subscriberCount)" : (central.connectedName ?? "未连接"))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            if role == .peripheral {
                metricRow("单包上限", peripheral.payloadLimit > 0 ? "\(peripheral.payloadLimit) 字节" : "—")
                metricRow("已发送", "\(peripheral.sentMessages) 条 / \(peripheral.sentBytes) 字节")
            } else {
                metricRow("单包可写", central.maxWriteLength > 0 ? "\(central.maxWriteLength) 字节" : "—")
                metricRow("已接收", "\(central.receivedMessages) 条 / \(central.receivedBytes) 字节")
                metricRow("RSSI", central.lastRSSI.map { "\($0) dBm" } ?? "—")
            }
        }
        .padding(12)
        .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 12))
    }

    private func metricRow(_ title: String, _ value: String) -> some View {
        HStack {
            Text(title)
                .font(.caption)
                .foregroundStyle(.secondary)
            Spacer()
            Text(value)
                .font(.caption.monospacedDigit())
        }
    }

    // MARK: - 操作

    private var actionBar: some View {
        HStack(spacing: 10) {
            Button(running ? "停止" : "开始") {
                running ? stopAll() : startCurrent()
            }
            .buttonStyle(.borderedProminent)
            .frame(maxWidth: .infinity)

            Button(role == .peripheral ? "发一条" : "发指令") {
                if role == .peripheral {
                    peripheral.sendMessage()
                } else {
                    central.sendPing()
                }
            }
            .buttonStyle(.bordered)
            .disabled(!running)
            .frame(maxWidth: .infinity)
        }
        .controlSize(.large)
    }

    // MARK: - 日志

    private var logList: some View {
        ScrollViewReader { proxy in
            List {
                Section {
                    ForEach(currentLogs) { entry in
                        HStack(alignment: .top, spacing: 8) {
                            Text(entry.timeText)
                                .font(.caption2.monospaced())
                                .foregroundStyle(.tertiary)
                            Text(entry.text)
                                .font(.caption)
                                .foregroundStyle(color(for: entry.kind))
                        }
                        .id(entry.id)
                    }
                } header: {
                    Text("日志")
                } footer: {
                    Text("提示：iOS 模拟器没有蓝牙，状态会停在“设备不支持蓝牙”，需要两台真机。")
                }
            }
            .listStyle(.plain)
            .onChange(of: currentLogs.count) { _, _ in
                guard let last = currentLogs.last else { return }
                withAnimation { proxy.scrollTo(last.id, anchor: .bottom) }
            }
        }
    }

    private var currentLogs: [BLELogEntry] {
        role == .peripheral ? peripheral.logs : central.logs
    }

    private func color(for kind: BLELogEntry.Kind) -> Color {
        switch kind {
        case .info: return .primary
        case .success: return .green
        case .warning: return .orange
        case .error: return .red
        }
    }

    // MARK: - 启停

    private func startCurrent() {
        running = true
        if role == .peripheral {
            peripheral.start()
        } else {
            central.start()
        }
    }

    /// 切角色时把两边都停掉，避免从机还在广播、主机还在扫描。
    private func restart() {
        stopAll()
        startCurrent()
    }

    private func stopAll() {
        peripheral.stop()
        central.stop()
        running = false
    }
}

#Preview {
    NavigationStack {
        BLEDemoView()
    }
}
