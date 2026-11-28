import SwiftUI
import PhotosUI
import ImageIO
import UniformTypeIdentifiers

/// 缩略图内存对账页：用真实相机原图（3024×4032）验证三件事。
///
/// 1. `UIImage(data:)` 之后内存几乎不涨 —— 它是懒解码，只解析头部；
/// 2. `UIImage(data:)` + 渲染裁切 —— draw 的那一刻解出全尺寸位图，峰值约 `W×H×4`；
/// 3. `CGImageSourceCreateThumbnailAtIndex` —— 不分配全尺寸位图，峰值低一个量级。
///
/// 内存口径用 `task_vm_info.phys_footprint`，Jetsam 判定的就是它（不是 resident_size）。
/// 峰值靠后台每 1 ms 采样取最大值：解码峰值出现在两次读内存之间，前后各读一次抓不到。
///
/// 注意：`UIGraphicsImageRenderer` 画小图时源图会被完整解码，所以第 2 条测的是
/// 「收原图再缩」这条路径的真实代价，而不是「压缩」的代价 —— 压缩不改内存。
struct ThumbnailMemoryBenchView: View {

    @State private var items: [PickedImage] = []
    @State private var results: [ThumbnailMemoryResult] = []
    @State private var running = false
    @State private var showPicker = false

    /// 目标边长（像素）。UI 若是 200pt，@2x 要 400、@3x 要 600。
    private let side: CGFloat = 200

    var body: some View {
        List {
            Section {
                Text("同一张原图走两条路径：先解全图再缩 / 缩略图直出。看「峰值增量」那一列。")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }

            Section("图片") {
                Button {
                    showPicker = true
                } label: {
                    Label("从相册选择（可多选）", systemImage: "photo.on.rectangle")
                }
                ForEach(items) { item in
                    HStack {
                        Text(item.name)
                        Spacer()
                        Text(item.sizeText)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
            }

            Section("测量") {
                Button {
                    run()
                } label: {
                    Label(running ? "测量中…" : "开始测量", systemImage: "gauge.with.dots.needle.bottom.50percent")
                }
                .disabled(items.isEmpty || running)

                if running {
                    ProgressView()
                }
                if !results.isEmpty {
                    Button("清空结果", role: .destructive) {
                        results = []
                    }
                }
            }

            if !results.isEmpty {
                Section("逐张结果") {
                    ForEach(results) { r in
                        resultRow(r)
                    }
                }

                Section("汇总（平均）") {
                    summaryRows
                }

                Section {
                    Text("峰值增量 = 该路径执行期间 phys_footprint 的最大值 − 执行前基线。模拟器数字与真机有差异，但两条路径的量级差是真实的。")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .navigationTitle("缩略图内存对账")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $showPicker) {
            PhotoURLPicker { urls in
                items = urls.enumerated().map { idx, url in
                    PickedImage(url: url, name: "图 \(idx + 1)")
                }
                results = []
            }
        }
    }

    private func resultRow(_ r: ThumbnailMemoryResult) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(r.name).font(.subheadline.weight(.medium))
                Spacer()
                Text(r.pixelText).font(.caption).foregroundStyle(.secondary)
            }
            Text("文件 \(r.fileText)　位图 \(fmt(r.bitmapMB)) MB　缩略图 \(r.thumbPixelText)")
                .font(.caption).foregroundStyle(.secondary)
            Text("懒解码 \(fmt(r.lazyMB))　解全图再缩 \(fmt(r.decodeThenCropMB))　缩略图直出 \(fmt(r.thumbnailMB))  (MB)")
                .font(.caption.monospaced())
            Text("耗时 \(Int(r.decodeThenCropMS)) ms / \(Int(r.thumbnailMS)) ms")
                .font(.caption2).foregroundStyle(.tertiary)
        }
        .padding(.vertical, 2)
    }

    private var summaryRows: some View {
        let a = results.map(\.decodeThenCropMB)
        let b = results.map(\.thumbnailMB)
        let avgA = a.isEmpty ? 0 : a.reduce(0, +) / Double(a.count)
        let avgB = b.isEmpty ? 0 : b.reduce(0, +) / Double(b.count)
        return VStack(alignment: .leading, spacing: 6) {
            Text("解全图再缩：\(fmt(avgA)) MB").font(.subheadline)
            Text("缩略图直出：\(fmt(avgB)) MB").font(.subheadline)
            Text(avgB > 0 ? "相差约 \(fmt(avgA / avgB)) 倍" : "—")
                .font(.headline)
                .foregroundStyle(.blue)
        }
        .padding(.vertical, 2)
    }

    private func run() {
        running = true
        let urls = items.map(\.url)
        let target = side
        print("=== 缩略图内存对账开始，目标边长 \(Int(target)) px ===")
        DispatchQueue.global(qos: .userInitiated).async {
            var out: [ThumbnailMemoryResult] = []
            for url in urls {
                if let r = ThumbnailBench.measure(url: url, side: target) {
                    out.append(r)
                    print(r.consoleLine)
                }
            }
            DispatchQueue.main.async {
                results = out
                running = false
                print("=== 结束 ===")
            }
        }
    }

    private func fmt(_ v: Double) -> String {
        String(format: "%.2f", v)
    }
}

// MARK: - 结果模型

struct ThumbnailMemoryResult: Identifiable {
    let id = UUID()
    let name: String
    let pixelWidth: Int
    let pixelHeight: Int
    let fileBytes: Int
    /// `W×H×4`，解码后的位图大小
    let bitmapMB: Double
    /// `UIImage(data:)` 之后立刻读到的增量，用来验证懒解码
    let lazyMB: Double
    /// 先解全图、再 draw 缩小的峰值增量
    let decodeThenCropMB: Double
    /// 缩略图直出的峰值增量
    let thumbnailMB: Double
    let thumbPixelWidth: Int
    let thumbPixelHeight: Int
    let decodeThenCropMS: Double
    let thumbnailMS: Double

    var pixelText: String { "\(pixelWidth)×\(pixelHeight)" }
    var thumbPixelText: String { "\(thumbPixelWidth)×\(thumbPixelHeight)" }
    var fileText: String {
        let mb = Double(fileBytes) / 1_000_000
        return mb >= 1 ? String(format: "%.1f MB", mb) : String(format: "%d KB", fileBytes / 1024)
    }

    var consoleLine: String {
        String(
            format: "%@ %@ 文件%.2fMB 位图%.1fMB | 懒解码%.1f 全解再缩%.1f 缩略图%.1f | %.0fms / %.0fms",
            name, pixelText,
            Double(fileBytes) / 1_000_000,
            bitmapMB, lazyMB, decodeThenCropMB, thumbnailMB,
            decodeThenCropMS, thumbnailMS
        )
    }
}

struct PickedImage: Identifiable {
    let id = UUID()
    let url: URL
    let name: String

    var sizeText: String {
        let bytes = (try? FileManager.default.attributesOfItem(atPath: url.path)[.size] as? NSNumber)?.intValue ?? 0
        let mb = Double(bytes) / 1_000_000
        return mb >= 1 ? String(format: "%.1f MB", mb) : String(format: "%d KB", bytes / 1024)
    }
}

// MARK: - 内存采样

/// 每 1 ms 读一次 `phys_footprint`，记录相对基线的峰值增量。
///
/// 不用「执行前后各读一次」：解码的大块内存会在 draw 结束后立刻释放，
/// 前后差值可能是 0，只有连续采样才抓得到峰值。
final class ThumbnailMemorySampler {

    static func footprint() -> UInt64 {
        var info = task_vm_info_data_t()
        var count = mach_msg_type_number_t(
            MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<integer_t>.size
        )
        let kr = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &count)
            }
        }
        return kr == KERN_SUCCESS ? UInt64(info.phys_footprint) : 0
    }

    private let lock = NSLock()
    private var baseline: UInt64 = 0
    private var peak: UInt64 = 0
    private var running = false
    private var thread: Thread?

    func start() {
        baseline = Self.footprint()
        lock.lock()
        peak = baseline
        running = true
        lock.unlock()

        let t = Thread { [weak self] in
            guard let self else { return }
            while true {
                self.lock.lock()
                let go = self.running
                self.lock.unlock()
                if !go { break }

                let v = Self.footprint()
                self.lock.lock()
                if v > self.peak { self.peak = v }
                self.lock.unlock()
                usleep(1000)
            }
        }
        t.qualityOfService = .userInteractive
        t.name = "footprint.sampler"
        thread = t
        t.start()
    }

    /// 停止采样，返回相对基线的峰值增量（MB）
    func stopPeakIncreaseMB() -> Double {
        lock.lock()
        running = false
        let p = peak
        let b = baseline
        lock.unlock()
        return Double(p > b ? p - b : 0) / 1_000_000
    }
}

// MARK: - 三条路径

enum ThumbnailBench {

    static func pixelSize(of data: Data) -> (Int, Int) {
        guard let src = CGImageSourceCreateWithData(data as CFData, nil),
              let props = CGImageSourceCopyPropertiesAtIndex(src, 0, nil) as? [CFString: Any],
              let w = props[kCGImagePropertyPixelWidth] as? Int,
              let h = props[kCGImagePropertyPixelHeight] as? Int
        else { return (0, 0) }
        return (w, h)
    }

    /// 路径 A：先解全图，再 draw 进小 context。会分配全尺寸位图。
    static func decodeThenCrop(data: Data, side: CGFloat) -> UIImage? {
        guard let full = UIImage(data: data) else { return nil }
        let format = UIGraphicsImageRendererFormat.default()
        format.scale = 1
        format.opaque = true
        let renderer = UIGraphicsImageRenderer(
            size: CGSize(width: side, height: side),
            format: format
        )
        return renderer.image { _ in
            let w = full.size.width
            let h = full.size.height
            guard w > 0, h > 0 else { return }
            let scale = max(side / w, side / h)
            let dw = w * scale
            let dh = h * scale
            full.draw(in: CGRect(x: (side - dw) / 2, y: (side - dh) / 2, width: dw, height: dh))
        }
    }

    /// 路径 B：从压缩域按目标边长直接出缩略图，不分配全尺寸位图。
    static func thumbnail(data: Data, maxPixel: CGFloat) -> (UIImage, Int, Int)? {
        let opts: [CFString: Any] = [
            kCGImageSourceShouldCache: false,
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixel,
        ]
        guard let src = CGImageSourceCreateWithData(data as CFData, nil),
              let cg = CGImageSourceCreateThumbnailAtIndex(src, 0, opts as CFDictionary)
        else { return nil }
        return (UIImage(cgImage: cg), cg.width, cg.height)
    }

    static func measure(url: URL, side: CGFloat) -> ThumbnailMemoryResult? {
        guard let data = try? Data(contentsOf: url) else { return nil }
        let (pw, ph) = pixelSize(of: data)
        guard pw > 0, ph > 0 else { return nil }
        let bitmapMB = Double(pw * ph * 4) / 1_000_000

        // 0) 懒解码验证：只创建 UIImage，不 draw
        var lazyMB = 0.0
        autoreleasepool {
            let before = ThumbnailMemorySampler.footprint()
            let img = UIImage(data: data)
            let after = ThumbnailMemorySampler.footprint()
            lazyMB = after > before ? Double(after - before) / 1_000_000 : 0
            _ = img?.size
        }

        // 让上一段的临时内存先回落，避免污染下一次基线
        Thread.sleep(forTimeInterval: 0.08)

        // 1) 解全图再缩
        let samplerA = ThumbnailMemorySampler()
        samplerA.start()
        let t0 = CFAbsoluteTimeGetCurrent()
        var imageA: UIImage?
        autoreleasepool {
            imageA = decodeThenCrop(data: data, side: side)
        }
        let msA = (CFAbsoluteTimeGetCurrent() - t0) * 1000
        let peakA = samplerA.stopPeakIncreaseMB()
        _ = imageA?.size
        imageA = nil

        Thread.sleep(forTimeInterval: 0.08)

        // 2) 缩略图直出
        let samplerB = ThumbnailMemorySampler()
        samplerB.start()
        let t1 = CFAbsoluteTimeGetCurrent()
        var thumb: (UIImage, Int, Int)?
        autoreleasepool {
            thumb = thumbnail(data: data, maxPixel: side)
        }
        let msB = (CFAbsoluteTimeGetCurrent() - t1) * 1000
        let peakB = samplerB.stopPeakIncreaseMB()
        let tw = thumb?.1 ?? 0
        let th = thumb?.2 ?? 0
        _ = thumb?.0.size
        thumb = nil

        return ThumbnailMemoryResult(
            name: url.lastPathComponent,
            pixelWidth: pw,
            pixelHeight: ph,
            fileBytes: data.count,
            bitmapMB: bitmapMB,
            lazyMB: lazyMB,
            decodeThenCropMB: peakA,
            thumbnailMB: peakB,
            thumbPixelWidth: tw,
            thumbPixelHeight: th,
            decodeThenCropMS: msA,
            thumbnailMS: msB
        )
    }
}

// MARK: - 相册多选

/// 用 PHPicker 从相册拿原始文件（HEIC 不会被转成 JPEG）。
///
/// `preferredAssetRepresentationMode = .current` 是关键：否则系统可能给一份转码后的副本，
/// 文件体积就不是相机原图那个数了。
struct PhotoURLPicker: UIViewControllerRepresentable {

    let onPick: ([URL]) -> Void

    func makeUIViewController(context: Context) -> PHPickerViewController {
        var config = PHPickerConfiguration()
        config.selectionLimit = 0
        config.filter = .images
        config.preferredAssetRepresentationMode = .current
        let picker = PHPickerViewController(configuration: config)
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ uiViewController: PHPickerViewController, context: Context) {}

    func makeCoordinator() -> Coordinator {
        Coordinator(onPick: onPick)
    }

    final class Coordinator: NSObject, PHPickerViewControllerDelegate {
        private let onPick: ([URL]) -> Void

        init(onPick: @escaping ([URL]) -> Void) {
            self.onPick = onPick
        }

        func picker(_ picker: PHPickerViewController, didFinishPicking results: [PHPickerResult]) {
            picker.dismiss(animated: true)
            guard !results.isEmpty else { return }

            let group = DispatchGroup()
            let lock = NSLock()
            var urls: [URL] = []

            for result in results {
                let provider = result.itemProvider
                guard provider.hasItemConformingToTypeIdentifier(UTType.image.identifier) else { continue }
                group.enter()
                provider.loadFileRepresentation(forTypeIdentifier: UTType.image.identifier) { url, _ in
                    defer { group.leave() }
                    guard let url else { return }
                    // 回调返回后临时文件会被删，必须立刻复制到自己的临时目录
                    let dst = FileManager.default.temporaryDirectory
                        .appendingPathComponent(UUID().uuidString)
                        .appendingPathExtension(url.pathExtension.isEmpty ? "img" : url.pathExtension)
                    do {
                        try FileManager.default.copyItem(at: url, to: dst)
                        lock.lock()
                        urls.append(dst)
                        lock.unlock()
                    } catch {
                        print("复制失败：\(error)")
                    }
                }
            }

            group.notify(queue: .main) {
                self.onPick(urls)
            }
        }
    }
}
