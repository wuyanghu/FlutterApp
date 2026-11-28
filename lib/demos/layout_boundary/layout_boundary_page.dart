import 'dart:async';

import 'package:flutter/material.dart';

import 'layout_stats.dart';
import 'probe_box.dart';

/// 三个实验共用一套探针，分别验证：
/// A. `parentUsesSize` 决定孩子的重排会不会回传
/// B. `sizedByParent` 决定外壳尺寸要不要问孩子
/// C. 两者的组合如何决定 RelayoutBoundary 落在哪一层
class LayoutBoundaryDemoPage extends StatefulWidget {
  const LayoutBoundaryDemoPage({super.key});

  @override
  State<LayoutBoundaryDemoPage> createState() =>
      _LayoutBoundaryDemoPageState();
}

class _LayoutBoundaryDemoPageState extends State<LayoutBoundaryDemoPage> {
  final LayoutStats _stats = LayoutStats();
  Timer? _ticker;

  bool _aUsesChildSize = true;
  double _aChildWidth = 80;

  bool _bChildTall = false;

  bool _cOuterUsesChildSize = false;
  double _cChildHeight = 48;

  @override
  void initState() {
    super.initState();
    // 计数是在 layout 阶段写的，那一刻不能通知界面重建，所以这里轮询。
    _ticker = Timer.periodic(const Duration(milliseconds: 400), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _ticker?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('RelayoutBoundary 实验台'),
        actions: <Widget>[
          IconButton(
            tooltip: '清空统计',
            onPressed: () => setState(_stats.reset),
            icon: const Icon(Icons.restart_alt),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
        children: <Widget>[
          _sectionA(context),
          _sectionB(context),
          _sectionC(context),
          _statsPanel(context),
        ],
      ),
    );
  }

  // ── A ────────────────────────────────────────────────────────────────
  Widget _sectionA(BuildContext context) {
    final ColorScheme colors = Theme.of(context).colorScheme;
    return _ExperimentCard(
      tag: 'A',
      title: 'parentUsesSize：读不读孩子的 size',
      hint: '这个开关直接决定父的宽度从哪来：打开 = 父宽跟着孩子走，关闭 = 父宽铺满可用空间。'
          '所以先看拨开关时那个边框的跳变，再点「孩子变宽」：'
          '关闭状态下色块变宽了，框一动不动、layout 次数也不涨——孩子的重排被截断在它自己内部；'
          '打开状态下框会跟着变宽、次数 +1。'
          '注意打开后重排会一路传到页面顶部，下面几个实验的次数也会跟着涨——这就是读孩子尺寸的代价。',
      controls: <Widget>[
        _ToggleChip(
          label: '父读孩子 size',
          value: _aUsesChildSize,
          onChanged: (bool value) => setState(() {
            _aUsesChildSize = value;
            _stats.reset();
          }),
        ),
        _ActionChip(
          label: '孩子 ${_aChildWidth.toStringAsFixed(0)} → '
              '${_aChildWidth == 80 ? 240 : 80}',
          onPressed: () => setState(() {
            _aChildWidth = _aChildWidth == 80 ? 240 : 80;
          }),
        ),
      ],
      preview: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          _badge(context, 'A-父'),
          const SizedBox(height: 6),
          SizedBox(
            height: 64,
            child: Align(
              alignment: Alignment.centerLeft,
              child: ProbeBox(
                label: 'A-父',
                stats: _stats,
                usesChildSize: _aUsesChildSize,
                shellHeight: 64,
                borderColor: colors.primary,
                child: SizedBox(
                  width: _aChildWidth,
                  height: 64,
                  child: ColoredBox(
                    color: colors.primaryContainer,
                    child: Center(
                      child: Text(
                        '孩子 ${_aChildWidth.toStringAsFixed(0)}',
                        style: TextStyle(color: colors.onPrimaryContainer),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ── B ────────────────────────────────────────────────────────────────
  Widget _sectionB(BuildContext context) {
    return _ExperimentCard(
      tag: 'B',
      title: 'sizedByParent：尺寸要不要问孩子',
      hint: '左边标了 sizedByParent，外壳高度锁在 96；右边没标，外壳跟着内容长。'
          '点「内容高度 40 → 130」，对比两个 badge 的尺寸和两个边框的高度：'
          '左边框不动，右边框变长。两边的 layout 次数都会涨，区别只在尺寸变不变。',
      controls: <Widget>[
        _ActionChip(
          label: '内容高度 ${_bChildTall ? 130 : 40} → ${_bChildTall ? 40 : 130}',
          onPressed: () => setState(() => _bChildTall = !_bChildTall),
        ),
      ],
      preview: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Expanded(child: _badge(context, 'B-固定')),
              const SizedBox(width: 12),
              Expanded(child: _badge(context, 'B-跟随')),
            ],
          ),
          const SizedBox(height: 6),
          SizedBox(
            height: 150,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Expanded(child: _bBox(context, fixed: true)),
                const SizedBox(width: 12),
                Expanded(child: _bBox(context, fixed: false)),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _bBox(BuildContext context, {required bool fixed}) {
    final ColorScheme colors = Theme.of(context).colorScheme;
    return ProbeBox(
      label: fixed ? 'B-固定' : 'B-跟随',
      stats: _stats,
      sizedByParent: fixed,
      usesChildSize: true,
      shellHeight: fixed ? 96 : null,
      borderColor: fixed ? colors.tertiary : colors.secondary,
      child: SizedBox(
        width: double.infinity,
        height: _bChildTall ? 130 : 40,
        child: ColoredBox(
          color: fixed ? colors.tertiaryContainer : colors.secondaryContainer,
          child: Center(
            child: Text(fixed ? '外壳锁 96' : '内容 ${_bChildTall ? 130 : 40}'),
          ),
        ),
      ),
    );
  }

  // ── C ────────────────────────────────────────────────────────────────
  Widget _sectionC(BuildContext context) {
    final ColorScheme colors = Theme.of(context).colorScheme;
    return _ExperimentCard(
      tag: 'C',
      title: '边界落在哪一层',
      hint: 'C-外部 不读孩子的 size，于是 C-边界 成为 RelayoutBoundary。'
          '点「孩子高度 48 → 130」：C-边界 的次数涨、C-外部 不动。'
          '把开关打开再点一次，C-外部 也开始涨——它的尺寸一点没变，只因为它读了孩子的 size。',
      controls: <Widget>[
        _ToggleChip(
          label: 'C-外部 读孩子 size',
          value: _cOuterUsesChildSize,
          onChanged: (bool value) => setState(() {
            _cOuterUsesChildSize = value;
            _stats.reset();
          }),
        ),
        _ActionChip(
          label: '孩子高度 ${_cChildHeight.toStringAsFixed(0)} → '
              '${_cChildHeight == 48 ? 130 : 48}',
          onPressed: () => setState(() {
            _cChildHeight = _cChildHeight == 48 ? 130 : 48;
          }),
        ),
      ],
      preview: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Expanded(child: _badge(context, 'C-外部')),
              const SizedBox(width: 8),
              Expanded(child: _badge(context, 'C-边界')),
            ],
          ),
          const SizedBox(height: 6),
          SizedBox(
            height: 210,
            child: ClipRect(
              child: ProbeBox(
                label: 'C-外部',
                stats: _stats,
                usesChildSize: _cOuterUsesChildSize,
                shellHeight: 210,
                borderColor: colors.primary,
                child: ProbeBox(
                  label: 'C-边界',
                  stats: _stats,
                  usesChildSize: true,
                  borderColor: colors.tertiary,
                  child: SizedBox(
                    width: double.infinity,
                    height: _cChildHeight,
                    child: ColoredBox(
                      color: colors.primaryContainer,
                      child: Center(
                        child: Text(
                          '孩子 ${_cChildHeight.toStringAsFixed(0)}',
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ── 统计 ─────────────────────────────────────────────────────────────
  Widget _statsPanel(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final TextStyle? mono = theme.textTheme.bodySmall?.copyWith(
      fontFamily: 'monospace',
      height: 1.6,
    );
    final List<MapEntry<String, NodeStats>> entries =
        _stats.nodes.entries.toList();

    return Card(
      margin: const EdgeInsets.only(top: 4),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text('统计（每 400ms 刷新）', style: theme.textTheme.titleSmall),
            const SizedBox(height: 8),
            if (entries.isEmpty)
              Text('还没有布局记录，动一下上面的开关', style: mono)
            else
              for (final MapEntry<String, NodeStats> entry in entries)
                Text(
                  '${entry.key.padRight(8)}'
                  'layout ${entry.value.layoutCount.toString().padLeft(3)}   '
                  'resize ${entry.value.resizeCount.toString().padLeft(3)}   '
                  '${_sizeText(entry.value.size)}',
                  style: mono,
                ),
            const Divider(height: 22),
            Text('最近事件', style: theme.textTheme.labelMedium),
            const SizedBox(height: 4),
            for (final String line in _stats.log.reversed.take(6))
              Text(
                line,
                style: mono,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
          ],
        ),
      ),
    );
  }

  /// 把某个探针的实时状态贴在它的正上方，省得滚到底部去对统计表。
  Widget _badge(BuildContext context, String label) {
    final ThemeData theme = Theme.of(context);
    final NodeStats? node = _stats.peek(label);
    final Size? size = node?.size;
    final String sizeText = size == null
        ? '尺寸 -'
        : '尺寸 ${size.width.toStringAsFixed(0)}x${size.height.toStringAsFixed(0)}';
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        '$label   layout ${node?.layoutCount ?? 0}   '
        'resize ${node?.resizeCount ?? 0}   $sizeText',
        style: theme.textTheme.labelSmall?.copyWith(fontFamily: 'monospace'),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
    );
  }

  String _sizeText(Size? size) {
    if (size == null) return 'size -';
    return 'size ${size.width.toStringAsFixed(0)}x'
        '${size.height.toStringAsFixed(0)}';
  }
}

class _ExperimentCard extends StatelessWidget {
  const _ExperimentCard({
    required this.tag,
    required this.title,
    required this.hint,
    required this.controls,
    required this.preview,
  });

  final String tag;
  final String title;
  final String hint;
  final List<Widget> controls;
  final Widget preview;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return Card(
      margin: const EdgeInsets.only(bottom: 16),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              children: <Widget>[
                CircleAvatar(
                  radius: 12,
                  child: Text(tag, style: theme.textTheme.labelMedium),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(title, style: theme.textTheme.titleSmall),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(hint, style: theme.textTheme.bodySmall),
            const SizedBox(height: 12),
            Wrap(spacing: 8, runSpacing: 8, children: controls),
            const SizedBox(height: 14),
            preview,
          ],
        ),
      ),
    );
  }
}

class _ToggleChip extends StatelessWidget {
  const _ToggleChip({
    required this.label,
    required this.value,
    required this.onChanged,
  });

  final String label;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return FilterChip(
      label: Text(label),
      selected: value,
      onSelected: onChanged,
    );
  }
}

class _ActionChip extends StatelessWidget {
  const _ActionChip({required this.label, required this.onPressed});

  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return ActionChip(label: Text(label), onPressed: onPressed);
  }
}
