//
//  AppearanceProbeDemo.swift
//  SwiftStudy
//
//  验证一个具体问题：自定义 modal 在 dismiss 之后，手动调
//      beginAppearanceTransition(YES) + endAppearanceTransition()
//  能不能让 presenter 收到 viewWillAppear / viewDidAppear。
//
//  三条待验证的结论（跑一遍对照日志即可确认）：
//    1. .custom + shouldRemovePresentersView = false 时，系统不会给 presenter 发任何 appearance 回调，
//       因为它的 view 一直留在层级里，对系统来说「从没消失过」。
//    2. beginAppearanceTransition(YES) 只在当前处于「消失」状态时才转发；
//       已经是「出现」状态就是空操作，一条日志都不会有。
//    3. 所以手动转发必须和「手动置消失」配对：present 时先 begin(NO) + end，dismiss 后再 begin(YES) + end。
//       只做后半段（present 时不动），等于什么都没做。
//

import SwiftUI
import UIKit

// MARK: - 日志

final class AppearanceLog {
    static let shared = AppearanceLog()

    private(set) var lines: [String] = []
    private let start = Date()
    var onChange: (() -> Void)?

    private init() {}

    func append(_ text: String) {
        let t = String(format: "%6.3f", Date().timeIntervalSince(start))
        lines.append("\(t)  \(text)")
        print("[APP] \(t)  \(text)")
        onChange?()
    }

    func clear() {
        lines.removeAll()
        onChange?()
    }
}

// MARK: - 入口（SwiftUI 侧挂菜单用）

struct AppearanceProbeDemoView: UIViewControllerRepresentable {
    func makeUIViewController(context: Context) -> ProbeHostViewController {
        ProbeHostViewController()
    }

    func updateUIViewController(_ uiViewController: ProbeHostViewController, context: Context) {}
}

/// 容器控制器：把探针装成子控制器，这样菜单里进来就有导航栏标题可回退。
final class ProbeHostViewController: UIViewController {
    private lazy var probe = ProbeViewController()

    override func viewDidLoad() {
        super.viewDidLoad()
        addChild(probe)
        probe.view.frame = view.bounds
        probe.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        view.addSubview(probe.view)
        probe.didMove(toParent: self)
        navigationItem.title = "生命周期派发验证"
        navigationItem.largeTitleDisplayMode = .never
    }
}

// MARK: - presenter（被盖住的那个 VC）

final class ProbeViewController: UIViewController {

    /// 自己维护的 appearance 状态。UIKit 没有公开读法，
    /// 而 beginAppearanceTransition 是否转发恰好就取决于这个状态。
    private var appeared = false

    private let logView = UITextView()
    private let buttonStack = UIStackView()

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .systemBackground
        setupUI()

        AppearanceLog.shared.onChange = { [weak self] in
            self?.refreshLog()
        }
        AppearanceLog.shared.append("—— 探针就绪，初始 appeared = \(appeared) ——")
    }

    deinit {
        AppearanceLog.shared.onChange = nil
    }

    // MARK: 生命周期

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        mark("presenter viewWillAppear")
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        appeared = true
        mark("presenter viewDidAppear")
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        mark("presenter viewWillDisappear")
    }

    override func viewDidDisappear(_ animated: Bool) {
        super.viewDidDisappear(animated)
        appeared = false
        mark("presenter viewDidDisappear")
    }

    private func mark(_ name: String) {
        let window = view.window != nil ? "有" : "无"
        AppearanceLog.shared.append("\(name)   window=\(window)  appeared=\(appeared)")
    }

    // MARK: UI

    private func setupUI() {
        let title = UILabel()
        title.text = "选一个场景，观察下方日志"
        title.font = .systemFont(ofSize: 13)
        title.textColor = .secondaryLabel
        title.numberOfLines = 0

        let cases: [(String, Selector)] = [
            ("① 系统 fullScreen（对照组）", #selector(runSystemFullScreen)),
            ("② 系统 pageSheet（不遮住 presenter）", #selector(runSystemPageSheet)),
            ("③ 自定义 · 不转发（复现系统默认）", #selector(runCustomNoForward)),
            ("④ 自定义 · 只在 dismiss 转发（你贴的代码）", #selector(runCustomForwardOnly)),
            ("⑤ 自定义 · present 置消失 + dismiss 转发", #selector(runCustomPaired)),
            ("⑥ 自定义 · 摘掉 presenter 的 view（看系统是否自动发）", #selector(runCustomRemovePresenterView))
        ]

        buttonStack.axis = .vertical
        buttonStack.spacing = 8
        for (text, action) in cases {
            buttonStack.addArrangedSubview(makeButton(text, action: action))
        }
        buttonStack.addArrangedSubview(makeButton("清空日志", action: #selector(clearLog)))

        logView.isEditable = false
        logView.font = .monospacedSystemFont(ofSize: 11, weight: .regular)
        logView.backgroundColor = .secondarySystemBackground
        logView.layer.cornerRadius = 8
        logView.textContainerInset = UIEdgeInsets(top: 8, left: 6, bottom: 8, right: 6)

        [title, buttonStack, logView].forEach {
            $0.translatesAutoresizingMaskIntoConstraints = false
            view.addSubview($0)
        }

        let guide = view.safeAreaLayoutGuide
        NSLayoutConstraint.activate([
            title.topAnchor.constraint(equalTo: guide.topAnchor, constant: 12),
            title.leadingAnchor.constraint(equalTo: guide.leadingAnchor, constant: 16),
            title.trailingAnchor.constraint(equalTo: guide.trailingAnchor, constant: -16),

            buttonStack.topAnchor.constraint(equalTo: title.bottomAnchor, constant: 10),
            buttonStack.leadingAnchor.constraint(equalTo: guide.leadingAnchor, constant: 16),
            buttonStack.trailingAnchor.constraint(equalTo: guide.trailingAnchor, constant: -16),

            logView.topAnchor.constraint(equalTo: buttonStack.bottomAnchor, constant: 12),
            logView.leadingAnchor.constraint(equalTo: guide.leadingAnchor, constant: 16),
            logView.trailingAnchor.constraint(equalTo: guide.trailingAnchor, constant: -16),
            logView.bottomAnchor.constraint(equalTo: guide.bottomAnchor, constant: -12)
        ])
    }

    private func makeButton(_ title: String, action: Selector) -> UIButton {
        var config = UIButton.Configuration.filled()
        config.title = title
        config.baseBackgroundColor = .secondarySystemBackground
        config.baseForegroundColor = .label
        config.cornerStyle = .medium
        config.contentInsets = NSDirectionalEdgeInsets(top: 8, leading: 12, bottom: 8, trailing: 12)
        config.titleTextAttributesTransformer = UIConfigurationTextAttributesTransformer { incoming in
            var outgoing = incoming
            outgoing.font = .systemFont(ofSize: 13)
            return outgoing
        }

        let button = UIButton(type: .system)
        button.configuration = config
        button.contentHorizontalAlignment = .leading
        button.addTarget(self, action: action, for: .touchUpInside)
        return button
    }

    private func refreshLog() {
        logView.text = AppearanceLog.shared.lines.joined(separator: "\n")
        if !logView.text.isEmpty {
            let end = NSRange(location: logView.text.count - 1, length: 1)
            logView.scrollRangeToVisible(end)
        }
    }

    @objc private func clearLog() {
        AppearanceLog.shared.clear()
        AppearanceLog.shared.append("—— 已清空（appeared 仍为 \(appeared)，这是真实状态）——")
    }

    // MARK: 五个场景

    @objc private func runSystemFullScreen() {
        AppearanceLog.shared.append("▶ 场景① 系统 fullScreen 开始")
        let panel = SimplePanelViewController(tag: "面板")
        panel.modalPresentationStyle = .overFullScreen
        present(panel, animated: true)
    }

    @objc private func runSystemPageSheet() {
        AppearanceLog.shared.append("▶ 场景② 系统 pageSheet 开始")
        let panel = SimplePanelViewController(tag: "面板")
        panel.modalPresentationStyle = .pageSheet
        present(panel, animated: true)
    }

    @objc private func runCustomNoForward() {
        presentCustom(hidePresenterOnPresent: false, forwardOnDismiss: false, label: "③ 自定义 · 不转发")
    }

    @objc private func runCustomForwardOnly() {
        presentCustom(hidePresenterOnPresent: false, forwardOnDismiss: true, label: "④ 自定义 · 只在 dismiss 转发")
    }

    @objc private func runCustomPaired() {
        presentCustom(hidePresenterOnPresent: true, forwardOnDismiss: true, label: "⑤ 自定义 · 配对转发")
    }

    /// 和 ③ 唯一的差别：让 presentation controller 声明「把 presenter 的 view 摘掉」
    @objc private func runCustomRemovePresenterView() {
        presentCustom(hidePresenterOnPresent: false,
                      forwardOnDismiss: false,
                      removePresentersView: true,
                      label: "⑥ 自定义 · 摘掉 presenter 的 view")
    }

    /// transitioningDelegate 是 weak 的，必须自己持有
    private var retainedTransitioning: ProbeTransitioningDelegate?

    private func presentCustom(hidePresenterOnPresent: Bool,
                               forwardOnDismiss: Bool,
                               removePresentersView: Bool = false,
                               label: String) {
        AppearanceLog.shared.append("▶ 场景\(label) 开始  （present 时置消失=\(hidePresenterOnPresent ? "是" : "否")  摘 presenter view=\(removePresentersView ? "是" : "否")）")

        let panel = SimplePanelViewController(tag: "面板")
        panel.modalPresentationStyle = .custom

        let delegate = ProbeTransitioningDelegate(hidePresenterOnPresent: hidePresenterOnPresent,
                                                  forwardOnDismiss: forwardOnDismiss,
                                                  removePresentersView: removePresentersView)
        retainedTransitioning = delegate
        panel.transitioningDelegate = delegate

        present(panel, animated: true)
    }
}

// MARK: - 被 present 的面板

final class SimplePanelViewController: UIViewController {
    private let tag: String

    init(tag: String) {
        self.tag = tag
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .secondarySystemBackground
        view.layer.cornerRadius = 16
        view.layer.masksToBounds = true

        let label = UILabel()
        label.text = "我是被 present 的面板\n点下面的按钮关闭"
        label.numberOfLines = 0
        label.textAlignment = .center
        label.font = .systemFont(ofSize: 14)
        label.textColor = .secondaryLabel

        let close = UIButton(type: .system)
        close.setTitle("关闭", for: .normal)
        close.titleLabel?.font = .systemFont(ofSize: 16, weight: .medium)
        close.addTarget(self, action: #selector(closeTapped), for: .touchUpInside)

        let stack = UIStackView(arrangedSubviews: [label, close])
        stack.axis = .vertical
        stack.spacing = 16
        stack.alignment = .center
        stack.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(stack)

        NSLayoutConstraint.activate([
            stack.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            stack.centerYAnchor.constraint(equalTo: view.centerYAnchor),
            stack.leadingAnchor.constraint(greaterThanOrEqualTo: view.leadingAnchor, constant: 20),
            stack.trailingAnchor.constraint(lessThanOrEqualTo: view.trailingAnchor, constant: -20)
        ])
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        AppearanceLog.shared.append("\(tag) viewWillAppear")
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        AppearanceLog.shared.append("\(tag) viewDidAppear")
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        AppearanceLog.shared.append("\(tag) viewWillDisappear")
    }

    override func viewDidDisappear(_ animated: Bool) {
        super.viewDidDisappear(animated)
        AppearanceLog.shared.append("\(tag) viewDidDisappear")
    }

    @objc private func closeTapped() {
        AppearanceLog.shared.append("\(tag) 点击关闭 → dismiss(animated: true)")
        dismiss(animated: true)
    }
}

// MARK: - 自定义转场

final class ProbeTransitioningDelegate: NSObject, UIViewControllerTransitioningDelegate {
    private let hidePresenterOnPresent: Bool
    private let forwardOnDismiss: Bool
    private let removePresentersView: Bool

    init(hidePresenterOnPresent: Bool, forwardOnDismiss: Bool, removePresentersView: Bool = false) {
        self.hidePresenterOnPresent = hidePresenterOnPresent
        self.forwardOnDismiss = forwardOnDismiss
        self.removePresentersView = removePresentersView
    }

    func animationController(forPresented presented: UIViewController,
                             presenting: UIViewController,
                             source: UIViewController) -> UIViewControllerAnimatedTransitioning? {
        ProbeAnimator(isPresenting: true,
                      hidePresenterOnPresent: hidePresenterOnPresent,
                      forwardOnDismiss: forwardOnDismiss)
    }

    func animationController(forDismissed dismissed: UIViewController) -> UIViewControllerAnimatedTransitioning? {
        ProbeAnimator(isPresenting: false,
                      hidePresenterOnPresent: hidePresenterOnPresent,
                      forwardOnDismiss: forwardOnDismiss)
    }

    func presentationController(forPresented presented: UIViewController,
                                presenting: UIViewController?,
                                source: UIViewController) -> UIPresentationController? {
        ProbePresentationController(presentedViewController: presented,
                                   presenting: presenting,
                                   removePresentersView: removePresentersView)
    }
}

final class ProbeAnimator: NSObject, UIViewControllerAnimatedTransitioning {
    private let isPresenting: Bool
    private let hidePresenterOnPresent: Bool
    private let forwardOnDismiss: Bool

    init(isPresenting: Bool, hidePresenterOnPresent: Bool, forwardOnDismiss: Bool) {
        self.isPresenting = isPresenting
        self.hidePresenterOnPresent = hidePresenterOnPresent
        self.forwardOnDismiss = forwardOnDismiss
    }

    func transitionDuration(using context: UIViewControllerContextTransitioning?) -> TimeInterval {
        0.25
    }

    func animateTransition(using context: UIViewControllerContextTransitioning) {
        if isPresenting {
            guard let toVC = context.viewController(forKey: .to) else {
                context.completeTransition(false)
                return
            }

            let container = context.containerView
            toVC.view.frame = context.finalFrame(for: toVC)
            toVC.view.alpha = 0
            container.addSubview(toVC.view)

            // 【已注释】先观察系统默认行为：present 时不手动把 presenter 置为消失
            // if hidePresenterOnPresent,
            //    let fromVC = context.viewController(forKey: .from) {
            //     AppearanceLog.shared.append("→ 手动 beginAppearanceTransition(NO) + end")
            //     fromVC.beginAppearanceTransition(false, animated: false)
            //     fromVC.endAppearanceTransition()
            // }
            AppearanceLog.shared.append("→ 未手动置消失（代码已注释），观察 presenter 有无回调")

            UIView.animate(withDuration: transitionDuration(using: context),
                           animations: { toVC.view.alpha = 1 }) { _ in
                context.completeTransition(!context.transitionWasCancelled)
            }
        } else {
            guard let fromVC = context.viewController(forKey: .from),
                  let toVC = context.viewController(forKey: .to) else {
                context.completeTransition(false)
                return
            }

            UIView.animate(withDuration: transitionDuration(using: context),
                           animations: { fromVC.view.alpha = 0 }) { _ in
                let finished = !context.transitionWasCancelled
                context.completeTransition(finished)

                guard finished else { return }

                // 【已注释】先观察系统默认行为：dismiss 后不手动转发
                // if self.forwardOnDismiss {
                //     AppearanceLog.shared.append("→ 手动 beginAppearanceTransition(YES) + end")
                //     toVC.beginAppearanceTransition(true, animated: false)
                //     toVC.endAppearanceTransition()
                // }
                AppearanceLog.shared.append("→ 未手动转发（代码已注释），.to = \(type(of: toVC))，观察 presenter 有无回调")
            }
        }
    }
}

final class ProbePresentationController: UIPresentationController {
    private let dimming = UIView()
    private let removePresentersView: Bool

    init(presentedViewController: UIViewController,
         presenting presentingViewController: UIViewController?,
         removePresentersView: Bool) {
        self.removePresentersView = removePresentersView
        super.init(presentedViewController: presentedViewController,
                   presenting: presentingViewController)
    }

    /// 这一句就是「系统要不要发 appearance 回调」的开关：
    /// 返回 true → presenter 的 view 被摘掉 → 系统自动发 willDisappear / didDisappear；
    /// 返回 false（custom 的默认值）→ view 一直在层级里 → 系统什么都不发。
    override var shouldRemovePresentersView: Bool { removePresentersView }

    override var frameOfPresentedViewInContainerView: CGRect {
        guard let container = containerView else { return .zero }
        let width = container.bounds.width - 48
        let height = min(300, container.bounds.height * 0.5)
        return CGRect(x: 24,
                      y: container.bounds.midY - height / 2,
                      width: width,
                      height: height)
    }

    override func presentationTransitionWillBegin() {
        guard let container = containerView else { return }
        dimming.frame = container.bounds
        dimming.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        dimming.backgroundColor = UIColor.black.withAlphaComponent(0.35)
        dimming.alpha = 0
        container.insertSubview(dimming, at: 0)

        presentingViewController.transitionCoordinator?.animate(alongsideTransition: { _ in
            self.dimming.alpha = 1
        })
    }

    override func dismissalTransitionWillBegin() {
        presentingViewController.transitionCoordinator?.animate(alongsideTransition: { _ in
            self.dimming.alpha = 0
        })
    }

    override func dismissalTransitionDidEnd(_ completed: Bool) {
        if completed { dimming.removeFromSuperview() }
    }

    override func containerViewDidLayoutSubviews() {
        super.containerViewDidLayoutSubviews()
        presentedView?.frame = frameOfPresentedViewInContainerView
    }
}
