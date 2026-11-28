import SwiftUI

/// UDP 广播联调页：一台设备同时收发，也能两台真机在同一 Wi-Fi 下互发。
///
/// 模拟器能跑（走的是 Mac 的网络栈），不像 BLE 那样必须真机。
/// 单机验证：点「开始」再点「发一条」，广播会被自己收到，日志里一发一收成对出现。
struct UDPDemoView: View {

    /// 收发控制器，页面退出时要停掉接收循环
    @State private var controller = UDPBroadcastController()

    var body: some View {
        VStack(spacing: 0) {
            configCard
                .padding(.horizontal, 16)
                .padding(.top, 12)

            statusCard
                .padding(.horizontal, 16)
                .padding(.top, 12)

            actionBar
                .padding(.horizontal, 16)
                .padding(.top, 12)

            logList
                .padding(.top, 12)
        }
        .navigationTitle("UDP 广播")
        .navigationBarTitleDisplayMode(.inline)
        .onDisappear {
            // 页面退出必须停：接收循环是后台线程上的死循环，不停会一直占着 socket
            controller.stop()
        }
    }

    // MARK: - 参数

    private var configCard: some View {
        VStack(spacing: 10) {
            HStack {
                Text("广播地址")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .frame(width: 72, alignment: .leading)
                TextField("255.255.255.255", text: Binding(
                    get: { controller.broadcastAddress },
                    set: { controller.broadcastAddress = $0 }
                ))
                .font(.caption.monospaced())
                .textFieldStyle(.roundedBorder)
                .keyboardType(.numbersAndPunctuation)
                .autocorrectionDisabled()
            }

            HStack {
                Text("端口")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .frame(width: 72, alignment: .leading)
                TextField("8899", text: Binding(
                    get: { String(controller.port) },
                    set: { if let value = UInt16($0) { controller.port = value } }
                ))
                .font(.caption.monospaced())
                .textFieldStyle(.roundedBorder)
                .keyboardType(.numberPad)
                Text("箱号")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                TextField("A0231", text: Binding(
                    get: { controller.boxNo },
                    set: { controller.boxNo = $0 }
                ))
                .font(.caption.monospaced())
                .textFieldStyle(.roundedBorder)
            }
        }
        .padding(12)
        .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 12))
    }

    // MARK: - 状态

    private var statusCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Circle()
                    .fill(controller.isReceiving ? Color.green : Color.secondary)
                    .frame(width: 8, height: 8)
                Text(controller.stateText)
                    .font(.subheadline.weight(.medium))
                Spacer()
                Text(controller.localIP)
                    .font(.caption.monospaced())
                    .foregroundStyle(.secondary)
            }
            metricRow("已发送", "\(controller.sentCount) 条")
            metricRow("已接收", "\(controller.receivedCount) 条")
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
            Button(controller.isReceiving ? "停止" : "开始") {
                controller.isReceiving ? controller.stop() : controller.start()
            }
            .buttonStyle(.borderedProminent)
            .frame(maxWidth: .infinity)

            Button("发一条") {
                controller.send()
            }
            .buttonStyle(.bordered)
            .disabled(!controller.isReceiving)
            .frame(maxWidth: .infinity)
        }
        .controlSize(.large)
    }

    // MARK: - 日志

    private var logList: some View {
        ScrollViewReader { proxy in
            List {
                Section {
                    ForEach(controller.logs) { entry in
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
                    Text("两台真机连同一 Wi-Fi、填同一端口即可互发。跨网段时把广播地址改成子网定向广播（如 192.168.1.255）；iOS 14+ 首次会弹本地网络权限。")
                }
            }
            .listStyle(.plain)
            .onChange(of: controller.logs.count) { _, _ in
                guard let last = controller.logs.last else { return }
                withAnimation { proxy.scrollTo(last.id, anchor: .bottom) }
            }
        }
    }

    private func color(for kind: UDPLogEntry.Kind) -> Color {
        switch kind {
        case .info: return .primary
        case .success: return .green
        case .warning: return .orange
        case .error: return .red
        }
    }
}

#Preview {
    NavigationStack {
        UDPDemoView()
    }
}
