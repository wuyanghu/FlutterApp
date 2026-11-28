import 'dart:async';

/// 取消单个在途请求。
///
/// 刻意不暴露 HTTP 库的类型：[CancelSignal] 是纯 Dart，domain 因此不用 import Dio；
/// 由 data 层把它映射成所用客户端的取消机制。
///
/// 住 `core/` 是因为它不认识业务：取消就是取消，跟查天气还是查地点无关。
class CancelSignal {
  CancelSignal();

  final Completer<void> _completer = Completer<void>();
  bool _isCancelled = false;

  bool get isCancelled => _isCancelled;

  /// 只完成一次：在 [cancel] 被调用时。
  Future<void> get whenCancelled => _completer.future;

  void cancel() {
    if (_isCancelled) return;
    _isCancelled = true;
    _completer.complete();
  }
}
