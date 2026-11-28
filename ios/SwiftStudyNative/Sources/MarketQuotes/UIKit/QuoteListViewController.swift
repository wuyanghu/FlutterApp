//
//  QuoteListViewController.swift
//  SwiftStudy
//
//  行情列表高刷的 UIKit 未优化基线。数据层（QuoteFeed / QuoteStore）与 SwiftUI 版共用，
//  只把 UI 层换成 UITableView，这样两边的差异才有可比性。
//
//  刻意保留的开销：
//    1. 每批更新直接 tableView.reloadData()，全量重载而不是 reloadRows
//    2. cell 内每次 configure 新建 formatter（见 QuoteCell）
//    3. 涨幅榜模式每批全量排序（复用 QuoteStore 的逻辑）
//
//  已消除：自适应行高（automaticDimension + estimatedRowHeight），改用固定 64pt
//

import UIKit

final class QuoteListViewController: UIViewController {

    private let store = QuoteStore()
    private let feed = QuoteFeed()
    private let perf = PerfMonitor()

    private let tableView = UITableView(frame: .zero, style: .plain)

    private let fpsLabel = UILabel()
    private let tickLabel = UILabel()
    private let rowCountLabel = UILabel()

    private let slider = UISlider()
    private let rateLabel = UILabel()
    private let intervalSlider = UISlider()
    private let intervalLabel = UILabel()
    private let sortButton = UIButton(type: .system)
    private let pauseButton = UIButton(type: .system)

    private let symbolCount = 80
    private var ticksPerSecond: Double = 3000
    /// 每批的投递间隔（毫秒）。它决定每秒 reloadData 几次，和「每秒推送多少条」是两件事。
    private var intervalMs: Double = 5
    private var sortByChange = false
    private var isRunning = false

    // MARK: - 生命周期

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .systemBackground
        setupTableView()
        setupLayout()
        bootstrap()
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        perf.start()
        if !isRunning { startFeed() }
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        stopFeed()
        perf.stop()
    }

    // MARK: - 搭建

    private func setupTableView() {
        tableView.dataSource = self
        tableView.register(QuoteCell.self, forCellReuseIdentifier: QuoteCell.reuseID)
        tableView.separatorStyle = .none
        // 行情行的两层文字加起来不到 48pt，64 有富余，不需要按内容撑高。
        // 固定行高让内容高度直接按 n × 64 算出来，不触发 cell 的 Auto Layout 测量。
        tableView.rowHeight = 64
        tableView.translatesAutoresizingMaskIntoConstraints = false
    }

    private func setupLayout() {
        let hud = UIStackView(arrangedSubviews: [
            makeMetric(title: "FPS", valueLabel: fpsLabel),
            makeMetric(title: "推送", valueLabel: tickLabel),
            makeMetric(title: "交易对", valueLabel: rowCountLabel),
            UIView()
        ])
        hud.axis = .horizontal
        hud.spacing = 22
        hud.alignment = .top
        hud.translatesAutoresizingMaskIntoConstraints = false

        let divider = UIView()
        divider.backgroundColor = .separator
        divider.translatesAutoresizingMaskIntoConstraints = false

        slider.minimumValue = 200
        slider.maximumValue = 6000
        slider.value = Float(ticksPerSecond)
        slider.addTarget(self, action: #selector(rateChanged), for: .valueChanged)
        rateLabel.text = "\(Int(ticksPerSecond))/s"

        intervalSlider.minimumValue = 5
        intervalSlider.maximumValue = 200
        intervalSlider.value = Float(intervalMs)
        intervalSlider.addTarget(self, action: #selector(intervalChanged), for: .valueChanged)
        intervalLabel.text = intervalText

        let rateRow = makeSliderRow(title: "推送频率", slider: slider, valueLabel: rateLabel)
        let intervalRow = makeSliderRow(title: "刷新间隔", slider: intervalSlider, valueLabel: intervalLabel)

        configureButton(sortButton, title: "排序：固定")
        sortButton.addTarget(self, action: #selector(toggleSort), for: .touchUpInside)

        configureButton(pauseButton, title: "继续")
        pauseButton.addTarget(self, action: #selector(togglePause), for: .touchUpInside)

        let buttonSpacer = UIView()
        let buttonRow = UIStackView(arrangedSubviews: [sortButton, buttonSpacer, pauseButton])
        buttonRow.axis = .horizontal
        buttonRow.spacing = 12
        buttonRow.alignment = .center

        let controls = UIStackView(arrangedSubviews: [rateRow, intervalRow, buttonRow])
        controls.axis = .vertical
        controls.spacing = 10
        controls.translatesAutoresizingMaskIntoConstraints = false

        let bottomDivider = UIView()
        bottomDivider.backgroundColor = .separator
        bottomDivider.translatesAutoresizingMaskIntoConstraints = false

        view.addSubview(hud)
        view.addSubview(divider)
        view.addSubview(tableView)
        view.addSubview(bottomDivider)
        view.addSubview(controls)

        let guide = view.safeAreaLayoutGuide
        NSLayoutConstraint.activate([
            hud.topAnchor.constraint(equalTo: guide.topAnchor, constant: 8),
            hud.leadingAnchor.constraint(equalTo: guide.leadingAnchor, constant: 20),
            hud.trailingAnchor.constraint(equalTo: guide.trailingAnchor, constant: -20),

            divider.topAnchor.constraint(equalTo: hud.bottomAnchor, constant: 10),
            divider.leadingAnchor.constraint(equalTo: guide.leadingAnchor),
            divider.trailingAnchor.constraint(equalTo: guide.trailingAnchor),
            divider.heightAnchor.constraint(equalToConstant: 0.5),

            tableView.topAnchor.constraint(equalTo: divider.bottomAnchor),
            tableView.leadingAnchor.constraint(equalTo: guide.leadingAnchor),
            tableView.trailingAnchor.constraint(equalTo: guide.trailingAnchor),

            bottomDivider.topAnchor.constraint(equalTo: tableView.bottomAnchor),
            bottomDivider.leadingAnchor.constraint(equalTo: guide.leadingAnchor),
            bottomDivider.trailingAnchor.constraint(equalTo: guide.trailingAnchor),
            bottomDivider.heightAnchor.constraint(equalToConstant: 0.5),

            controls.topAnchor.constraint(equalTo: bottomDivider.bottomAnchor, constant: 12),
            controls.leadingAnchor.constraint(equalTo: guide.leadingAnchor, constant: 20),
            controls.trailingAnchor.constraint(equalTo: guide.trailingAnchor, constant: -20),
            controls.bottomAnchor.constraint(equalTo: guide.bottomAnchor, constant: -12)
        ])
    }

    private func makeMetric(title: String, valueLabel: UILabel) -> UIStackView {
        let titleLabel = UILabel()
        titleLabel.text = title
        titleLabel.font = .systemFont(ofSize: 10)
        titleLabel.textColor = .secondaryLabel

        valueLabel.text = "—"
        valueLabel.font = .monospacedDigitSystemFont(ofSize: 15, weight: .medium)

        let stack = UIStackView(arrangedSubviews: [titleLabel, valueLabel])
        stack.axis = .vertical
        stack.spacing = 2
        stack.alignment = .leading
        return stack
    }

    private func makeSliderRow(title: String, slider: UISlider, valueLabel: UILabel) -> UIStackView {
        let titleLabel = UILabel()
        titleLabel.text = title
        titleLabel.font = .systemFont(ofSize: 12)
        titleLabel.textColor = .secondaryLabel
        titleLabel.setContentHuggingPriority(.required, for: .horizontal)

        valueLabel.font = .monospacedDigitSystemFont(ofSize: 12, weight: .regular)
        valueLabel.textAlignment = .right
        valueLabel.setContentHuggingPriority(.required, for: .horizontal)
        valueLabel.widthAnchor.constraint(equalToConstant: 92).isActive = true

        let stack = UIStackView(arrangedSubviews: [titleLabel, slider, valueLabel])
        stack.axis = .horizontal
        stack.spacing = 10
        stack.alignment = .center
        return stack
    }

    /// 直接显示「间隔 + 等效批次」，避免只看到 ms 却不知道每秒刷几次
    private var intervalText: String {
        String(format: "%.0fms·%.0f批/s", intervalMs, 1000 / intervalMs)
    }

    private func configureButton(_ button: UIButton, title: String) {
        var config = UIButton.Configuration.filled()
        config.title = title
        config.baseBackgroundColor = .secondarySystemBackground
        config.baseForegroundColor = .label
        config.cornerStyle = .capsule
        config.contentInsets = NSDirectionalEdgeInsets(top: 6, leading: 16, bottom: 6, trailing: 16)
        config.titleTextAttributesTransformer = UIConfigurationTextAttributesTransformer { incoming in
            var outgoing = incoming
            outgoing.font = .systemFont(ofSize: 13)
            return outgoing
        }
        button.configuration = config
    }

    // MARK: - 数据

    private func bootstrap() {
        store.bootstrap(count: symbolCount)
        store.sortByChange = sortByChange

        feed.ticksPerSecond = ticksPerSecond
        feed.interval = intervalMs / 1000
        feed.configure(symbols: store.quotes.map(\.symbol),
                       prices: store.quotes.map(\.price))
        feed.onBatch = { [weak self] batch in
            guard let self else { return }
            self.perf.recordTicks(batch.count)
            self.store.apply(batch)
            // 未优化点：每批全量重载
            self.tableView.reloadData()
        }

        perf.onUpdate = { [weak self] fps, ticks in
            self?.updateMetrics(fps: fps, ticks: ticks)
        }

        rowCountLabel.text = "\(store.quotes.count)"
        tableView.reloadData()
    }

    private func startFeed() {
        feed.start()
        isRunning = true
        pauseButton.configuration?.title = "暂停"
    }

    private func stopFeed() {
        feed.stop()
        isRunning = false
        pauseButton.configuration?.title = "继续"
    }

    private func updateMetrics(fps: Double, ticks: Double) {
        fpsLabel.text = String(format: "%.0f", fps)
        if fps >= 55 {
            fpsLabel.textColor = UIColor(red: 0.11, green: 0.66, blue: 0.42, alpha: 1)
        } else if fps >= 40 {
            fpsLabel.textColor = UIColor(red: 0.90, green: 0.60, blue: 0.10, alpha: 1)
        } else {
            fpsLabel.textColor = UIColor(red: 0.86, green: 0.24, blue: 0.24, alpha: 1)
        }
        tickLabel.text = String(format: "%.0f/s", ticks)
    }

    // MARK: - 交互

    @objc private func rateChanged() {
        ticksPerSecond = (Double(slider.value) / 100).rounded() * 100
        feed.ticksPerSecond = ticksPerSecond
        rateLabel.text = "\(Int(ticksPerSecond))/s"
    }

    @objc private func intervalChanged() {
        intervalMs = (Double(intervalSlider.value) / 5).rounded() * 5
        feed.interval = intervalMs / 1000
        intervalLabel.text = intervalText
    }

    @objc private func toggleSort() {
        sortByChange.toggle()
        store.sortByChange = sortByChange
        sortButton.configuration?.title = sortByChange ? "排序：涨幅榜" : "排序：固定"
        tableView.reloadData()
    }

    @objc private func togglePause() {
        if isRunning { stopFeed() } else { startFeed() }
    }
}

// MARK: - UITableViewDataSource

extension QuoteListViewController: UITableViewDataSource {
    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        store.quotes.count
    }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: QuoteCell.reuseID, for: indexPath)
        if let quoteCell = cell as? QuoteCell {
            quoteCell.configure(with: store.quotes[indexPath.row])
        }
        return cell
    }
}
