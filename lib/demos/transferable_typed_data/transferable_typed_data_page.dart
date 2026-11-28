import 'dart:async';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:flutter/material.dart';

/// TransferableTypedData 与普通 send 的对比 demo。
///
/// 同一块 buffer 两种方式送到常驻 worker Isolate：
/// - 普通 send：Dart 堆 → 接收方 Dart 堆，一次深拷贝
/// - TransferableTypedData：`fromList` 把字节搬进 native 内存（一次拷贝），
///   之后 `send` 只转移句柄，耗时与数据量无关
///
/// 页面把三个耗时拆开显示，正好对应三段：
/// 「构造 payload」「send 调用本身」「端到端到 worker 收到」。
/// 切换 buffer 大小看前两段谁跟着涨，就能分清拷贝发生在哪一步。
class TransferableTypedDataPage extends StatefulWidget {
  const TransferableTypedDataPage({Key? key}) : super(key: key);

  @override
  State<TransferableTypedDataPage> createState() =>
      _TransferableTypedDataPageState();
}

class _TransferableTypedDataPageState extends State<TransferableTypedDataPage> {
  /// 常驻 worker 的发送端口，首次跑时建立、之后复用。
  /// 复用是为了把 spawn 的几十 ms 从计时里排除掉。
  SendPort? _workerPort;

  /// 主 Isolate 的收包端口，既用来接 worker 回传的 sendPort，也用来收回包。
  ReceivePort? _mainPort;

  /// worker Isolate 句柄，退出页面时杀掉——只关主端口它不会自己退出。
  Isolate? _worker;

  /// 已发出但还没回包的请求，key 是请求序号。
  final Map<int, Completer<_WorkerReply>> _pending =
      <int, Completer<_WorkerReply>>{};

  /// 请求序号，回包时用来对应到具体请求。
  int _seq = 0;

  /// 选中的 buffer 大小（MB）。
  int _sizeMb = 16;

  /// 正在跑，用来防重复点击。
  bool _busy = false;

  /// 普通 send 的最近一次结果。
  _RunResult? _plain;

  /// TransferableTypedData 的最近一次结果。
  _RunResult? _transferable;

  @override
  void dispose() {
    _worker?.kill(priority: Isolate.immediate);
    _mainPort?.close();
    super.dispose();
  }

  /// 建立常驻 worker，只建一次。
  Future<void> _ensureWorker() async {
    if (_workerPort != null) return;

    final ReceivePort port = ReceivePort();
    final Completer<void> ready = Completer<void>();

    port.listen((Object? message) {
      // 第一条是 worker 回传的 sendPort，其余都是回包。
      if (message is SendPort) {
        _workerPort = message;
        if (!ready.isCompleted) ready.complete();
        return;
      }
      final Map<String, Object?> data =
          (message! as Map).cast<String, Object?>();
      final int seq = data['seq']! as int;
      _pending.remove(seq)?.complete(_WorkerReply(
            recvAt: data['recvAt']! as int,
            checksum: data['checksum']! as int,
            length: data['length']! as int,
          ));
    });

    _worker = await Isolate.spawn(_isolateWorker, port.sendPort);
    _mainPort = port;
    await ready.future;
  }

  /// 跑一次对比。[useTransferable] 决定用哪种方式送数据。
  Future<void> _run({required bool useTransferable}) async {
    if (_busy) return;
    setState(() => _busy = true);

    try {
      await _ensureWorker();

      final Uint8List buffer = Uint8List(_sizeMb * 1024 * 1024);
      // 每 4KB 填一个值，保证校验和能反映数据是不是完整搬过去了。
      for (int i = 0; i < buffer.length; i += 4096) {
        buffer[i] = i & 0xFF;
      }

      final int seq = ++_seq;
      final Completer<_WorkerReply> completer = Completer<_WorkerReply>();
      _pending[seq] = completer;

      // 第一段：构造 payload。转移方案在这里做 fromList 的 O(n) 拷贝。
      final Stopwatch sw = Stopwatch()..start();
      final Object payload = useTransferable
          ? TransferableTypedData.fromList(<TypedData>[buffer])
          : buffer;
      final int buildMicros = sw.elapsedMicroseconds;

      // 第二段：send 调用本身。普通方案在这里同步拷一份，转移方案只换句柄。
      sw.reset();
      final int sentAt = DateTime.now().microsecondsSinceEpoch;
      _workerPort!.send(<String, Object?>{'seq': seq, 'payload': payload});
      final int sendMicros = sw.elapsedMicroseconds;

      final _WorkerReply reply = await completer.future.timeout(
        const Duration(seconds: 10),
        onTimeout: () {
          _pending.remove(seq);
          throw StateError('worker 10 秒没回包');
        },
      );
      // 第三段：从发出到 worker 收到。
      final int transferMicros = reply.recvAt - sentAt;

      final String note = useTransferable
          ? _describeTransferable(payload)
          : '接收方拿到一份新拷贝的 Dart 堆内存，原 buffer 不受影响';
 
      final _RunResult result = _RunResult(
        buildMicros: buildMicros,
        sendMicros: sendMicros,
        transferMicros: transferMicros,
        checksum: reply.checksum,
        length: reply.length,
        note: note,
      );

      if (!mounted) return;
      setState(() {
        if (useTransferable) {
          _transferable = result;
        } else {
          _plain = result;
        }
      });
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('跑失败了：$error')),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// 转移方案发送后再试一次 materialize，验证「所有权已经交出去」。
  ///
  /// 实测抛的是 `ArgumentError`（不是 StateError）：
  /// `Attempt to materialize object that was transferred already`。
  String _describeTransferable(Object payload) {
    try {
      (payload as TransferableTypedData).materialize();
      return '发送方再次 materialize 没抛错——说明所有权没收干净';
    } catch (error) {
      return '接收方直接读那块 native 内存、不再分配；'
          '发送方再次 materialize 抛 ${error.runtimeType}，所有权已交出去';
    }
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('TransferableTypedData')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
        children: <Widget>[
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Text(
                '同一块 buffer 用两种方式送到 worker Isolate。\n'
                '重点看「构造 payload」和「send 本身」两段谁跟着数据量涨：\n'
                '普通 send 的拷贝在 send 里，转移方案的拷贝在 fromList 里，'
                '真正的 send 只是换句柄。',
                style: theme.textTheme.bodyMedium,
              ),
            ),
          ),
          const SizedBox(height: 16),
          Wrap(
            spacing: 8,
            children: <int>[4, 16, 64]
                .map((int mb) => ChoiceChip(
                      label: Text('$mb MB'),
                      selected: _sizeMb == mb,
                      onSelected: _busy
                          ? null
                          : (bool _) => setState(() => _sizeMb = mb),
                    ))
                .toList(),
          ),
          const SizedBox(height: 16),
          Row(
            children: <Widget>[
              Expanded(
                child: FilledButton(
                  onPressed:
                      _busy ? null : () => _run(useTransferable: false),
                  child: const Text('普通 send'),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: FilledButton.tonal(
                  onPressed:
                      _busy ? null : () => _run(useTransferable: true),
                  child: const Text('Transferable'),
                ),
              ),
            ],
          ),
          if (_busy) const Padding(
            padding: EdgeInsets.only(top: 16),
            child: LinearProgressIndicator(),
          ),
          const SizedBox(height: 20),
          if (_plain != null)
            _ResultCard(
              title: '普通 send · 深拷贝',
              subtitle: '拷贝发生在 send 调用里',
              result: _plain!,
              accent: theme.colorScheme.error,
            ),
          if (_transferable != null) ...<Widget>[
            const SizedBox(height: 12),
            _ResultCard(
              title: 'TransferableTypedData',
              subtitle: '拷贝发生在 fromList 里，send 是常数时间',
              result: _transferable!,
              accent: theme.colorScheme.primary,
            ),
          ],
          if (_plain != null && _transferable != null) ...<Widget>[
            const SizedBox(height: 12),
            Card(
              color: _plain!.checksum == _transferable!.checksum
                  ? theme.colorScheme.surfaceContainerHighest
                  : theme.colorScheme.errorContainer,
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Text(
                  _plain!.checksum == _transferable!.checksum
                      ? '两次校验和一致（${_plain!.checksum}），数据完整'
                      : '校验和不一致，数据有问题',
                  style: theme.textTheme.bodyMedium,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// 一次运行的计时结果。
class _RunResult {
  const _RunResult({
    required this.buildMicros,
    required this.sendMicros,
    required this.transferMicros,
    required this.checksum,
    required this.length,
    required this.note,
  });

  /// 构造 payload 的耗时；转移方案里对应 fromList 的拷贝成本。
  final int buildMicros;

  /// send() 调用本身的耗时。
  final int sendMicros;

  /// 从发出到 worker 收到的时间。
  final int transferMicros;

  /// worker 算的抽样校验和，用来证明数据完整。
  final int checksum;

  /// worker 收到的字节数。
  final int length;

  /// 附注，说明这次方案的内存行为。
  final String note;
}

/// worker 回包的内容。
class _WorkerReply {
  const _WorkerReply({
    required this.recvAt,
    required this.checksum,
    required this.length,
  });

  /// worker 收到消息时的微秒时间戳，用来算端到端耗时。
  final int recvAt;

  /// 抽样校验和。
  final int checksum;

  /// 收到的字节数。
  final int length;
}

/// worker Isolate 的入口，必须是顶层函数。
void _isolateWorker(SendPort mainSend) {
  final ReceivePort port = ReceivePort();
  mainSend.send(port.sendPort);

  port.listen((Object? message) {
    final Map<String, Object?> msg = (message! as Map).cast<String, Object?>();
    // 收到就记时间，后面的校验和计算不算进传输耗时。
    final int recvAt = DateTime.now().microsecondsSinceEpoch;

    final Object? payload = msg['payload'];
    final Uint8List bytes = payload is TransferableTypedData
        ? payload.materialize().asUint8List()
        : payload! as Uint8List;

    // 每 4KB 抽样一个字节，避免全量遍历把传输耗时淹没。
    int sum = 0;
    for (int i = 0; i < bytes.length; i += 4096) {
      sum = (sum + bytes[i]) & 0xFFFFFFFF;
    }

    mainSend.send(<String, Object?>{
      'seq': msg['seq'],
      'recvAt': recvAt,
      'checksum': sum,
      'length': bytes.length,
    });
  });
}

/// 一个方案的结果卡片。
class _ResultCard extends StatelessWidget {
  const _ResultCard({
    required this.title,
    required this.subtitle,
    required this.result,
    required this.accent,
  });

  final String title;
  final String subtitle;
  final _RunResult result;
  final Color accent;

  static String _fmt(int micros) {
    if (micros < 1000) return '$micros µs';
    return '${(micros / 1000).toStringAsFixed(1)} ms';
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text(title,
                style: theme.textTheme.titleMedium
                    ?.copyWith(color: accent, fontWeight: FontWeight.w600)),
            const SizedBox(height: 2),
            Text(subtitle, style: theme.textTheme.bodySmall),
            const SizedBox(height: 12),
            _Row(label: '构造 payload', value: _fmt(result.buildMicros)),
            _Row(label: 'send 本身', value: _fmt(result.sendMicros)),
            _Row(label: '到 worker 收到', value: _fmt(result.transferMicros)),
            const Divider(height: 20),
            _Row(label: '字节数', value: '${result.length}'),
            _Row(label: '校验和', value: '${result.checksum}'),
            const SizedBox(height: 8),
            Text(result.note, style: theme.textTheme.bodySmall),
          ],
        ),
      ),
    );
  }
}

/// 结果卡片里的一行「标签 — 值」。
class _Row extends StatelessWidget {
  const _Row({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: <Widget>[
          Text(label, style: theme.textTheme.bodyMedium),
          Text(
            value,
            style: theme.textTheme.bodyMedium
                ?.copyWith(fontFeatures: const <FontFeature>[FontFeature.tabularFigures()]),
          ),
        ],
      ),
    );
  }
}
