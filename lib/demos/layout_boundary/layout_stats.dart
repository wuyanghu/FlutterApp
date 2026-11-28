import 'package:flutter/rendering.dart';

/// 单个节点被布局系统访问的次数快照。
class NodeStats {
  int layoutCount = 0;
  int resizeCount = 0;
  Size? size;
  BoxConstraints? constraints;
  bool sizedByParent = false;
}

/// 布局事件的采集容器。
///
/// 刻意不用 `ChangeNotifier`：这些数据是在 layout 阶段写入的，
/// 那一刻通知监听者会触发 build，撞上
/// `setState() or markNeedsBuild() called during layout`。
/// 所以页面用定时器轮询，而不是监听。
class LayoutStats {
  final Map<String, NodeStats> nodes = <String, NodeStats>{};
  final List<String> log = <String>[];

  NodeStats of(String label) => nodes.putIfAbsent(label, NodeStats.new);

  /// 只读，不会为还没布局过的节点创建空条目。
  NodeStats? peek(String label) => nodes[label];

  void recordLayout(String label, BoxConstraints constraints, bool byParent) {
    of(label)
      ..layoutCount += 1
      ..constraints = constraints
      ..sizedByParent = byParent;
    _append('layout  $label  $constraints');
  }

  void recordResize(String label, BoxConstraints constraints) {
    of(label)
      ..resizeCount += 1
      ..constraints = constraints;
    _append('resize  $label  $constraints');
  }

  void recordSize(String label, Size size) => of(label).size = size;

  void _append(String line) {
    log.add(line);
    if (log.length > 80) {
      log.removeRange(0, log.length - 80);
    }
  }

  void reset() {
    nodes.clear();
    log.clear();
  }
}
