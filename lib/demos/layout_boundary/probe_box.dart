import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

import 'layout_stats.dart';

/// 布局策略可切换的探针容器，用来观察 RelayoutBoundary 落在哪一层。
///
/// 三个开关对应三件不同的事：
/// - [usesChildSize]：我读不读孩子的 size（同时决定孩子的 `parentUsesSize`）
/// - [sizedByParent]：我的 size 要不要问孩子
/// - [shellHeight]：外壳固定高度，用来做「尺寸与内容无关」的对照
class ProbeBox extends SingleChildRenderObjectWidget {
  const ProbeBox({
    super.key,
    super.child,
    required this.label,
    required this.stats,
    this.usesChildSize = true,
    this.sizedByParent = false,
    this.shellHeight,
    this.borderColor,
  });

  final String label;
  final LayoutStats stats;
  final bool usesChildSize;
  final bool sizedByParent;
  final double? shellHeight;

  /// 探针自身的边框色。没有它，界面上只看得到孩子，看不出父的尺寸。
  final Color? borderColor;

  @override
  ProbeRenderBox createRenderObject(BuildContext context) {
    return ProbeRenderBox(
      label: label,
      stats: stats,
      usesChildSize: usesChildSize,
      sizedByParent: sizedByParent,
      shellHeight: shellHeight,
      borderColor: borderColor,
    );
  }

  @override
  void updateRenderObject(BuildContext context, ProbeRenderBox renderObject) {
    renderObject
      ..label = label
      ..stats = stats
      ..usesChildSize = usesChildSize
      ..sizedByParent = sizedByParent
      ..shellHeight = shellHeight
      ..borderColor = borderColor;
  }
}

class ProbeRenderBox extends RenderProxyBox {
  ProbeRenderBox({
    required String label,
    required LayoutStats stats,
    required bool usesChildSize,
    required bool sizedByParent,
    double? shellHeight,
    Color? borderColor,
  })  : _label = label,
        _stats = stats,
        _usesChildSize = usesChildSize,
        _sizedByParent = sizedByParent,
        _shellHeight = shellHeight,
        _borderColor = borderColor;

  String _label;
  LayoutStats _stats;
  bool _usesChildSize;
  bool _sizedByParent;
  double? _shellHeight;
  Color? _borderColor;

  // 每次 build 都会重新赋值；值没变就别标脏，否则定时刷新会把计数刷成噪音。
  set label(String value) => _label = value;
  set stats(LayoutStats value) => _stats = value;

  set usesChildSize(bool value) {
    if (value == _usesChildSize) return;
    _usesChildSize = value;
    markNeedsLayout();
  }

  set sizedByParent(bool value) {
    if (value == _sizedByParent) return;
    _sizedByParent = value;
    markNeedsLayout();
  }

  set shellHeight(double? value) {
    if (value == _shellHeight) return;
    _shellHeight = value;
    markNeedsLayout();
  }

  set borderColor(Color? value) {
    if (value == _borderColor) return;
    _borderColor = value;
    markNeedsPaint();
  }

  @override
  bool get sizedByParent => _sizedByParent;

  /// 外壳尺寸：宽度铺满可用空间，高度取 [shellHeight]，都没有就问孩子。
  Size _shellSize(BoxConstraints constraints) {
    final double width =
        constraints.maxWidth.isFinite ? constraints.maxWidth : 200.0;
    return constraints.constrain(Size(width, _shellHeight ?? 56.0));
  }

  @override
  Size computeDryLayout(covariant BoxConstraints constraints) {
    final RenderBox? child = this.child;
    if (_sizedByParent || !_usesChildSize || child == null) {
      return _shellSize(constraints);
    }
    return constraints.constrain(child.getDryLayout(constraints));
  }

  @override
  void performResize() {
    // 只有 sizedByParent == true 时框架才会调到这里，size 必须在这一步定死。
    size = _shellSize(constraints);
    _stats.recordResize(_label, constraints);
    _stats.recordSize(_label, size);
  }

  @override
  void performLayout() {
    _stats.recordLayout(_label, constraints, _sizedByParent);
    final RenderBox? child = this.child;

    if (_sizedByParent) {
      // size 已由 performResize 定好，这里只负责把孩子按这个尺寸压实。
      child?.layout(BoxConstraints.tight(size), parentUsesSize: _usesChildSize);
    } else if (child == null) {
      size = _shellSize(constraints);
    } else if (_usesChildSize) {
      child.layout(constraints, parentUsesSize: true);
      size = constraints.constrain(
        Size(child.size.width, _shellHeight ?? child.size.height),
      );
    } else {
      // 传 false 的那一刻，孩子就成了 RelayoutBoundary：它内部重排不会再回到这里。
      child.layout(constraints.loosen(), parentUsesSize: false);
      size = _shellSize(constraints);
    }

    _stats.recordSize(_label, size);
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    super.paint(context, offset);
    final Color? color = _borderColor;
    if (color == null) return;
    context.canvas.drawRect(
      offset & size,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5
        ..color = color,
    );
  }
}
