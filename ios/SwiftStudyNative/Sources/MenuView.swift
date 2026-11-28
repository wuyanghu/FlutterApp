import SwiftUI

struct MenuView: View {
    var body: some View {
        NavigationStack {
            List {
                NavigationLink("设计模式（21）") {
                    DesignPatternMenuView()
                }
                NavigationLink("并发 Lab（6）") {
                    ConcurrencyLabView()
                }
                NavigationLink("Apple 商店") {
                    ProductListView()
                }
                NavigationLink("加密接口 Demo") {
                    EncryptedAPIDemoView()
                }
                NavigationLink("行情列表高刷") {
                    MarketQuoteDemoView()
                }
                NavigationLink("行情列表高刷（UIKit）") {
                    UIKitQuoteDemoView()
                        .navigationTitle("行情高刷（UIKit）")
                        .navigationBarTitleDisplayMode(.inline)
                }
                NavigationLink("事件传递与响应链（UIKit）") {
                    EventChainDemoView()
                        .navigationTitle("事件链实验台")
                        .navigationBarTitleDisplayMode(.inline)
                }
                NavigationLink("生命周期派发验证") {
                    AppearanceProbeDemoView()
                        .navigationBarTitleDisplayMode(.inline)
                }
                NavigationLink("@State vs @StateObject") {
                    StateVsStateObjectDemo()
                }
                NavigationLink("SwiftUI 常用 UI") {
                    UIComponentsDemoView()
                }
                NavigationLink("蓝牙 BLE（广播 / 接收）") {
                    BLEDemoView()
                }
                NavigationLink("UDP 广播（发送 / 接收）") {
                    UDPDemoView()
                }
                NavigationLink("UDP 广播（CocoaAsyncSocket）") {
                    AsyncUDPDemoView()
                        .navigationBarTitleDisplayMode(.inline)
                }
                NavigationLink("图片解码内存对账（缩略图）") {
                    ThumbnailMemoryBenchView()
                        .navigationBarTitleDisplayMode(.inline)
                }
                NavigationLink("GIF 逐帧内存（全解码 vs 按需）") {
                    GIFMemoryDemoView()
                }
                NavigationLink("mutating / nonmutating / inout") {
                    Q18_MutatingInoutView()
                }
                NavigationLink("Sendable 与跨并发域传递") {
                    Q19_SendableView()
                }
            }
            .navigationTitle("Swift 学习")
        }
    }
}

#Preview {
    MenuView()
}
