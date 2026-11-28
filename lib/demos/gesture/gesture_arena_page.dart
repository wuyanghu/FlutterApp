import 'package:flutter/material.dart';

/// 手势机制可视化：命中测试 → 手势竞技场 → 嵌套滚动冲突。
///
/// 三个 tab 对应面试三块：
/// 1. 命中测试 —— 点哪一层，看 HitTestResult 里进了谁；
/// 2. 手势竞技场 —— 点击 / 拖动同时绑定，看谁赢；
/// 3. 嵌套滚动 —— 内层到边界后让位给外层，对照「不让位」的反例。
class GestureArenaPage extends StatefulWidget {
  const GestureArenaPage({Key? key}) : super(key: key);

  @override
  State<GestureArenaPage> createState() => _GestureArenaPageState();
}

class _GestureArenaPageState extends State<GestureArenaPage> {
  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 3,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('手势机制'),
          bottom: const TabBar(
            tabs: <Widget>[
              Tab(text: '命中测试'),
              Tab(text: '竞技场'),
              Tab(text: '嵌套滚动'),
            ],
          ),
        ),
        body: const TabBarView(
          children: <Widget>[
            _HitTestDemo(),
            _ArenaDemo(),
            _NestedScrollDemo(),
          ],
        ),
      ),
    );
  }
}

/// 演示命中测试：父子三层叠放，点中哪层就把该层记进「结果列表」。
class _HitTestDemo extends StatefulWidget {
  const _HitTestDemo();

  @override
  State<_HitTestDemo> createState() => _HitTestDemoState();
}

class _HitTestDemoState extends State<_HitTestDemo> {
  /// 最近一次点击命中的层级名，用于展示「深度优先、最内先命中」。
  String _hit = '（点色块试试）';
  /// 命中列表，模拟 HitTestResult 被按深度优先顺序填充。
  final List<String> _result = <String>[];
  /// 是否用 Listener 的 behavior: translucent —— 影响空白区能否命中。
  bool _translucent = false;

  void _record(String layer) {
    setState(() {
      _result
        ..clear()
        ..add('children') // RenderProxyBoxWithHitTestBehavior 先加子
        ..add(layer); // 再命中自己
      _hit = layer;
    });
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: <Widget>[
        const Text(
          '三层叠放，点内层：HitTestResult 按深度优先收集。'
          '外层 GestureDetector 依然会收到事件——命中列表是一条链，不是只留一个。',
          style: TextStyle(fontSize: 14),
        ),
        const SizedBox(height: 12),
        SwitchListTile(
          title: const Text('behavior: translucent'),
          subtitle: const Text('打开后透明区域也能命中（默认 deferToChild）'),
          value: _translucent,
          onChanged: (bool v) => setState(() => _translucent = v),
        ),
        const SizedBox(height: 12),
        Container(
          height: 260,
          color: Colors.blue.shade100,
          child: Listener(
            behavior: _translucent
                ? HitTestBehavior.translucent
                : HitTestBehavior.deferToChild,
            onPointerDown: (_) => _record('外层蓝色'),
            child: Center(
              child: Container(
                width: 200,
                height: 160,
                color: Colors.green.shade200,
                child: Listener(
                  behavior: _translucent
                      ? HitTestBehavior.translucent
                      : HitTestBehavior.deferToChild,
                  onPointerDown: (_) => _record('内层绿色'),
                  child: Center(
                    child: Container(
                      width: 90,
                      height: 70,
                      color: Colors.orange,
                      child: Listener(
                        behavior: HitTestBehavior.opaque,
                        onPointerDown: (_) => _record('最内橙色'),
                        child: const Center(child: Text('点我')),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 12),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text('本次命中目标：$_hit',
                    style: const TextStyle(fontWeight: FontWeight.bold)),
                const SizedBox(height: 6),
                Text('模拟 HitTestResult：$_result'),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// 演示手势竞技场：同一个 Widget 同时挂 tap 和 pan，看谁先 accept。
class _ArenaDemo extends StatefulWidget {
  const _ArenaDemo();

  @override
  State<_ArenaDemo> createState() => _ArenaDemoState();
}

class _ArenaDemoState extends State<_ArenaDemo> {
  /// 竞技场结果：记录 tap / vertical / horizontal 谁被触发。
  final List<String> _wins = <String>[];
  /// 方块当前横向偏移，由 onPanUpdate 驱动。
  double _dx = 0;
  /// 是否禁用拖动 recognizer：关掉后只剩 tap，点一下必然是 tap 赢。
  bool _disablePan = false;
  /// 本次手势里 pan 是否已经记过，避免 onPanUpdate 每帧刷屏。
  bool _panRecorded = false;

  void _addWin(String name) {
    setState(() {
      _wins.insert(0, name);
      if (_wins.length > 6) {
        _wins.removeLast();
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: <Widget>[
        const Text(
          '同一个块同时挂 onTap 和 onPan：手指没怎么动 → tap 赢；'
          '拖动超过阈值 → pan 赢，tap 被 reject。关掉 pan 后只剩一个 recognizer，点一下自动赢。',
          style: TextStyle(fontSize: 14),
        ),
        const SizedBox(height: 12),
        SwitchListTile(
          title: const Text('禁用 onPan（只剩 tap）'),
          value: _disablePan,
          onChanged: (bool v) => setState(() {
            _disablePan = v;
            _dx = 0;
          }),
        ),
        const SizedBox(height: 12),
        Container(
          height: 200,
          color: Colors.grey.shade200,
          child: Center(
            child: GestureDetector(
              onTap: () {
                if (!_panRecorded) _addWin('tap 胜出');
                _panRecorded = false;
              },
              onPanUpdate: _disablePan
                  ? null
                  : (DragUpdateDetails d) {
                      if (!_panRecorded) _addWin('pan 胜出（tap 被 reject）');
                      _panRecorded = true;
                      setState(() => _dx += d.delta.dx);
                    },
              child: Transform.translate(
                offset: Offset(_dx, 0),
                child: Container(
                  width: 90,
                  height: 90,
                  color: Colors.teal,
                  alignment: Alignment.center,
                  child: const Text('拖我',
                      style: TextStyle(color: Colors.white)),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 12),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                const Text('最近胜出（新→旧）：',
                    style: TextStyle(fontWeight: FontWeight.bold)),
                for (final String w in _wins) Text('· $w'),
                if (_wins.isEmpty) const Text('（还没有手势）'),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// 演示嵌套滚动：对照「到边界让位」和「不让位」两种内层的表现。
class _NestedScrollDemo extends StatefulWidget {
  const _NestedScrollDemo();

  @override
  State<_NestedScrollDemo> createState() => _NestedScrollDemoState();
}

class _NestedScrollDemoState extends State<_NestedScrollDemo> {
  /// 是否用 NestedScrollView 把内外两层滚动联动起来（true 让位 / false 各滚各的）。
  bool _nested = true;

  /// 内层的固定高度——嵌套 ListView 必须有界，否则会无限高报错。
  static const double _innerHeight = 240;

  Widget _innerList() => ListView.builder(
        itemCount: 12,
        itemExtent: 56,
        itemBuilder: (BuildContext context, int i) => Card(
          child: Center(child: Text('内层 item $i')),
        ),
      );

  @override
  Widget build(BuildContext context) {
    return Column(
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.all(16),
          child: Text(
            _nested
                ? '联动模式：NestedScrollView 把内外两层接进同一套滚动通知，内层到边界后外层接管。'
                : '割裂模式：内层 ListView 固定高度、自己滚，滚到底就停——事件没传给外层，外层纹丝不动。',
            style: const TextStyle(fontSize: 14),
          ),
        ),
        SwitchListTile(
          title: const Text('用 NestedScrollView（联动）'),
          value: _nested,
          onChanged: (bool v) => setState(() => _nested = v),
        ),
        Expanded(
          child: _nested
              ? NestedScrollView(
                  headerSliverBuilder:
                      (BuildContext context, bool innerBoxIsScrolled) =>
                          <Widget>[
                    SliverToBoxAdapter(
                      child: Container(
                        height: 100,
                        color: Colors.blue.shade100,
                        child: const Center(child: Text('外层 header（往下滚会收起）')),
                      ),
                    ),
                  ],
                  body: _innerList(),
                )
              : ListView.builder(
                  itemCount: 12,
                  itemExtent: 150,
                  itemBuilder: (BuildContext context, int i) => Padding(
                    padding: const EdgeInsets.all(8),
                    child: Container(
                      color: Colors.grey.shade200,
                      child: i == 0
                          ? SizedBox(height: _innerHeight, child: _innerList())
                          : Center(child: Text('外层 item $i')),
                    ),
                  ),
                ),
        ),
      ],
    );
  }
}
