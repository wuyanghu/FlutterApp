import SwiftUI
import UIKit

/// Flutter 打开原生页面的唯一入口。
///
/// SwiftStudy 原本是个独立 App，这里只把它的界面根节点 `MenuView` 包成
/// 一个 UIViewController 交给 Runner，启动流程完全由 Flutter 那边控制。
@objc public final class SwiftStudyEntry: NSObject {

    /// 返回可 present 的页面控制器，由调用方负责弹出。
    @objc public static func makeViewController() -> UIViewController {
        return SwiftStudyContainer()
    }
}

/// `MenuView` 的容器。
///
/// 不套 UINavigationController：`MenuView` 内部已经有 `NavigationStack`，
/// 外面再套一层会画出两条导航栏。这里只补一个关闭按钮 —— 页面是 Flutter
/// present 出来的，没有系统的返回入口，不给按钮就只能杀 App。
private final class SwiftStudyContainer: UIViewController {

    private let host = UIHostingController(rootView: MenuView())

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .systemBackground

        addChild(host)
        host.view.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(host.view)
        NSLayoutConstraint.activate([
            host.view.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            host.view.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            host.view.topAnchor.constraint(equalTo: view.topAnchor),
            host.view.bottomAnchor.constraint(equalTo: view.bottomAnchor),
        ])
        host.didMove(toParent: self)

        installCloseButton()
    }

    /// 浮在 SwiftUI 内容之上的关闭按钮，位置对应导航栏右上角。
    private func installCloseButton() {
        let button = UIButton(type: .system)
        button.setImage(UIImage(systemName: "xmark.circle.fill"), for: .normal)
        button.tintColor = .tertiaryLabel
        button.translatesAutoresizingMaskIntoConstraints = false
        button.addTarget(self, action: #selector(close), for: .touchUpInside)
        view.addSubview(button)
        NSLayoutConstraint.activate([
            button.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -16),
            button.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 6),
            button.widthAnchor.constraint(equalToConstant: 32),
            button.heightAnchor.constraint(equalToConstant: 32),
        ])
    }

    @objc private func close() {
        dismiss(animated: true)
    }
}
