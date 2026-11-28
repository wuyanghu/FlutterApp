import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform, kIsWeb;
import 'package:flutter/services.dart';

/// 调原生页面的结果状态。
enum NativePageStatus {
  /// 已经打开了。
  opened,

  /// 当前平台（Android / Web / 桌面）没有这个原生页面。
  unsupported,

  /// iOS 上有实现，但原生侧没注册这个通道。
  ///
  /// 最常见的原因是改过 Swift 代码后只做了热重载 —— 原生二进制没重编，
  /// 新加的 channel 根本不存在。必须完整重新运行一次。
  notRegistered,

  /// 原生侧报错了，`detail` 里是原始错误。
  failed,
}

class NativePageResult {
  const NativePageResult(this.status, [this.detail]);

  final NativePageStatus status;
  final String? detail;

  bool get isOpened => status == NativePageStatus.opened;

  /// 可以直接塞进 SnackBar 的提示。
  String get hint {
    switch (status) {
      case NativePageStatus.opened:
        return '';
      case NativePageStatus.unsupported:
        if (kIsWeb) {
          return 'Web 上没有原生页面，换 iOS 模拟器或真机运行才能打开';
        }
        return '当前是 ${_platformName()} 端，这个入口只有 iOS 有';
      case NativePageStatus.notRegistered:
        return 'iOS 原生通道没注册上。改过 Swift 代码后要完整重新运行一次，热重载不会重编原生';
      case NativePageStatus.failed:
        return '原生页面没打开：${detail ?? "未知错误"}';
    }
  }

  static String _platformName() {
    switch (defaultTargetPlatform) {
      case TargetPlatform.android:
        return 'Android';
      case TargetPlatform.iOS:
        return 'iOS';
      case TargetPlatform.macOS:
        return 'macOS';
      case TargetPlatform.windows:
        return 'Windows';
      case TargetPlatform.linux:
        return 'Linux';
      case TargetPlatform.fuchsia:
        return 'Fuchsia';
    }
  }
}

/// Flutter 调原生页面的通道。
///
/// 原生侧在 `ios/Runner/AppDelegate.swift` 里注册，页面本身是
/// `ios/SwiftStudyNative` 这个本地 pod 编进来的 SwiftUI 界面。
class NativePageChannel {
  const NativePageChannel._();

  static const MethodChannel _channel = MethodChannel('swift_study/page');

  /// 当前平台有没有接这个原生页面。
  static bool get isSupported =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS;

  /// 打开 SwiftStudy 首页。
  static Future<NativePageResult> openSwiftStudy() async {
    if (!isSupported) {
      return const NativePageResult(NativePageStatus.unsupported);
    }
    try {
      await _channel.invokeMethod<void>('open');
      return const NativePageResult(NativePageStatus.opened);
    } on MissingPluginException {
      return const NativePageResult(NativePageStatus.notRegistered);
    } on PlatformException catch (error) {
      return NativePageResult(
        NativePageStatus.failed,
        '${error.code}：${error.message ?? ''}',
      );
    }
  }
}
