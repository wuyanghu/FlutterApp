import SwiftUI
import UIKit

/// GIF 逐帧内存对照页。
///
/// GIF 本质是「一串带延时的位图帧」，播放就是定时器逐帧替换 layer.contents。
/// 这里不用外部 GIF 素材，直接用 UIGraphicsImageRenderer 画出 N 帧——这正是
/// GIF 解码后的真实形态。两种策略的差别只在「同时留几帧」：
///
/// 1. 全解码（等价于 UIImageView.animationImages）：一次性解出全部帧并常驻；
/// 2. 按需解码（等价于 YYImage）：只留当前帧附近几帧，滑出窗口立即释放。
///
/// 每帧解码后是未压缩位图，占 `宽×高×4` 字节（RGBA），跟 GIF 文件压得多小无关。
/// 内存口径复用 ThumbnailMemorySampler 的 `phys_footprint`——Jetsam 判定的就是它。
struct GIFMemoryDemoView: View {

    /// 当前解码策略：全解码常驻 / 按需窗口。
    @State private var strategy: GIFMemoryStrategy = .allFrames
    /// 总帧数，内存账里的「帧数」因子。
    @State private var frameCount = 40
    /// 每帧边长（px），内存账里的「宽×高」。
    @State private var side: CGFloat = 300

    /// 全解码：一个数组持有全部帧。
    @State private var allFrames: [UIImage] = []
    /// 按需：字典只留窗口内的帧，键是帧号；移除即释放位图。
    @State private var windowFrames: [Int: UIImage] = [:]

    /// 当前播到第几帧（帧号）。
    @State private var current = 0
    /// 播放开关，驱动定时器推进。
    @State private var playing = false
    /// 实测 phys_footprint 峰值增量（MB）。
    @State private var measuredIncreaseMB: Double = 0
    /// 测量中，防重复点击。
    @State private var measuring = false
    /// 用 @State 持有，SwiftUI 只创建一次；写成 stored let 会随 View 重建而重复连接。
    @State private var timer = Timer.publish(every: 0.12, on: .main, in: .common)
        .autoconnect()

    /// 按需解码的缓存窗口：当前帧 ± 1，共 3 帧。
    private let window = 1

    private var residentCount: Int {
        strategy == .allFrames ? allFrames.count : windowFrames.count
    }

    private var currentImage: UIImage? {
        if strategy == .allFrames {
            return allFrames.indices.contains(current) ? allFrames[current] : nil
        }
        return windowFrames[current]
    }

    var body: some View {
        List {
            Section {
                Text("GIF = 一串带延时的位图帧，定时器逐帧替换 layer.contents。解码后每帧占「宽×高×4」字节且常驻，跟文件压得多小无关——这就是它吃内存的原因。")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }

            Section("解码策略") {
                Picker("策略", selection: $strategy) {
                    Text("全解码常驻").tag(GIFMemoryStrategy.allFrames)
                    Text("按需解码（窗口 3 帧）").tag(GIFMemoryStrategy.onDemand)
                }
                .pickerStyle(.segmented)
                .onChange(of: strategy) { _, _ in reset() }

                Stepper("帧数 \(frameCount)", value: $frameCount, in: 10...100, step: 10)
                    .onChange(of: frameCount) { _, _ in reset() }
                Stepper("边长 \(Int(side)) px", value: $side, in: 100...600, step: 100)
                    .onChange(of: side) { _, _ in reset() }
            }

            Section("内存对账") {
                Button {
                    measure()
                } label: {
                    Label(measuring ? "测量中…" : "生成并测量 phys_footprint",
                          systemImage: "gauge.with.dots.needle.bottom.50percent")
                }
                .disabled(measuring)

                HStack {
                    Text("实际峰值增量")
                    Spacer()
                    Text(String(format: "%.2f MB", measuredIncreaseMB))
                        .font(.system(.body, design: .monospaced))
                        .foregroundStyle(.blue)
                }
                HStack {
                    Text("理论常驻 = 宽×高×4×帧数")
                    Spacer()
                    Text(theoryText)
                        .font(.system(.caption, design: .monospaced))
                        .foregroundStyle(.secondary)
                }
                Text("模拟器数字与真机有差异，但「全解码随帧数涨 / 按需停在 3 帧」的量级差是真实的。")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }

            Section("逐帧播放") {
                if let frame = currentImage {
                    Image(uiImage: frame)
                        .resizable()
                        .scaledToFit()
                        .frame(height: 180)
                } else {
                    Text("点上面「生成并测量」开始")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                HStack {
                    Button(playing ? "暂停" : "播放") { playing.toggle() }
                    Text("第 \(residentCount == 0 ? 0 : current + 1) / \(frameCount) 帧")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Text(strategy == .allFrames
                     ? "全解码：生成完就是全部帧，播到哪一帧都不释放。"
                     : "按需：只留窗口内 3 帧，移除窗口外的帧会立刻释放位图。")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
        .navigationTitle("GIF 逐帧内存")
        .navigationBarTitleDisplayMode(.inline)
        .onReceive(timer) { _ in
            guard playing, residentCount > 0 else { return }
            advance()
        }
    }

    private var theoryText: String {
        let bytes = Int(side * side * 4) * residentCount
        return String(format: "%.2f MB（%d 帧）", Double(bytes) / 1_000_000, residentCount)
    }

    private func reset() {
        allFrames = []
        windowFrames = [:]
        current = 0
        playing = false
        measuredIncreaseMB = 0
    }

    private func measure() {
        measuring = true
        let count = frameCount
        let px = side
        let mode = strategy

        DispatchQueue.global(qos: .userInitiated).async {
            // 采样器用 1ms 间隔抓 phys_footprint 峰值：解码的大块内存会很快回落，
            // 前后各读一次会漏掉峰值。
            let sampler = ThumbnailMemorySampler()
            sampler.start()
            let result = GIFMemoryBench.makeFrames(count: count, side: px, strategy: mode)
            let peak = sampler.stopPeakIncreaseMB()

            DispatchQueue.main.async {
                self.allFrames = result.all
                self.windowFrames = result.windowed
                self.measuredIncreaseMB = peak
                self.current = 0
                self.measuring = false
            }
        }
    }

    /// 全解码已经在数组里；按需模式播放到新帧时渲染它，并移除滑出窗口的帧。
    private func advance() {
        let next = (current + 1) % frameCount
        if strategy == .onDemand {
            windowFrames[next] = GIFMemoryBench.render(index: next, count: frameCount, side: side)
            let stale = windowFrames.keys.filter { key in
                let diff = abs(key - next)
                return min(diff, frameCount - diff) > window
            }
            for key in stale {
                windowFrames.removeValue(forKey: key)
            }
        }
        current = next
    }
}

private enum GIFMemoryStrategy {
    case allFrames
    case onDemand
}

/// 帧生成细节从 View 里拆出来，内存对账口径集中在一处。
private enum GIFMemoryBench {

    struct Frames {
        var all: [UIImage] = []
        var windowed: [Int: UIImage] = [:]
    }

    /// 全解码一次生成全部帧；按需模拟连续播放，字典里始终不超过 3 帧。
    static func makeFrames(count: Int, side: CGFloat, strategy: GIFMemoryStrategy) -> Frames {
        var out = Frames()
        for i in 0..<count {
            autoreleasepool {
                let img = render(index: i, count: count, side: side)
                if strategy == .allFrames {
                    out.all.append(img)
                } else {
                    out.windowed[i] = img
                    let stale = out.windowed.keys.filter { $0 < i - 1 }
                    for key in stale {
                        out.windowed.removeValue(forKey: key)
                    }
                }
            }
        }
        return out
    }

    /// 画一帧纯色 + 帧号，肉眼能看到确实在逐帧切换。
    static func render(index: Int, count: Int, side: CGFloat) -> UIImage {
        let format = UIGraphicsImageRendererFormat.default()
        format.opaque = true
        format.scale = 1
        let renderer = UIGraphicsImageRenderer(
            size: CGSize(width: side, height: side),
            format: format
        )
        return renderer.image { ctx in
            UIColor(hue: CGFloat(index % count) / CGFloat(count),
                    saturation: 0.55, brightness: 0.92, alpha: 1)
                .setFill()
            ctx.fill(CGRect(x: 0, y: 0, width: side, height: side))
            let text = "\(index)" as NSString
            let attrs: [NSAttributedString.Key: Any] = [
                .font: UIFont.boldSystemFont(ofSize: side / 4),
                .foregroundColor: UIColor.white,
            ]
            let size = text.size(withAttributes: attrs)
            text.draw(at: CGPoint(x: (side - size.width) / 2,
                                  y: (side - size.height) / 2),
                      withAttributes: attrs)
        }
    }
}
