import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import 'package:flutter/material.dart';
import 'package:sentry_flutter/sentry_flutter.dart';

/// 开发者测试页：验证 Crashlytics / Sentry 的异常与崩溃上报。
///
/// 只从「设置 → 开发者测试」进入，不参与正常业务流程。
/// 非致命异常：Crashlytics 下次启动上传；Sentry 立即发送。
/// 原生崩溃：App 会立即退出，重启后上传。
class CrashTestPage extends StatefulWidget {
  const CrashTestPage({super.key});

  @override
  State<CrashTestPage> createState() => _CrashTestPageState();
}

class _CrashTestPageState extends State<CrashTestPage> {
  bool _busy = false;

  /// Debug 模式下 main.dart 默认关闭了 Crashlytics 采集，
  /// 这里临时打开，保证测试按钮能产生数据。
  Future<void> _prepareCrashlytics() async {
    await FirebaseCrashlytics.instance.setCrashlyticsCollectionEnabled(true);
    await FirebaseCrashlytics.instance.setUserIdentifier('dev-crash-test');
    await FirebaseCrashlytics.instance
        .setCustomKey('test_source', 'settings_debug_page');
  }

  Future<void> _run(Future<void> Function() action) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await action();
    } catch (e, st) {
      _show('执行失败：$e');
      debugPrint('CrashTestPage error: $e\n$st');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _nonFatal() => _run(() async {
        await _prepareCrashlytics();
        final error =
            StateError('Crash 测试：非致命异常 ${DateTime.now().toIso8601String()}');
        try {
          throw error;
        } catch (e, st) {
          await FirebaseCrashlytics.instance.log('crash test: non-fatal');
          await FirebaseCrashlytics.instance
              .recordError(e, st, reason: 'CrashTestPage');
          final id = await Sentry.captureException(e, stackTrace: st);
          _show('已记录：Crashlytics（下次启动上传） / Sentry $id');
        }
      });

  Future<void> _flutterError() => _run(() async {
        FlutterError.reportError(
          FlutterErrorDetails(
            exception:
                StateError('Crash 测试：FlutterError ${DateTime.now().toIso8601String()}'),
            stack: StackTrace.current,
            library: 'CrashTestPage',
            context: ErrorDescription('开发者测试入口'),
          ),
        );
        _show('已通过 FlutterError.onError 上报（Crashlytics + Sentry）');
      });

  Future<void> _sentryMessage() => _run(() async {
        final id = await Sentry.captureMessage(
          'Crash 测试：Sentry 消息 ${DateTime.now().toIso8601String()}',
          level: SentryLevel.info,
        );
        _show('Sentry 消息已发送：$id');
      });

  Future<void> _crashCrashlytics() async {
    if (!await _confirm('触发 Crashlytics 原生崩溃？\nApp 会立即退出，重新打开后上传。')) {
      return;
    }
    await _prepareCrashlytics();
    FirebaseCrashlytics.instance.crash();
  }

  Future<void> _crashSentry() async {
    if (!await _confirm('触发 Sentry 原生崩溃？\nApp 会立即退出，重新打开后上传。')) {
      return;
    }
    SentryFlutter.nativeCrash();
  }

  Future<bool> _confirm(String message) async {
    final result = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('确认'),
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('取消'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('确定'),
          ),
        ],
      ),
    );
    return result ?? false;
  }

  void _show(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('开发者测试'),
        backgroundColor: const Color(0xFF4B77B0),
      ),
      body: ListView(
        children: [
          Container(
            color: Colors.amber.shade50,
            padding: const EdgeInsets.all(16),
            child: const Text(
              '用于验证异常/崩溃上报，不要在生产入口暴露。\n'
              '· 非致命异常：Crashlytics 下次启动上传，Sentry 立即发送\n'
              '· 原生崩溃：App 立即退出，重启后上传\n'
              '· Debug 下会临时打开 Crashlytics 采集',
              style: TextStyle(fontSize: 13, height: 1.5),
            ),
          ),
          _section('Crashlytics + Sentry'),
          ListTile(
            title: const Text('记录非致命异常'),
            subtitle: const Text('同时上报 Crashlytics 和 Sentry'),
            leading: const Icon(Icons.error_outline),
            enabled: !_busy,
            onTap: _nonFatal,
          ),
          ListTile(
            title: const Text('触发 FlutterError'),
            subtitle: const Text('走 FlutterError.onError 全局兜底'),
            leading: const Icon(Icons.bug_report_outlined),
            enabled: !_busy,
            onTap: _flutterError,
          ),
          ListTile(
            title: const Text('发送 Sentry 测试消息'),
            subtitle: const Text('验证 Sentry 连通性'),
            leading: const Icon(Icons.send_outlined),
            enabled: !_busy,
            onTap: _sentryMessage,
          ),
          const Divider(),
          _section('原生崩溃（App 会退出）'),
          ListTile(
            title: const Text('Crashlytics 原生崩溃'),
            subtitle: const Text('FirebaseCrashlytics.instance.crash()'),
            leading: const Icon(Icons.dangerous_outlined, color: Colors.red),
            onTap: _crashCrashlytics,
          ),
          ListTile(
            title: const Text('Sentry 原生崩溃'),
            subtitle: const Text('SentryFlutter.nativeCrash()'),
            leading: const Icon(Icons.dangerous_outlined, color: Colors.red),
            onTap: _crashSentry,
          ),
        ],
      ),
    );
  }

  Widget _section(String title) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
      child: Text(
        title,
        style: const TextStyle(fontSize: 13, color: Colors.grey),
      ),
    );
  }
}
