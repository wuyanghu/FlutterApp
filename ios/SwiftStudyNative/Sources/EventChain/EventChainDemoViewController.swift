//
//  EventChainDemoViewController.swift
//  SwiftStudyNative
//
//  事件传递与响应链实验台，对应面试文档「事件传递与响应者」一节。
//  三层分发：hitTest 定命中 → 手势/按钮就地消化 → 响应链兜底冒泡。
//  三个实验区 + 底部日志，按阶段标签观察每次触摸的完整分发路径。
//

import UIKit

final class EventChainDemoViewController: UIViewController {

    private let logView = UITextView()
    private let gestureSwitch = UISwitch()
    private var panelTap: UITapGestureRecognizer!

    private static let timeFormatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "HH:mm:ss"
        return f
    }()

    // MARK: - 日志

    private func log(_ line: String) {
        let time = Self.timeFormatter.string(from: Date())
        logView.text += "\(time)  \(line)\n"
        let tail = NSRange(location: max(logView.text.utf16.count - 1, 0), length: 1)
        logView.scrollRangeToVisible(tail)
    }

    private var logger: EventLogger { { [weak self] in self?.log($0) } }

    // MARK: - 生命周期

    override func loadView() {
        let root = EventChainRootView()
        root.backgroundColor = .systemBackground
        root.logger = logger
        view = root
    }

    override func viewDidLoad() {
        super.viewDidLoad()

        let scroll = UIScrollView()
        scroll.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(scroll)

        let stack = UIStackView()
        stack.axis = .vertical
        stack.spacing = 24
        stack.isLayoutMarginsRelativeArrangement = true
        stack.layoutMargins = UIEdgeInsets(top: 16, left: 16, bottom: 24, right: 16)
        stack.translatesAutoresizingMaskIntoConstraints = false
        scroll.addSubview(stack)

        NSLayoutConstraint.activate([
            scroll.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            scroll.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            scroll.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            scroll.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            stack.topAnchor.constraint(equalTo: scroll.contentLayoutGuide.topAnchor),
            stack.leadingAnchor.constraint(equalTo: scroll.contentLayoutGuide.leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: scroll.contentLayoutGuide.trailingAnchor),
            stack.bottomAnchor.constraint(equalTo: scroll.contentLayoutGuide.bottomAnchor),
            stack.widthAnchor.constraint(equalTo: scroll.frameLayoutGuide.widthAnchor),
        ])

        stack.addArrangedSubview(makeHitTestSection())
        stack.addArrangedSubview(makeResponderSection())
        stack.addArrangedSubview(makeGestureSection())
        stack.addArrangedSubview(makeLogSection())
    }

    /// 冒泡终点：VC 收到 touches，再往上是 UIWindow / UIApplication
    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        log("[响应链] VC.touchesBegan —— 冒泡到控制器")
        super.touchesBegan(touches, with: event)
    }

    // MARK: - 实验区一：hitTest 定「谁拿到」

    private func makeHitTestSection() -> UIView {
        let rows = UIStackView()
        rows.axis = .vertical
        rows.spacing = 16

        // A. 扩大热区：20pt 按钮 + 44pt 虚线热区
        let hotZone = UIView()
        hotZone.isUserInteractionEnabled = false
        hotZone.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            hotZone.widthAnchor.constraint(equalToConstant: 44),
            hotZone.heightAnchor.constraint(equalToConstant: 44),
        ])
        let dash = CAShapeLayer()
        dash.strokeColor = UIColor.systemOrange.cgColor
        dash.fillColor = nil
        dash.lineDashPattern = [4, 3]
        dash.path = UIBezierPath(roundedRect: CGRect(x: 0, y: 0, width: 44, height: 44), cornerRadius: 6).cgPath
        hotZone.layer.addSublayer(dash)

        let smallButton = ExpandedHitButton(type: .system)
        smallButton.logger = logger
        smallButton.setTitle("点", for: .normal)
        smallButton.setTitleColor(.white, for: .normal)
        smallButton.backgroundColor = .systemBlue
        smallButton.layer.cornerRadius = 4
        smallButton.translatesAutoresizingMaskIntoConstraints = false
        smallButton.addTarget(self, action: #selector(smallButtonTapped), for: .touchUpInside)
        hotZone.addSubview(smallButton)
        NSLayoutConstraint.activate([
            smallButton.centerXAnchor.constraint(equalTo: hotZone.centerXAnchor),
            smallButton.centerYAnchor.constraint(equalTo: hotZone.centerYAnchor),
            smallButton.widthAnchor.constraint(equalToConstant: 20),
            smallButton.heightAnchor.constraint(equalToConstant: 20),
        ])
        rows.addArrangedSubview(row(hotZone, "① 扩大热区：按钮 20pt，热区 44pt（虚线）。\n点虚线内、按钮外也能命中"))

        // B. 点击穿透：蒙层 hitTest 返回 nil，下层按钮照常接点击
        let passBox = UIView()
        passBox.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            passBox.widthAnchor.constraint(equalToConstant: 150),
            passBox.heightAnchor.constraint(equalToConstant: 56),
        ])
        let underButton = UIButton(type: .system)
        underButton.setTitle("下层按钮", for: .normal)
        underButton.setTitleColor(.white, for: .normal)
        underButton.backgroundColor = .systemGreen
        underButton.layer.cornerRadius = 6
        underButton.translatesAutoresizingMaskIntoConstraints = false
        underButton.addTarget(self, action: #selector(underButtonTapped), for: .touchUpInside)
        passBox.addSubview(underButton)

        let overlay = PassthroughOverlay()
        overlay.logger = logger
        overlay.backgroundColor = UIColor.systemYellow.withAlphaComponent(0.35)
        overlay.layer.cornerRadius = 6
        overlay.translatesAutoresizingMaskIntoConstraints = false
        let overlayTag = UILabel()
        overlayTag.text = "蒙层 hitTest = nil"
        overlayTag.font = .systemFont(ofSize: 10)
        overlayTag.translatesAutoresizingMaskIntoConstraints = false
        overlay.addSubview(overlayTag)
        passBox.addSubview(overlay)
        NSLayoutConstraint.activate([
            underButton.topAnchor.constraint(equalTo: passBox.topAnchor, constant: 8),
            underButton.leadingAnchor.constraint(equalTo: passBox.leadingAnchor, constant: 8),
            underButton.trailingAnchor.constraint(equalTo: passBox.trailingAnchor, constant: -8),
            underButton.bottomAnchor.constraint(equalTo: passBox.bottomAnchor, constant: -8),
            overlay.topAnchor.constraint(equalTo: passBox.topAnchor),
            overlay.leadingAnchor.constraint(equalTo: passBox.leadingAnchor),
            overlay.trailingAnchor.constraint(equalTo: passBox.trailingAnchor),
            overlay.bottomAnchor.constraint(equalTo: passBox.bottomAnchor),
            overlayTag.centerXAnchor.constraint(equalTo: overlay.centerXAnchor),
            overlayTag.centerYAnchor.constraint(equalTo: overlay.centerYAnchor),
        ])
        rows.addArrangedSubview(row(passBox, "② 点击穿透：黄色蒙层盖住按钮，\nhitTest 返回 nil，点击落到下层"))

        // C. 越界转发：子按钮凸出父容器 bounds，父容器 hitTest 手动转发
        let overflowWrap = UIView()
        overflowWrap.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            overflowWrap.widthAnchor.constraint(equalToConstant: 150),
            overflowWrap.heightAnchor.constraint(equalToConstant: 76),
        ])
        let container = OverflowContainer()
        container.logger = logger
        container.backgroundColor = .secondarySystemFill
        container.layer.cornerRadius = 6
        container.clipsToBounds = false
        container.translatesAutoresizingMaskIntoConstraints = false
        overflowWrap.addSubview(container)

        let tab = UIButton(type: .system)
        tab.setTitle("凸起 Tab", for: .normal)
        tab.setTitleColor(.white, for: .normal)
        tab.backgroundColor = .systemPurple
        tab.layer.cornerRadius = 6
        tab.translatesAutoresizingMaskIntoConstraints = false
        tab.addTarget(self, action: #selector(overflowTabTapped), for: .touchUpInside)
        container.addSubview(tab)
        NSLayoutConstraint.activate([
            container.leadingAnchor.constraint(equalTo: overflowWrap.leadingAnchor),
            container.bottomAnchor.constraint(equalTo: overflowWrap.bottomAnchor),
            container.widthAnchor.constraint(equalToConstant: 150),
            container.heightAnchor.constraint(equalToConstant: 44),
            tab.leadingAnchor.constraint(equalTo: container.leadingAnchor, constant: 8),
            tab.topAnchor.constraint(equalTo: container.topAnchor, constant: -16),
            tab.widthAnchor.constraint(equalToConstant: 90),
            tab.heightAnchor.constraint(equalToConstant: 60),
        ])
        rows.addArrangedSubview(row(overflowWrap, "③ 越界点击：紫色按钮凸出灰色容器，\n容器 hitTest 把界外点转发给它"))

        return section("实验一 · hitTest：谁拿到事件", rows)
    }

    // MARK: - 实验区二：响应链定「谁处理」

    private func makeResponderSection() -> UIView {
        let rows = UIStackView()
        rows.axis = .vertical
        rows.spacing = 12

        // 冒泡路径：Child → Parent → … → VC
        let parent = BubblyView()
        parent.name = "Parent"
        parent.logger = logger
        parent.backgroundColor = UIColor.systemTeal.withAlphaComponent(0.15)
        parent.layer.cornerRadius = 8
        parent.translatesAutoresizingMaskIntoConstraints = false
        parent.heightAnchor.constraint(equalToConstant: 92).isActive = true

        let hint = UILabel()
        hint.text = "点绿色 Child 或蓝色空白，看日志里的冒泡路径"
        hint.font = .systemFont(ofSize: 11)
        hint.textColor = .secondaryLabel
        hint.translatesAutoresizingMaskIntoConstraints = false
        parent.addSubview(hint)

        let child = BubblyView()
        child.name = "Child"
        child.logger = logger
        child.backgroundColor = UIColor.systemGreen.withAlphaComponent(0.25)
        child.layer.cornerRadius = 6
        child.translatesAutoresizingMaskIntoConstraints = false
        let childTag = UILabel()
        childTag.text = "Child（touchesBegan 上抛）"
        childTag.font = .systemFont(ofSize: 11)
        childTag.translatesAutoresizingMaskIntoConstraints = false
        child.addSubview(childTag)
        parent.addSubview(child)
        NSLayoutConstraint.activate([
            hint.topAnchor.constraint(equalTo: parent.topAnchor, constant: 6),
            hint.leadingAnchor.constraint(equalTo: parent.leadingAnchor, constant: 10),
            child.leadingAnchor.constraint(equalTo: parent.leadingAnchor, constant: 16),
            child.trailingAnchor.constraint(equalTo: parent.trailingAnchor, constant: -16),
            child.bottomAnchor.constraint(equalTo: parent.bottomAnchor, constant: -12),
            child.heightAnchor.constraint(equalToConstant: 40),
            childTag.centerXAnchor.constraint(equalTo: child.centerXAnchor),
            childTag.centerYAnchor.constraint(equalTo: child.centerYAnchor),
        ])
        rows.addArrangedSubview(parent)

        // 收键盘：sendAction(to: nil) 沿响应链找第一响应者
        let field = UITextField()
        field.placeholder = "输入后点右边收键盘"
        field.borderStyle = .roundedRect
        field.translatesAutoresizingMaskIntoConstraints = false
        field.heightAnchor.constraint(equalToConstant: 40).isActive = true

        let dismissButton = UIButton(type: .system)
        dismissButton.setTitle("收键盘", for: .normal)
        dismissButton.addTarget(self, action: #selector(dismissKeyboard), for: .touchUpInside)
        dismissButton.setContentHuggingPriority(.required, for: .horizontal)

        let keyboardRow = UIStackView(arrangedSubviews: [field, dismissButton])
        keyboardRow.axis = .horizontal
        keyboardRow.spacing = 8
        rows.addArrangedSubview(keyboardRow)

        return section("实验二 · 响应链：谁处理事件", rows)
    }

    // MARK: - 实验区三：手势截获（含祖先规则）

    private func makeGestureSection() -> UIView {
        let rows = UIStackView()
        rows.axis = .vertical
        rows.spacing = 12

        // tap 挂在外层 Parent 上，点子视图区域也能识别——祖先手势规则
        let panel = BubblyView()
        panel.name = "手势区Parent"
        panel.logger = logger
        panel.backgroundColor = UIColor.systemOrange.withAlphaComponent(0.12)
        panel.layer.cornerRadius = 8
        panel.translatesAutoresizingMaskIntoConstraints = false
        panel.heightAnchor.constraint(equalToConstant: 92).isActive = true

        panelTap = UITapGestureRecognizer(target: self, action: #selector(panelTapped))
        panel.addGestureRecognizer(panelTap)

        let hint = UILabel()
        hint.text = "tap 挂在外层 Parent 上，点子视图也能识别（祖先规则）"
        hint.font = .systemFont(ofSize: 11)
        hint.textColor = .secondaryLabel
        hint.numberOfLines = 0
        hint.translatesAutoresizingMaskIntoConstraints = false
        panel.addSubview(hint)

        let child = BubblyView()
        child.name = "手势区Child"
        child.logger = logger
        child.backgroundColor = UIColor.systemBlue.withAlphaComponent(0.15)
        child.layer.cornerRadius = 6
        child.translatesAutoresizingMaskIntoConstraints = false
        let childTag = UILabel()
        childTag.text = "点这里：观察手势与 touches 的先后"
        childTag.font = .systemFont(ofSize: 11)
        childTag.translatesAutoresizingMaskIntoConstraints = false
        child.addSubview(childTag)
        panel.addSubview(child)
        NSLayoutConstraint.activate([
            hint.topAnchor.constraint(equalTo: panel.topAnchor, constant: 6),
            hint.leadingAnchor.constraint(equalTo: panel.leadingAnchor, constant: 10),
            hint.trailingAnchor.constraint(equalTo: panel.trailingAnchor, constant: -10),
            child.leadingAnchor.constraint(equalTo: panel.leadingAnchor, constant: 16),
            child.trailingAnchor.constraint(equalTo: panel.trailingAnchor, constant: -16),
            child.bottomAnchor.constraint(equalTo: panel.bottomAnchor, constant: -12),
            child.heightAnchor.constraint(equalToConstant: 40),
            childTag.centerXAnchor.constraint(equalTo: child.centerXAnchor),
            childTag.centerYAnchor.constraint(equalTo: child.centerYAnchor),
        ])
        rows.addArrangedSubview(panel)

        // 开关：cancelsTouchesInView 决定手势识别成功后吞不吞 touches
        gestureSwitch.isOn = true
        gestureSwitch.addTarget(self, action: #selector(gestureSwitchChanged), for: .valueChanged)
        let switchLabel = UILabel()
        switchLabel.text = "cancelsTouchesInView（手势吞 touches）"
        switchLabel.font = .systemFont(ofSize: 13)
        let switchRow = UIStackView(arrangedSubviews: [switchLabel, gestureSwitch])
        switchRow.axis = .horizontal
        switchRow.spacing = 8
        rows.addArrangedSubview(switchRow)

        return section("实验三 · 手势：截获，不在响应链里", rows)
    }

    // MARK: - 日志区

    private func makeLogSection() -> UIView {
        logView.isEditable = false
        logView.font = .monospacedSystemFont(ofSize: 11, weight: .regular)
        logView.backgroundColor = .secondarySystemBackground
        logView.layer.cornerRadius = 8
        logView.textContainerInset = UIEdgeInsets(top: 8, left: 8, bottom: 8, right: 8)
        logView.translatesAutoresizingMaskIntoConstraints = false
        logView.heightAnchor.constraint(equalToConstant: 200).isActive = true

        let clearButton = UIButton(type: .system)
        clearButton.setTitle("清空", for: .normal)
        clearButton.titleLabel?.font = .systemFont(ofSize: 13)
        clearButton.addTarget(self, action: #selector(clearLog), for: .touchUpInside)
        clearButton.setContentHuggingPriority(.required, for: .horizontal)

        let titleLabel = UILabel()
        titleLabel.text = "分发日志"
        titleLabel.font = .boldSystemFont(ofSize: 15)

        let header = UIStackView(arrangedSubviews: [titleLabel, clearButton])
        header.axis = .horizontal

        let box = UIStackView(arrangedSubviews: [header, logView])
        box.axis = .vertical
        box.spacing = 8
        return box
    }

    // MARK: - 事件处理

    @objc private func smallButtonTapped() {
        log("[Target-Action] 小按钮 touchUpInside —— UIControl 内部消化，不冒泡")
    }

    @objc private func underButtonTapped() {
        log("[Target-Action] 下层按钮收到点击（蒙层已穿透）")
    }

    @objc private func overflowTabTapped() {
        log("[Target-Action] 凸起 Tab 收到点击（越界转发成功）")
    }

    @objc private func dismissKeyboard() {
        log("[响应链] sendAction(resignFirstResponder, to: nil) 沿链找第一响应者")
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
    }

    @objc private func panelTapped() {
        log("[手势] 外层 tap 识别成功，cancelsTouchesInView = \(gestureSwitch.isOn)")
    }

    @objc private func gestureSwitchChanged() {
        panelTap.cancelsTouchesInView = gestureSwitch.isOn
        log("[手势] cancelsTouchesInView 切到 \(gestureSwitch.isOn)，再点上方对比日志")
    }

    @objc private func clearLog() {
        logView.text = ""
    }

    // MARK: - 布局小工具

    /// 左演示控件 + 右说明文字
    private func row(_ demo: UIView, _ text: String) -> UIView {
        let label = UILabel()
        label.text = text
        label.font = .systemFont(ofSize: 12)
        label.textColor = .secondaryLabel
        label.numberOfLines = 0
        let line = UIStackView(arrangedSubviews: [demo, label])
        line.axis = .horizontal
        line.spacing = 12
        line.alignment = .center
        return line
    }

    /// 标题 + 内容
    private func section(_ title: String, _ body: UIView) -> UIView {
        let label = UILabel()
        label.text = title
        label.font = .boldSystemFont(ofSize: 15)
        let box = UIStackView(arrangedSubviews: [label, body])
        box.axis = .vertical
        box.spacing = 10
        return box
    }
}