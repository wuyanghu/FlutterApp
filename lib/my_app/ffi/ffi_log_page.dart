import 'package:flutter/material.dart';
import 'package:flutter_app/demos/log_core_ffi/log_core_ffi.dart';

/// 演示：Dart 通过 dart:ffi 调一份 C 写的日志核心。
///
/// 真正干活的是 native/log_core_ffi/log_core_ffi.c：
/// 环形缓冲、级别过滤、序列化都在 C 里，Dart 只做字符串转换和取数据。
class FfiLogPage extends StatefulWidget {
  const FfiLogPage({Key? key}) : super(key: key);

  @override
  State<FfiLogPage> createState() => _FfiLogPageState();
}

class _FfiLogPageState extends State<FfiLogPage> {
  static const int _capacity = 8;

  final LogCore _core = LogCore.instance;
  final List<String> _lines = <String>[];

  LogLevel _minLevel = LogLevel.debug;
  int _seq = 0;

  @override
  void initState() {
    super.initState();
    _core.init(capacity: _capacity);
  }

  void _write(int count) {
    const tags = <String>['boot', 'net', 'db', 'pay'];
    const messages = <String>[
      'cold start',
      'GET /feed 200',
      'slow query 120ms',
      'token expired',
    ];
    for (var i = 0; i < count; i++) {
      final index = _seq++ % tags.length;
      _core.write(LogLevel.values[index], tags[index], messages[index]);
    }
    setState(() {});
  }

  void _changeLevel(LogLevel level) {
    _core.setMinLevel(level);
    setState(() => _minLevel = level);
  }

  void _drain() {
    setState(() {
      _lines
        ..clear()
        ..addAll(_core.drain());
    });
  }

  void _clear() {
    _core.clear();
    setState(_lines.clear);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('FFI 日志核心')),
      body: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Card(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text('C 侧：${_core.version}'),
                    const SizedBox(height: 6),
                    Text('容量 $_capacity 条 · 当前 ${_core.count} 条 · 丢弃 ${_core.dropped} 条'),
                    const SizedBox(height: 6),
                    Text('最低级别：${_minLevel.shortName}'),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: <Widget>[
                ElevatedButton(
                  onPressed: () => _write(5),
                  child: const Text('写 5 条'),
                ),
                ElevatedButton(
                  onPressed: () => _write(50),
                  child: const Text('写 50 条（触发覆盖）'),
                ),
                OutlinedButton(
                  onPressed: () => _changeLevel(LogLevel.debug),
                  child: const Text('级别 D'),
                ),
                OutlinedButton(
                  onPressed: () => _changeLevel(LogLevel.warn),
                  child: const Text('级别 W'),
                ),
                ElevatedButton(
                  onPressed: _drain,
                  child: const Text('drain'),
                ),
                TextButton(
                  onPressed: _clear,
                  child: const Text('清空'),
                ),
              ],
            ),
            const Divider(height: 24),
            Expanded(
              child: _lines.isEmpty
                  ? const Center(child: Text('点 drain 取走 C 缓冲里的日志'))
                  : ListView.separated(
                      itemCount: _lines.length,
                      separatorBuilder: (_, __) => const Divider(height: 1),
                      itemBuilder: (BuildContext context, int index) {
                        return ListTile(
                          dense: true,
                          leading: Text(_lines[index].split('|').first),
                          title: Text(_lines[index]),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
