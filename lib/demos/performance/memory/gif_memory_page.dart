import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_app/demos/performance/util/scaffold_mixin.dart';

/// GIF 逐帧内存对照页。
///
/// 不依赖外部 GIF 素材，用代码画出一串位图帧——这正是 GIF 解码后的真实形态：
/// 一串带延时的位图。两种策略的差别只在「同时留几帧」：
/// 全解码一次性留全部帧（等价于系统的 animationImages），按需只留播放窗口。
///
/// 内存口径用 宽×高×4（RGBA），这是解码后的常驻开销，跟 GIF 文件压得多小无关。
/// 想看真实堆走势，打开 DevTools → Memory 再点播放。
class GifMemoryPage extends StatefulWidget {
  const GifMemoryPage({Key? key}) : super(key: key);

  @override
  State<GifMemoryPage> createState() => _GifMemoryPageState();
}

enum _Strategy { all, onDemand }

class _GifMemoryPageState extends State<GifMemoryPage> {
  /// 当前解码策略：全解码常驻 / 按需窗口。
  _Strategy _strategy = _Strategy.all;
  /// 总帧数，内存账里的「帧数」因子。
  int _frameCount = 40;
  /// 每帧边长（px），内存账里的「宽×高」。
  int _side = 300;
  /// 播放开关，驱动定时器推进。
  bool _playing = false;
  /// 生成 / 切换帧中，防重入。
  bool _busy = false;
  /// 当前播到第几帧（帧号）。
  int _current = 0;

  /// 120ms 一帧的逐帧切换定时器。
  Timer? _timer;
  /// 帧缓存：全解码存全部帧，按需只存窗口内 3 帧。
  final Map<int, ui.Image> _cache = <int, ui.Image>{};
  /// 当前显示的那一帧。
  ui.Image? _shown;

  /// 按需解码只留当前帧前后各一帧，滑出窗口的立刻 dispose。
  static const int _window = 1;

  double get _residentMB =>
      _cache.length * _side * _side * 4 / (1024 * 1024);

  @override
  void dispose() {
    _timer?.cancel();
    _releaseAll();
    super.dispose();
  }

  void _releaseAll() {
    for (final ui.Image img in _cache.values) {
      img.dispose();
    }
    _cache.clear();
    _shown = null;
  }

  Future<ui.Image> _makeFrame(int index) async {
    final ui.PictureRecorder recorder = ui.PictureRecorder();
    final ui.Canvas canvas = ui.Canvas(recorder);
    final double side = _side.toDouble();

    final Color color = HSVColor.fromAHSV(
      1,
      (index * 360 / _frameCount) % 360,
      0.55,
      0.92,
    ).toColor();
    canvas.drawRect(
      Rect.fromLTWH(0, 0, side, side),
      Paint()..color = color,
    );

    // 帧号画在中心，肉眼能看到「确实在逐帧切换」，而不只是内存数字在动。
    final ui.ParagraphBuilder builder = ui.ParagraphBuilder(
      ui.ParagraphStyle(
        textAlign: TextAlign.center,
        fontSize: side / 4,
        fontWeight: FontWeight.bold,
      ),
    )
      ..pushStyle(ui.TextStyle(color: Colors.white))
      ..addText('$index');
    final ui.Paragraph paragraph = builder.build()
      ..layout(ui.ParagraphConstraints(width: side));
    canvas.drawParagraph(paragraph, Offset(0, (side - paragraph.height) / 2));

    return recorder.endRecording().toImage(_side, _side);
  }

  Future<void> _prepare() async {
    if (_busy) return;
    setState(() => _busy = true);
    _timer?.cancel();
    _playing = false;
    _releaseAll();

    // 全解码预生成全部帧；按需只生成窗口那几帧，后续播到再补。
    final int keep = _strategy == _Strategy.all
        ? _frameCount
        : 2 * _window + 1;
    for (int i = 0; i < keep && i < _frameCount; i++) {
      _cache[i] = await _makeFrame(i);
    }
    _current = 0;
    _shown = _cache[0];
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _show(int index) async {
    if (_busy) return;
    setState(() => _busy = true);

    ui.Image? next = _cache[index];
    if (next == null) {
      next = await _makeFrame(index);
      _cache[index] = next;
    }

    if (_strategy == _Strategy.onDemand) {
      final int from = index - _window;
      final int to = index + _window;
      final List<int> stale =
          _cache.keys.where((int k) => k < from || k > to).toList();
      for (final int k in stale) {
        _cache.remove(k)?.dispose();
      }
    }

    _current = index;
    _shown = next;
    if (mounted) setState(() => _busy = false);
  }

  void _togglePlay() {
    if (_playing) {
      _timer?.cancel();
      setState(() => _playing = false);
      return;
    }
    if (_cache.isEmpty) return;
    setState(() => _playing = true);
    // 120ms 一帧，模拟常见 GIF 的逐帧延时。
    _timer = Timer.periodic(const Duration(milliseconds: 120), (_) {
      unawaited(_show((_current + 1) % _frameCount));
    });
  }

  @override
  Widget build(BuildContext context) {
    return buildScaffold(
      'GIF 逐帧内存',
      ListView(
        padding: const EdgeInsets.all(16),
        children: <Widget>[
          const Text(
            'GIF = 一串带延时的位图帧，播放时定时器逐帧替换 layer.contents。'
            '解码后每帧占「宽×高×4」字节且常驻，跟文件压得多小无关——这就是它吃内存的原因。',
          ),
          const SizedBox(height: 16),

          const Text('解码策略', style: TextStyle(fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            children: <Widget>[
              ChoiceChip(
                label: const Text('全解码常驻'),
                selected: _strategy == _Strategy.all,
                onSelected: (_) => _switch(_Strategy.all),
              ),
              ChoiceChip(
                label: const Text('按需解码（窗口 3 帧）'),
                selected: _strategy == _Strategy.onDemand,
                onSelected: (_) => _switch(_Strategy.onDemand),
              ),
            ],
          ),
          const SizedBox(height: 12),

          const Text('帧数', style: TextStyle(fontWeight: FontWeight.bold)),
          Slider(
            value: _frameCount.toDouble(),
            min: 10,
            max: 100,
            divisions: 9,
            label: '$_frameCount 帧',
            onChanged: (double v) => setState(() => _frameCount = v.toInt()),
            onChangeEnd: (_) => _prepare(),
          ),

          const Text('边长', style: TextStyle(fontWeight: FontWeight.bold)),
          Slider(
            value: _side.toDouble(),
            min: 100,
            max: 600,
            divisions: 5,
            label: '$_side px',
            onChanged: (double v) => setState(() => _side = v.toInt()),
            onChangeEnd: (_) => _prepare(),
          ),

          const SizedBox(height: 8),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    '常驻 ${_cache.length} / $_frameCount 帧',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '理论内存 ${_residentMB.toStringAsFixed(1)} MB'
                    '  = $_side×$_side×4×${_cache.length}',
                    style: const TextStyle(fontFamily: 'monospace'),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    _strategy == _Strategy.all
                        ? '全解码：生成完就一直是这个数，播到哪一帧都不掉。'
                        : '按需：只留窗口内 3 帧，内存不随总帧数涨。',
                    style: const TextStyle(fontSize: 12, color: Colors.grey),
                  ),
                ],
              ),
            ),
          ),

          Center(
            child: _shown == null
                ? const SizedBox(
                    height: 160,
                    child: Center(child: Text('点下方「生成帧」开始')),
                  )
                : RawImage(image: _shown!, width: 160, height: 160),
          ),
          const SizedBox(height: 8),

          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: <Widget>[
              ElevatedButton(
                onPressed: _busy ? null : _prepare,
                child: const Text('生成帧'),
              ),
              const SizedBox(width: 12),
              ElevatedButton(
                onPressed: _busy || _cache.isEmpty ? null : _togglePlay,
                child: Text(_playing ? '暂停' : '播放'),
              ),
            ],
          ),

          const SizedBox(height: 16),
          const Text(
            '对照方法：先选「全解码常驻」生成帧，看内存数字 = 帧数×宽×高×4；'
            '再切「按需解码」，把帧数拉到 100，内存仍停在 3 帧的量。'
            '开 DevTools → Memory 播放，能看到真实堆的同一条走势。',
            style: TextStyle(fontSize: 12, color: Colors.grey),
          ),
        ],
      ),
    );
  }

  void _switch(_Strategy s) {
    if (_busy || s == _strategy) return;
    setState(() => _strategy = s);
    _prepare();
  }
}
