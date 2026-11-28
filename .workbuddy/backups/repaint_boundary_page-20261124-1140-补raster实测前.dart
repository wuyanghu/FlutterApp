import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';

/// RepaintBoundary 的四方对比 demo。
///
/// 四个场景都放同一块「静态重内容」+ 一个每帧刷新的动画，只改边界怎么加：
/// - A 不加边界：静态内容和动画共用一个 Layer，动画每帧脏 → 静态内容跟着每帧 paint
/// - B 边界包静态：静态内容独占 Layer，动画在外 → 缓存命中，paint 次数不涨
/// - C 边界包两者：加错位置，动画脏 → 整层重绘，静态内容跟着 paint
/// - D 边界包动画：动画独占 Layer，脏截在里面 → 外层静态内容不重绘
///
/// 看 HUD 里四个计数器的每秒增量就能分清「缓存」和「脏截断」是两件事：
/// B 和 D 都不涨，但 B 靠缓存、D 靠隔离；C 涨，是因为包错了范围。
class RepaintBoundaryPage extends StatefulWidget {
  const RepaintBoundaryPage({Key? key}) : super(key: key);

  @override
  State<RepaintBoundaryPage> createState() => _RepaintBoundaryPageState();
}

class _RepaintBoundaryPageState extends State<RepaintBoundaryPage> {
  /// A 场景静态内容的 paint 次数。
  final ValueNotifier<int> _plainCount = ValueNotifier<int>(0);

  /// B 场景静态内容的 paint 次数。
  final ValueNotifier<int> _isolatedStaticCount = ValueNotifier<int>(0);

  /// C 场景静态内容的 paint 次数。
  final ValueNotifier<int> _wrongScopeCount = ValueNotifier<int>(0);

  /// D 场景静态内容的 paint 次数。
  final ValueNotifier<int> _isolatedAnimCount = ValueNotifier<int>(0);

  /// 上一次采样时四个计数器的值，用来算每秒增量。
  List<int> _lastSample = <int>[0, 0, 0, 0];

  /// 当前每秒增量，由定时器更新。
  List<int> _rates = <int>[0, 0, 0, 0];

  /// 动画开关：关掉后四个场景都不产生脏，作为基线。
  bool _running = true;

  /// Repaint Rainbow 开关：开启后重绘区域会闪彩色框，肉眼可见范围。
  bool _rainbow = false;

  /// 每秒采样一次计数，避免 HUD 自己每帧 setState 干扰测量。
  Timer? _sampleTimer;

  @override
  void initState() {
    super.initState();
    _sampleTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      final List<int> now = <int>[
        _plainCount.value,
        _isolatedStaticCount.value,
        _wrongScopeCount.value,
        _isolatedAnimCount.value,
      ];
      if (!mounted) {
        return;
      }
      setState(() {
        _rates = <int>[
          now[0] - _lastSample[0],
          now[1] - _lastSample[1],
          now[2] - _lastSample[2],
          now[3] - _lastSample[3],
        ];
        _lastSample = now;
      });
    });
  }

  @override
  void dispose() {
    _sampleTimer?.cancel();
    // 页面退出要还原全局 flag，否则后续页面也带着彩框。
    debugRepaintRainbowEnabled = false;
    _plainCount.dispose();
    _isolatedStaticCount.dispose();
    _wrongScopeCount.dispose();
    _isolatedAnimCount.dispose();
    super.dispose();
  }

  void _reset() {
    _plainCount.value = 0;
    _isolatedStaticCount.value = 0;
    _wrongScopeCount.value = 0;
    _isolatedAnimCount.value = 0;
    _lastSample = <int>[0, 0, 0, 0];
    setState(() => _rates = <int>[0, 0, 0, 0]);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('RepaintBoundary · 四种加法的对比'),
        actions: <Widget>[
          IconButton(
            icon: Icon(_running ? Icons.pause : Icons.play_arrow),
            tooltip: _running ? '暂停动画' : '开启动画',
            onPressed: () => setState(() => _running = !_running),
          ),
          IconButton(
            icon: const Icon(Icons.refresh),
            tooltip: '重置计数',
            onPressed: _reset,
          ),
          IconButton(
            icon: Icon(_rainbow ? Icons.visibility : Icons.visibility_off),
            tooltip: 'Repaint Rainbow',
            onPressed: () {
              setState(() => _rainbow = !_rainbow);
              debugRepaintRainbowEnabled = _rainbow;
            },
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(12),
        children: <Widget>[
          _Hud(rates: _rates, running: _running),
          const SizedBox(height: 8),
          _Scenario(
            tag: 'A',
            title: '不加边界',
            hint: '静态内容和动画共用一个 Layer，动画每帧脏 → 静态内容跟着重绘',
            rate: _rates[0],
            expected: '每秒涨',
            child: Stack(
              children: <Widget>[
                _StaticBlock(counter: _plainCount),
                _AnimationDriver(running: _running),
              ],
            ),
          ),
          _Scenario(
            tag: 'B',
            title: '边界包静态内容',
            hint: '静态内容独占 Layer，动画在外 → 内容没变，缓存命中',
            rate: _rates[1],
            expected: '不涨（缓存）',
            child: Stack(
              children: <Widget>[
                RepaintBoundary(
                  child: _StaticBlock(counter: _isolatedStaticCount),
                ),
                _AnimationDriver(running: _running),
              ],
            ),
          ),
          _Scenario(
            tag: 'C',
            title: '边界包住两者（包错）',
            hint: '变化源和静态内容裹在同一层，任一节点脏 → 整层重绘',
            rate: _rates[2],
            expected: '每秒涨',
            child: RepaintBoundary(
              child: Stack(
                children: <Widget>[
                  _StaticBlock(counter: _wrongScopeCount),
                  _AnimationDriver(running: _running),
                ],
              ),
            ),
          ),
          _Scenario(
            tag: 'D',
            title: '边界只包动画',
            hint: '脏被截在动画那层，外层静态内容不重绘——高频变化废的是缓存，不是隔离',
            rate: _rates[3],
            expected: '不涨（隔离）',
            child: Stack(
              children: <Widget>[
                _StaticBlock(counter: _isolatedAnimCount),
                RepaintBoundary(child: _AnimationDriver(running: _running)),
              ],
            ),
          ),
          const SizedBox(height: 12),
          const Text(
            '注：B 和 D 计数都不涨，但原因不同——B 靠缓存复用，D 靠脏截断。'
            '打开右上角眼睛图标可以肉眼看到哪些区域在重绘。',
            style: TextStyle(fontSize: 12, color: Colors.grey),
          ),
        ],
      ),
    );
  }
}

/// 顶部读数面板：每个场景每秒的 paint 增量。
class _Hud extends StatelessWidget {
  const _Hud({required this.rates, required this.running});

  /// 四个场景的每秒增量。
  final List<int> rates;

  /// 动画是否在跑，关掉时读数应为 0。
  final bool running;

  @override
  Widget build(BuildContext context) {
    return Card(
      color: running ? Colors.blue.shade50 : Colors.grey.shade200,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text(
              running ? '动画运行中 · 每秒 paint 增量' : '已暂停 · 读数应归零',
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceAround,
              children: <Widget>[
                for (int i = 0; i < 4; i++)
                  Column(
                    children: <Widget>[
                      Text('ABCD'[i], style: const TextStyle(fontSize: 11)),
                      Text(
                        '${rates[i]}',
                        style: TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.bold,
                          color: rates[i] > 0 ? Colors.red : Colors.green,
                        ),
                      ),
                    ],
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// 单个场景的卡片：标题、说明、预期、实际读数和画面。
class _Scenario extends StatelessWidget {
  const _Scenario({
    required this.tag,
    required this.title,
    required this.hint,
    required this.rate,
    required this.expected,
    required this.child,
  });

  /// 场景编号 A/B/C/D。
  final String tag;

  /// 场景标题。
  final String title;

  /// 这一档边界怎么加、为什么。
  final String hint;

  /// 当前每秒 paint 增量。
  final int rate;

  /// 理论预期，用来对照实测。
  final String expected;

  /// 场景画面：静态块 + 动画，按场景决定是否包边界。
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          ListTile(
            leading: CircleAvatar(child: Text(tag)),
            title: Text(title),
            subtitle: Text(hint),
            trailing: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.end,
              children: <Widget>[
                Text('预期：$expected', style: const TextStyle(fontSize: 11)),
                Text('实测：$rate/s', style: const TextStyle(fontSize: 11)),
              ],
            ),
          ),
          SizedBox(height: 96, child: child),
        ],
      ),
    );
  }
}

/// 模拟「昂贵但不变」的静态内容：铺满的密集网格。
///
/// 外层套 [_PaintCounter]，每次这个 RenderObject 被 paint 就记一次数。
class _StaticBlock extends StatelessWidget {
  const _StaticBlock({required this.counter});

  /// 记录本块被 paint 的次数。
  final ValueNotifier<int> counter;

  @override
  Widget build(BuildContext context) {
    return _PaintCounter(
      counter: counter,
      child: Stack(
        children: <Widget>[
          Positioned.fill(child: CustomPaint(painter: const _GridPainter())),
          const Positioned(
            left: 8,
            bottom: 4,
            child: Text(
              '静态重内容',
              style: TextStyle(fontSize: 11, color: Colors.grey),
            ),
          ),
        ],
      ),
    );
  }
}

/// 每帧刷新的动画：一个旋转的小方块，只 setState 自己。
class _AnimationDriver extends StatefulWidget {
  const _AnimationDriver({required this.running});

  /// 关掉后 ticker 仍在跑但不 setState，作为零脏基线。
  final bool running;

  @override
  State<_AnimationDriver> createState() => _AnimationDriverState();
}

class _AnimationDriverState extends State<_AnimationDriver>
    with SingleTickerProviderStateMixin {
  /// 驱动旋转的时钟。
  late final Ticker _ticker;

  /// 当前旋转角度。
  double _angle = 0;

  @override
  void initState() {
    super.initState();
    _ticker = createTicker((Duration elapsed) {
      if (!widget.running) {
        return;
      }
      setState(() => _angle = elapsed.inMilliseconds / 300);
    })..start();
  }

  @override
  void dispose() {
    _ticker.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Positioned(
      right: 12,
      top: 12,
      child: IgnorePointer(
        child: Transform.rotate(
          angle: _angle,
          child: Container(
            width: 36,
            height: 36,
            color: Colors.orange,
            child: const Center(
              child: Text('动', style: TextStyle(fontSize: 12)),
            ),
          ),
        ),
      ),
    );
  }
}

/// 把子树的 paint 次数记到外部计数器。
class _PaintCounter extends SingleChildRenderObjectWidget {
  const _PaintCounter({required this.counter, required Widget child})
      : super(child: child);

  /// 外部传入的计数器，paint 时 +1。
  final ValueNotifier<int> counter;

  @override
  RenderObject createRenderObject(BuildContext context) {
    return _RenderPaintCounter(counter: counter);
  }

  @override
  void updateRenderObject(
    BuildContext context,
    covariant _RenderPaintCounter renderObject,
  ) {
    renderObject.counter = counter;
  }
}

class _RenderPaintCounter extends RenderProxyBox {
  _RenderPaintCounter({required ValueNotifier<int> counter})
      : _counter = counter;

  /// 计数目标，更新时只需重画自己。
  ValueNotifier<int> _counter;

  set counter(ValueNotifier<int> value) {
    if (value == _counter) {
      return;
    }
    _counter = value;
    markNeedsPaint();
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    _counter.value++;
    super.paint(context, offset);
  }
}

/// 密集网格：内容固定，shouldRepaint 恒 false，所以重绘成本集中在 raster。
class _GridPainter extends CustomPainter {
  const _GridPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final Paint paint = Paint()
      ..color = Colors.teal.withValues(alpha: 0.35)
      ..strokeWidth = 1;
    for (double x = 0; x < size.width; x += 8) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), paint);
    }
    for (double y = 0; y < size.height; y += 8) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), paint);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
