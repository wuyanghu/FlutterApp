import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';

/// RepaintBoundary 的四方对比 + 帧耗时实测 demo。
///
/// 两种模式，看的东西不一样：
/// - **四方对比**：A/B/C/D 四块并排同屏跑，数 paint 次数谁涨谁不涨
/// - **单场景测量**：只渲染一块并铺满宽度，用 `addTimingsCallback` 采
///   `rasterDuration`。四块同屏时光栅化耗时是一整屏的，没法归到某一块上
///
/// 四个场景都放同一块「静态重内容」+ 一个每帧刷新的动画，只改边界怎么加：
/// - A 不加边界：共用一个 Layer，动画每帧脏 → 静态内容跟着每帧 paint
/// - B 边界包静态：静态内容独占 Layer，动画在外 → 缓存命中
/// - C 边界包两者：加错位置，动画脏 → 整层重绘
/// - D 边界包动画：脏截在动画那层，外层静态内容不重绘
///
/// B 和 D 的 paint 增量都不涨，但原因不同：B 靠缓存复用，D 靠脏截断。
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

  /// 当前每秒 paint 增量，由定时器按秒刷新。
  List<int> _rates = <int>[0, 0, 0, 0];

  /// 动画开关：关掉后四个场景都不产生脏，作为零脏基线。
  bool _running = true;

  /// 是否在单场景测量模式。四块同屏时帧耗时无法归因，要测数就得切开看。
  bool _single = false;

  /// 单场景模式下选中的场景下标，0..3 对应 A..D。
  int _singleIndex = 0;

  /// 静态内容是否铺满整个场景区。缩成小块可以验证「图层面积小、边界白加」。
  bool _fullBleed = true;

  /// Repaint Rainbow：重绘区域闪彩框，只给范围不给数字。
  bool _rainbow = false;

  /// 层边界：看清边界到底切出了几层。
  bool _layerBorders = false;

  /// 把每个 RenderObject 的 paint 打进 timeline，在 DevTools 里数片段。
  bool _profilePaints = false;

  /// 本采样窗口内每帧的 UI 线程耗时（微秒）。
  final List<int> _uiSamples = <int>[];

  /// 本采样窗口内每帧的 Raster 线程耗时（微秒）。
  final List<int> _rasterSamples = <int>[];

  /// 上一个窗口算出的帧耗时统计，没采到样本时为 null。
  _FrameStats? _stats;

  /// 每秒采样一次，避免 HUD 自己每帧 setState 反过来干扰测量。
  Timer? _sampleTimer;

  @override
  void initState() {
    super.initState();
    SchedulerBinding.instance.addTimingsCallback(_onTimings);
    _sampleTimer = Timer.periodic(const Duration(seconds: 1), (_) => _tick());
  }

  @override
  void dispose() {
    _sampleTimer?.cancel();
    SchedulerBinding.instance.removeTimingsCallback(_onTimings);
    // 三个都是全局 flag，退出页面必须还原，否则后面所有页面都带着彩框。
    debugRepaintRainbowEnabled = false;
    debugPaintLayerBordersEnabled = false;
    debugProfilePaintsEnabled = false;
    _plainCount.dispose();
    _isolatedStaticCount.dispose();
    _wrongScopeCount.dispose();
    _isolatedAnimCount.dispose();
    super.dispose();
  }

  /// 收每帧的 UI / Raster 耗时。回调给的是一个批次，可能一次好几帧。
  void _onTimings(List<FrameTiming> timings) {
    for (final FrameTiming timing in timings) {
      _uiSamples.add(timing.buildDuration.inMicroseconds);
      _rasterSamples.add(timing.rasterDuration.inMicroseconds);
    }
    // 卡顿时一帧回调能带回很多条，裁掉旧的防止数组无限长。
    if (_rasterSamples.length > 600) {
      _rasterSamples.removeRange(0, _rasterSamples.length - 600);
    }
    if (_uiSamples.length > 600) {
      _uiSamples.removeRange(0, _uiSamples.length - 600);
    }
  }

  /// 每秒算一次增量与帧耗时统计，然后清空样本进入下一个窗口。
  void _tick() {
    if (!mounted) {
      return;
    }
    final List<int> now = <int>[
      _plainCount.value,
      _isolatedStaticCount.value,
      _wrongScopeCount.value,
      _isolatedAnimCount.value,
    ];
    final _FrameStats? stats = _rasterSamples.isEmpty
        ? null
        : _FrameStats.from(_uiSamples, _rasterSamples);
    _uiSamples.clear();
    _rasterSamples.clear();

    setState(() {
      _rates = <int>[
        now[0] - _lastSample[0],
        now[1] - _lastSample[1],
        now[2] - _lastSample[2],
        now[3] - _lastSample[3],
      ];
      _lastSample = now;
      _stats = stats;
    });
  }

  /// 场景下标取对应的计数器。
  ValueNotifier<int> _counterFor(int index) {
    switch (index) {
      case 0:
        return _plainCount;
      case 1:
        return _isolatedStaticCount;
      case 2:
        return _wrongScopeCount;
      default:
        return _isolatedAnimCount;
    }
  }

  /// 计数、样本、统计一起清空，换场景时用，避免两个场景的数混在一个窗口里。
  void _reset() {
    _plainCount.value = 0;
    _isolatedStaticCount.value = 0;
    _wrongScopeCount.value = 0;
    _isolatedAnimCount.value = 0;
    _lastSample = <int>[0, 0, 0, 0];
    _uiSamples.clear();
    _rasterSamples.clear();
    setState(() {
      _rates = <int>[0, 0, 0, 0];
      _stats = null;
    });
  }

  /// 按场景编号拼画面：A 无边界 / B 包静态 / C 包两者 / D 包动画。
  Widget _scene(int index, {required bool single}) {
    final ValueNotifier<int> counter = _counterFor(index);
    final Widget block = _StaticBlock(counter: counter);
    final bool smallLayer = single && !_fullBleed;

    final Widget blockPlaced = smallLayer
        ? Positioned(
            left: 0,
            top: 0,
            width: 140,
            height: 140,
            child: block,
          )
        : Positioned.fill(child: block);

    // B 要把边界套在静态内容外面，Positioned 必须是 Stack 的直接子节点，
    // 所以这里得单独拼一份，不能在外层再包 RepaintBoundary。
    final Widget blockWithBoundary = smallLayer
        ? Positioned(
            left: 0,
            top: 0,
            width: 140,
            height: 140,
            child: RepaintBoundary(child: block),
          )
        : Positioned.fill(child: RepaintBoundary(child: block));

    final Widget anim = _AnimationDriver(running: _running);
    final Widget animPlaced = Positioned(right: 12, top: 12, child: anim);
    final Widget animWithBoundary = Positioned(
      right: 12,
      top: 12,
      child: RepaintBoundary(child: anim),
    );

    switch (index) {
      case 0:
        return Stack(children: <Widget>[blockPlaced, animPlaced]);
      case 1:
        return Stack(children: <Widget>[blockWithBoundary, animPlaced]);
      case 2:
        // 边界包住两者：范围画大了，任一节点脏都整层重绘。
        return RepaintBoundary(
          child: Stack(children: <Widget>[blockPlaced, animPlaced]),
        );
      default:
        return Stack(children: <Widget>[blockPlaced, animWithBoundary]);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('RepaintBoundary'),
        actions: <Widget>[
          IconButton(
            tooltip: '清零计数与样本',
            icon: const Icon(Icons.refresh),
            onPressed: _reset,
          ),
          IconButton(
            tooltip: _running ? '暂停动画（看零脏基线）' : '继续动画',
            icon: Icon(_running ? Icons.pause : Icons.play_arrow),
            onPressed: () => setState(() => _running = !_running),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 32),
        children: <Widget>[
          SegmentedButton<bool>(
            segments: const <ButtonSegment<bool>>[
              ButtonSegment<bool>(
                value: false,
                label: Text('四方对比'),
                icon: Icon(Icons.grid_view),
              ),
              ButtonSegment<bool>(
                value: true,
                label: Text('单场景测量'),
                icon: Icon(Icons.speed),
              ),
            ],
            selected: <bool>{_single},
            onSelectionChanged: (Set<bool> value) {
              setState(() {
                _single = value.first;
                _stats = null;
              });
              _reset();
            },
          ),
          const SizedBox(height: 12),
          if (!_single) ..._buildCompare() else ..._buildSingle(),
          const SizedBox(height: 12),
          _DebugPanel(
            rainbow: _rainbow,
            layerBorders: _layerBorders,
            profilePaints: _profilePaints,
            onRainbow: (bool v) {
              setState(() {
                _rainbow = v;
                debugRepaintRainbowEnabled = v;
              });
            },
            onLayerBorders: (bool v) {
              setState(() {
                _layerBorders = v;
                debugPaintLayerBordersEnabled = v;
              });
            },
            onProfilePaints: (bool v) {
              setState(() {
                _profilePaints = v;
                debugProfilePaintsEnabled = v;
              });
            },
          ),
        ],
      ),
    );
  }

  /// 四方对比：四块同屏，只数 paint 次数。
  List<Widget> _buildCompare() {
    return <Widget>[
      _Hud(rates: _rates, running: _running),
      const SizedBox(height: 8),
      for (int i = 0; i < 4; i++) ...<Widget>[
        _Scenario(
          tag: 'ABCD'[i],
          title: _titles[i],
          hint: _hints[i],
          rate: _rates[i],
          expected: _expected[i],
          child: _scene(i, single: false),
        ),
        const SizedBox(height: 4),
      ],
      const Padding(
        padding: EdgeInsets.symmetric(horizontal: 4, vertical: 8),
        child: Text(
          '注：B 和 D 计数都不涨，但原因不同——B 靠缓存复用，D 靠脏截断。'
          '计数只能证明「没被卷进重录」，省不省时间要切到单场景测量看 Raster。',
          style: TextStyle(fontSize: 12, color: Colors.grey),
        ),
      ),
    ];
  }

  /// 单场景测量：只渲染一块，paint 次数和帧耗时都能归因到它身上。
  List<Widget> _buildSingle() {
    return <Widget>[
      Wrap(
        spacing: 8,
        children: <Widget>[
          for (int i = 0; i < 4; i++)
            ChoiceChip(
              label: Text('${'ABCD'[i]} · ${_shortTitles[i]}'),
              selected: _singleIndex == i,
              onSelected: (bool selected) {
                if (!selected) {
                  return;
                }
                setState(() {
                  _singleIndex = i;
                  _stats = null;
                });
                _reset();
              },
            ),
        ],
      ),
      const SizedBox(height: 10),
      SizedBox(
        height: 260,
        child: Card(
          clipBehavior: Clip.antiAlias,
          child: _scene(_singleIndex, single: true),
        ),
      ),
      const SizedBox(height: 10),
      Row(
        children: <Widget>[
          const Text('图层大小：', style: TextStyle(fontSize: 13)),
          Switch(
            value: _fullBleed,
            onChanged: (bool v) => setState(() => _fullBleed = v),
          ),
          Text(
            _fullBleed ? '铺满（大图层）' : '140×140（小图层）',
            style: const TextStyle(fontSize: 13),
          ),
        ],
      ),
      const Padding(
        padding: EdgeInsets.only(left: 4, bottom: 8),
        child: Text(
          '把图层缩到 140×140 再看一次：小图层上边界基本白加——缓存有面积和复杂度'
          '门槛，够不上就完全不缓存，反而多一层合成开销。',
          style: TextStyle(fontSize: 12, color: Colors.grey),
        ),
      ),
      _StatsPanel(
        stats: _stats,
        paintRate: _rates[_singleIndex],
        tag: 'ABCD'[_singleIndex],
      ),
    ];
  }

  /// 四个场景的标题，两个模式共用。
  static const List<String> _titles = <String>[
    '不加边界',
    '边界包静态内容',
    '边界包住两者（包错）',
    '边界只包动画',
  ];

  /// ChoiceChip 上用的短标题。
  static const List<String> _shortTitles = <String>[
    '无边界',
    '包静态',
    '包两者',
    '包动画',
  ];

  /// 每个场景边界怎么加、为什么这么加。
  static const List<String> _hints = <String>[
    '静态内容和动画共用一个 Layer，动画每帧脏 → 静态内容跟着重绘',
    '静态内容独占 Layer，动画在外 → 内容没变，缓存命中',
    '变化源和静态内容裹在同一层，任一节点脏 → 整层重绘',
    '脏被截在动画那层，外层静态内容不重绘',
  ];

  /// 理论预期，用来对照实测。
  static const List<String> _expected = <String>[
    '每秒涨',
    '不涨（缓存）',
    '每秒涨',
    '不涨（隔离）',
  ];
}

/// 一个采样窗口内的帧耗时统计，单位都是微秒。
class _FrameStats {
  const _FrameStats({
    required this.uiAvg,
    required this.rasterAvg,
    required this.rasterP50,
    required this.rasterP90,
    required this.frames,
  });

  /// 从原始样本算平均值与分位数。
  factory _FrameStats.from(List<int> ui, List<int> raster) {
    final List<int> sortedRaster = List<int>.of(raster)..sort();
    final List<int> sortedUi = List<int>.of(ui)..sort();
    return _FrameStats(
      uiAvg: _avg(sortedUi),
      rasterAvg: _avg(sortedRaster),
      rasterP50: _percentile(sortedRaster, 0.5),
      rasterP90: _percentile(sortedRaster, 0.9),
      frames: sortedRaster.length,
    );
  }

  /// UI 线程平均耗时：build + layout + paint 都算在这里。
  final double uiAvg;

  /// Raster 线程平均耗时。
  final double rasterAvg;

  /// Raster 耗时中位数，比平均更抗偶发卡顿干扰。
  final double rasterP50;

  /// Raster 耗时 P90，看抖动。
  final double rasterP90;

  /// 本窗口采到的帧数，60Hz 下 1 秒约 60。
  final int frames;

  static double _avg(List<int> sorted) {
    if (sorted.isEmpty) {
      return 0;
    }
    int sum = 0;
    for (final int v in sorted) {
      sum += v;
    }
    return sum / sorted.length;
  }

  static double _percentile(List<int> sorted, double p) {
    if (sorted.isEmpty) {
      return 0;
    }
    final int index = ((sorted.length - 1) * p).round();
    return sorted[index].toDouble();
  }
}

/// 帧耗时读数面板。只有单场景模式下数值才有意义，所以只在那边出现。
class _StatsPanel extends StatelessWidget {
  const _StatsPanel({
    required this.stats,
    required this.paintRate,
    required this.tag,
  });

  /// 上一窗口的统计，刚开始跑时为空。
  final _FrameStats? stats;

  /// 当前场景静态块每秒被 paint 的次数。
  final int paintRate;

  /// 当前场景编号，显示在标题上。
  final String tag;

  static String _ms(double micros) => '${(micros / 1000).toStringAsFixed(2)} ms';

  @override
  Widget build(BuildContext context) {
    final _FrameStats? data = stats;
    return Card(
      color: Theme.of(context).colorScheme.surfaceContainerHighest,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text(
              '场景 $tag · 上一秒读数',
              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
            ),
            const SizedBox(height: 8),
            if (data == null)
              const Text('还没采到帧，等一秒……', style: TextStyle(fontSize: 12))
            else ...<Widget>[
              _StatRow(label: 'UI 线程 平均', value: _ms(data.uiAvg)),
              _StatRow(label: 'Raster 平均', value: _ms(data.rasterAvg)),
              _StatRow(label: 'Raster P50', value: _ms(data.rasterP50)),
              _StatRow(label: 'Raster P90', value: _ms(data.rasterP90)),
              _StatRow(label: '采样帧数', value: '${data.frames}'),
            ],
            const Divider(height: 16),
            _StatRow(label: '静态块 paint 增量', value: '$paintRate /s'),
            const SizedBox(height: 6),
            const Text(
              '换个场景再跑一次，比 Raster P50：掉下来才算真省钱。'
              'debug 模式的绝对值偏大，只看相对差。',
              style: TextStyle(fontSize: 11, color: Colors.grey),
            ),
          ],
        ),
      ),
    );
  }
}

/// 读数面板里的一行「标签 — 值」。
class _StatRow extends StatelessWidget {
  const _StatRow({required this.label, required this.value});

  /// 左侧标签。
  final String label;

  /// 右侧读数值。
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: <Widget>[
          Text(label, style: const TextStyle(fontSize: 12)),
          Text(
            value,
            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w500),
          ),
        ],
      ),
    );
  }
}

/// 三个调试开关，对应 Flutter 自带的三套观察手段。
class _DebugPanel extends StatelessWidget {
  const _DebugPanel({
    required this.rainbow,
    required this.layerBorders,
    required this.profilePaints,
    required this.onRainbow,
    required this.onLayerBorders,
    required this.onProfilePaints,
  });

  /// Repaint Rainbow 是否开启。
  final bool rainbow;

  /// 层边界是否开启。
  final bool layerBorders;

  /// paint 事件打点是否开启。
  final bool profilePaints;

  /// 切换 Repaint Rainbow。
  final ValueChanged<bool> onRainbow;

  /// 切换层边界。
  final ValueChanged<bool> onLayerBorders;

  /// 切换 paint 事件打点。
  final ValueChanged<bool> onProfilePaints;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: ExpansionTile(
        title: const Text('调试开关', style: TextStyle(fontSize: 14)),
        subtitle: const Text('看范围、看层、看 timeline 片段', style: TextStyle(fontSize: 11)),
        children: <Widget>[
          SwitchListTile(
            dense: true,
            title: const Text('Repaint Rainbow', style: TextStyle(fontSize: 13)),
            subtitle: const Text(
              '重绘区域闪彩框，只告诉你范围，不给数字',
              style: TextStyle(fontSize: 11),
            ),
            value: rainbow,
            onChanged: onRainbow,
          ),
          SwitchListTile(
            dense: true,
            title: const Text('层边界', style: TextStyle(fontSize: 13)),
            subtitle: const Text(
              '画出每个 Layer 的边框，看边界到底切出了几层',
              style: TextStyle(fontSize: 11),
            ),
            value: layerBorders,
            onChanged: onLayerBorders,
          ),
          SwitchListTile(
            dense: true,
            title: const Text('paint 事件打点', style: TextStyle(fontSize: 13)),
            subtitle: const Text(
              'debugProfilePaintsEnabled：给每个 RenderObject 往 timeline 打 Paint 事件，'
              '在 DevTools Performance 里数片段',
              style: TextStyle(fontSize: 11),
            ),
            value: profilePaints,
            onChanged: onProfilePaints,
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
///
/// 定位交给调用方的 Positioned 决定，这里只负责画。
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
    return IgnorePointer(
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
