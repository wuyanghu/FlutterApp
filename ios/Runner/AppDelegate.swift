import Flutter
import SwiftStudyNative
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    registerNativePageChannel(messenger: engineBridge.applicationRegistrar.messenger())
  }

  // MARK: - 原生页面通道

  /// Flutter 侧调 `swift_study/page` 的 `open`，就把 SwiftStudy 的首页推上来。
  ///
  /// 走 applicationRegistrar 而不是 registrar(forPlugin:)，是因为这里不是插件，
  /// 只是 App 自己的通道，不必占用一个插件名。
  private func registerNativePageChannel(messenger: FlutterBinaryMessenger) {
    let channel = FlutterMethodChannel(name: "swift_study/page", binaryMessenger: messenger)
    channel.setMethodCallHandler { [weak self] call, result in
      guard call.method == "open" else {
        result(FlutterMethodNotImplemented)
        return
      }
      self?.presentSwiftStudy(result: result)
    }
    // 启动时打一行，方便区分「原生没重编」和「通道通了但弹窗失败」
    print("[SwiftStudy] swift_study/page 通道已注册")
  }

  private func presentSwiftStudy(result: @escaping FlutterResult) {
    guard let top = topViewController else {
      print("[SwiftStudy] 找不到顶层控制器")
      result(FlutterError(code: "no_root_view_controller",
                          message: "还没拿到根控制器，原生页面打不开",
                          details: nil))
      return
    }
    print("[SwiftStudy] 开始 present，顶层控制器 \(type(of: top))")
    let page = SwiftStudyEntry.makeViewController()
    top.present(page, animated: true) {
      result(nil)
    }
  }

  /// present 要挂在最顶层的控制器上，否则已经被弹出的页面会挡在前面。
  private var topViewController: UIViewController? {
    var top = window?.rootViewController
    if top == nil {
      // 走 UIScene 生命周期时 window 可能还没挂上，从 key window 兜底找
      top = UIApplication.shared.connectedScenes
        .compactMap { $0 as? UIWindowScene }
        .flatMap { $0.windows }
        .first { $0.isKeyWindow }?
        .rootViewController
    }
    while let presented = top?.presentedViewController {
      top = presented
    }
    return top
  }
}
