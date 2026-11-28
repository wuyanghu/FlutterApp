import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

/// 题 1 的可复现 demo：掉帧 + 内存上涨，是不是同一个根因？
///
/// 两个独立开关对应两个独立根因：
/// - 「每帧制造 churn」：每帧批量 new 短命对象 → 新生代复制 GC 频繁触发，
///   GC 在主 Isolate 上执行，直接吃掉帧预算 → 掉帧；但垃圾活不长，RSS 不持续上涨。
/// - 「模拟泄漏」：每帧往静态集合里塞一块内存，对象一直可达 → RSS 阶梯式上涨；
///   但它不制造分配压力，帧条基本不变。
///
/// 两个开关同开，就能复现「掉帧 + 内存涨同时出现但根因独立」——
/// 这正是题 1 要验证的：同源判断靠对时间线，不是把两个现象捆在一起修。
class GcJankPage extends StatefulWidget {
  const GcJankPage({Key? key}) : super(key: key);

  @override
  State<GcJankPage> createState() => _GcJankPageState();
}

class _GcJankPageState extends State<GcJankPage>
    with SingleTickerProviderStateMixin {
  static const double _budgetMs = 16.67;

  late final Ticker _ticker;

  /// 最近 150 帧的 totalSpan（毫秒），驱动曲线和统计。
  final List<double> _frameMs = <double>[];

  bool _churnOn = false;
  bool _leakOn = false;
  int _churnCount = 50000;
  int _slowTotal = 0;
  int _leakBytes = 0;

  /// 泄漏容器：static 生命周期 = 页面退出也不释放，想要复现「关了页面 RSS 还在」
  /// 就靠它；Reset 按钮清空。
  static final List<Uint8List> _leakBag = <Uint8List>[];

  @override
  void initState() {
    super.initState();
    SchedulerBinding.instance.addTimingsCallback(_onTimings);
    // 每帧都 setState，保证即使不开开关也有稳定的帧流作对照基线
    _ticker = createTicker(_onTick)..start();
  }

  void _onTimings(List<FrameTiming> timings) {
    for (final FrameTiming t in timings) {
      final double ms = t.totalSpan.inMicroseconds / 1000;
      _frameMs.add(ms);
      if (_frameMs.length > 150) {
        _frameMs.removeAt(0);
      }
      if (ms > _budgetMs) {
        _slowTotal++;
      }
    }
  }

  void _onTick(Duration elapsed) {
    if (_churnOn) {
      // 分配后立刻丢弃：对象全部短命，专门喂新生代 GC
      final List<_Churn> junk =
          List<_Churn>.generate(_churnCount, (int i) => _Churn(i, i * 0.5));
      if (junk.isEmpty) return;
    }
    if (_leakOn) {
      const int bytesPerFrame = 64 * 1024;
      _leakBag.add(Uint8List(bytesPerFrame));
      _leakBytes += bytesPerFrame;
    }
    setState(() {});
  }

  @override
  void dispose() {
    _ticker.dispose();
    SchedulerBinding.instance.removeTimingsCallback(_onTimings);
    super.dispose();
  }

  double get _avgMs {
    if (_frameMs.isEmpty) return 0;
    final int n = _frameMs.length < 60 ? _frameMs.length : 60;
    double sum = 0;
    for (int i = _frameMs.length - n; i < _frameMs.length; i++) {
      sum += _frameMs[i];
    }
    return sum / n;
  }

  String get _rssText {
    final double mb = ProcessInfo.currentRss / (1024 * 1024);
    return '${mb.toStringAsFixed(1)} MB';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('GC 压力 vs 泄漏 · 对时间线')),
      body: ListView(
        padding: const EdgeInsets.all(12),
        children: <Widget>[
          _buildSwitches(),
          const SizedBox(height: 12),
          _buildStats(),
          const SizedBox(height: 12),
          _buildSparkline(),
          const SizedBox(height: 12),
          _buildGuide(),
        ],
      ),
    );
  }

  Widget _buildSwitches() {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          children: <Widget>[
            SwitchListTile(
              title: const Text('每帧制造 churn（短命对象高频分配）'),
              subtitle: Text('每帧 new $_churnCount 个小对象，用完即弃'),
              value: _churnOn,
              onChanged: (bool v) => setState(() => _churnOn = v),
            ),
            Slider(
              value: _churnCount.toDouble(),
              min: 10000,
              max: 200000,
              divisions: 19,
              label: '$_churnCount',
              onChanged: (double v) => setState(() => _churnCount = v.toInt()),
            ),
            SwitchListTile(
              title: const Text('模拟泄漏（内存阶梯上涨）'),
              subtitle:
                  Text('每帧塞 64KB 进静态集合，累计 ${(_leakBytes / 1048576).toStringAsFixed(1)} MB'),
              value: _leakOn,
              onChanged: (bool v) => setState(() => _leakOn = v),
            ),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                onPressed: () => setState(() {
                  _leakBag.clear();
                  _leakBytes = 0;
                  _slowTotal = 0;
                }),
                child: const Text('Reset 泄漏与统计'),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildStats() {
    TextStyle style = Theme.of(context).textTheme.bodyLarge!;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceAround,
          children: <Widget>[
            _stat('近 60 帧均值', '${_avgMs.toStringAsFixed(1)} ms', style),
            _stat('超预算帧', '$_slowTotal', style),
            _stat('当前 RSS', _rssText, style),
          ],
        ),
      ),
    );
  }

  Widget _stat(String label, String value, TextStyle style) {
    return Column(
      children: <Widget>[
        Text(label, style: Theme.of(context).textTheme.bodySmall),
        const SizedBox(height: 4),
        Text(value, style: style),
      ],
    );
  }

  Widget _buildSparkline() {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            const Text('帧耗时曲线（近 150 帧）'),
            const SizedBox(height: 8),
            SizedBox(
              height: 120,
              width: double.infinity,
              child: CustomPaint(painter: _FramePainter(_frameMs, _budgetMs)),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildGuide() {
    return Card(
      color: Colors.blueGrey.shade50,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: const <Widget>[
            Text('验证要点（对应题 1 的口径）', style: TextStyle(fontWeight: FontWeight.bold)),
            SizedBox(height: 8),
            Text('1. 只开 churn：帧曲线变红、超预算帧上涨，RSS 只波动不爬升——'
                '掉帧根因是 GC 压力，不是泄漏。DevTools Performance 的 UI 线程轨道上'
                '能看到 GC 块与红帧对齐（profile 模式下最清晰）。\n'
                '2. 只开泄漏：RSS 阶梯上涨，帧曲线基本全绿——「内存涨导致掉帧」不成立，'
                '两个信号根因独立。\n'
                '3. 两个都开：掉帧 + 内存涨同时出现，但各修各的。'
                '同源判定靠曲线对齐，不是把两个现象捆在一起。'),
            SizedBox(height: 8),
            Text('注：120Hz 设备帧预算是 8.33ms，红线仍按 60Hz 的 16.67ms 画，'
                '看相对变化即可。建议 profile 模式跑，debug 的 assert 和 JIT 会放大噪声。',
                style: TextStyle(fontSize: 12, color: Colors.black54)),
          ],
        ),
      ),
    );
  }
}

/// churn 的载体对象：字段占住内存，防止被当成无状态小对象。
class _Churn {
  _Churn(this.a, this.b);
  final int a;
  final double b;
}

/// 帧耗时柱状曲线：超预算的帧画红，其余画绿；预算线画一条横杠。
class _FramePainter extends CustomPainter {
  _FramePainter(this.frameMs, this.budgetMs);

  final List<double> frameMs;
  final double budgetMs;

  @override
  void paint(Canvas canvas, Size size) {
    if (frameMs.isEmpty) return;

    double maxMs = budgetMs * 2;
    for (final double v in frameMs) {
      if (v > maxMs) maxMs = v;
    }

    final double barW = size.width / frameMs.length;
    final Paint p = Paint();
    for (int i = 0; i < frameMs.length; i++) {
      final double v = frameMs[i];
      final double h = (v / maxMs) * size.height;
      p.color = v > budgetMs ? Colors.red.shade400 : Colors.green.shade400;
      canvas.drawRect(
        Rect.fromLTWH(i * barW, size.height - h, barW * 0.8, h),
        p,
      );
    }

    final double budgetY = size.height - (budgetMs / maxMs) * size.height;
    final Paint budget = Paint()
      ..color = Colors.black45
      ..strokeWidth = 1;
    canvas.drawLine(Offset(0, budgetY), Offset(size.width, budgetY), budget);
  }

  @override
  bool shouldRepaint(_FramePainter oldDelegate) => true;
}
