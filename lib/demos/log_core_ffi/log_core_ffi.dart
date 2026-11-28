import 'dart:ffi';
import 'dart:io';

import 'package:ffi/ffi.dart';

import 'log_core_ffi_bindings_generated.dart';

/// 日志级别，数值与 C 侧 `LC_LEVEL_*` 对齐。
enum LogLevel {
  debug(0, 'D'),
  info(1, 'I'),
  warn(2, 'W'),
  error(3, 'E');

  const LogLevel(this.value, this.shortName);

  final int value;
  final String shortName;
}

/// C 日志核心的 Dart 门面。
///
/// 环形缓冲、级别过滤、序列化都在 C 里，Dart 只做两件事：
/// 1. 把 String 转成 UTF-8 指针（`toNativeUtf8`），调用后立刻 free；
/// 2. 按「先问长度、再扩容」的协议取回内容（`lc_drain`）。
///
/// 这样内存所有权始终清楚：C 不持有 Dart 的指针，Dart 也不持有 C 的指针。
class LogCore {
  LogCore._(this._bindings);

  static LogCore? _instance;

  /// 单例。首次访问时加载动态库并绑定符号。
  static LogCore get instance => _instance ??= LogCore._(_openBindings());

  final LogCoreFfiBindings _bindings;

  static LogCoreFfiBindings _openBindings() {
    final DynamicLibrary library;
    if (Platform.isIOS || Platform.isMacOS) {
      library = _openAppleLibrary();
    } else if (Platform.isAndroid || Platform.isLinux) {
      library = DynamicLibrary.open('liblog_core_ffi.so');
    } else {
      throw UnsupportedError('未知平台: ${Platform.operatingSystem}');
    }
    return LogCoreFfiBindings(library);
  }

  static DynamicLibrary _openAppleLibrary() {
    if (Platform.isIOS) {
      // 插件以 framework 形式随 App 打包（Podfile 用了 use_frameworks!）。
      try {
        return DynamicLibrary.open('log_core_ffi.framework/log_core_ffi');
      } on ArgumentError {
        // 静态链接进主二进制时，符号在进程里，直接按进程找。
        return DynamicLibrary.process();
      }
    }
    // macOS 桌面端（模板自带的 example 会跑到）。
    return DynamicLibrary.open('log_core_ffi.framework/log_core_ffi');
  }

  /// 初始化（或重置）环形缓冲，返回实际容量。
  int init({int capacity = 256}) => _bindings.lc_init(capacity);

  /// 写一条日志，返回是否成功。被级别过滤时返回 false。
  bool write(LogLevel level, String tag, String message) {
    final tagPtr = tag.toNativeUtf8();
    final msgPtr = message.toNativeUtf8();
    try {
      return _bindings.lc_write(level.value, tagPtr, msgPtr) == 0;
    } finally {
      // 谁分配谁释放：这两个指针是 Dart 申请的，C 只读不存。
      malloc.free(tagPtr);
      malloc.free(msgPtr);
    }
  }

  void setMinLevel(LogLevel level) => _bindings.lc_set_min_level(level.value);

  int get count => _bindings.lc_count();

  int get dropped => _bindings.lc_dropped();

  /// 取走缓冲里的全部日志（取完清空）。
  ///
  /// 两次调用：先用空指针问长度，C 返回负数；再按长度分配缓冲取数据。
  List<String> drain() {
    final needed = _bindings.lc_drain(nullptr, 0);
    if (needed == 0) {
      return const <String>[];
    }
    final size = needed < 0 ? -needed : needed;
    final buffer = malloc<Uint8>(size + 1);
    try {
      final written = _bindings.lc_drain(buffer.cast<Utf8>(), size + 1);
      if (written <= 0) {
        return const <String>[];
      }
      final text = buffer.cast<Utf8>().toDartString(length: written);
      return text.split('\n').where((line) => line.isNotEmpty).toList();
    } finally {
      malloc.free(buffer);
    }
  }

  void clear() => _bindings.lc_clear();

  /// C 返回的是常量字符串，这里复制成 Dart String，不需要也不能 free。
  String get version => _bindings.lc_version().toDartString();
}
