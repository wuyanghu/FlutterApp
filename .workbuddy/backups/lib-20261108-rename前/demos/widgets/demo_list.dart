import 'package:flutter/material.dart';
import 'package:flutter_app/router/app_router.dart';

/// Demo 列表里的一个入口。
///
/// `route` 和 `action` 二选一：有 route 就走 [pushRoute]，否则走 action。
/// route 直接写页面类上的常量（`XxxPage.route`），别写字面量 —— 路径改了一处漏一处。
class DemoItem {
  const DemoItem(
    this.label,
    this.subtitle, {
    this.route,
    this.arguments,
    this.action,
  });

  final String label;

  /// 对应到代码里的类名，方便对照源码。
  final String subtitle;
  final String? route;
  final Object? arguments;
  final void Function(BuildContext context)? action;
}

/// Demo 列表里的一组入口。
class DemoSection {
  const DemoSection({
    required this.title,
    required this.icon,
    required this.items,
  });

  final String title;
  final IconData icon;
  final List<DemoItem> items;
}

/// 一个分组卡片：主题色标题行 + 若干条目。
class DemoSectionCard extends StatelessWidget {
  const DemoSectionCard({Key? key, required this.section}) : super(key: key);

  final DemoSection section;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colors = Theme.of(context).colorScheme;
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 4),
            child: Row(
              children: <Widget>[
                Icon(section.icon, size: 18, color: colors.primary),
                const SizedBox(width: 8),
                Text(
                  section.title,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    letterSpacing: 0.4,
                    color: colors.primary,
                  ),
                ),
              ],
            ),
          ),
          for (final DemoItem item in section.items) DemoEntryTile(item: item),
          const SizedBox(height: 6),
        ],
      ),
    );
  }
}

/// 卡片里的一行。
class DemoEntryTile extends StatelessWidget {
  const DemoEntryTile({Key? key, required this.item}) : super(key: key);

  final DemoItem item;

  void _open(BuildContext context) {
    if (item.action != null) {
      item.action!(context);
      return;
    }
    if (item.route != null) {
      pushRoute(context, item.route!, arguments: item.arguments);
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListTile(
      dense: true,
      title: Text(item.label, style: const TextStyle(fontSize: 15)),
      subtitle: Text(
        item.subtitle,
        style: TextStyle(
          fontSize: 12,
          color: Theme.of(context).colorScheme.onSurfaceVariant,
        ),
      ),
      trailing: const Icon(Icons.chevron_right, size: 18),
      onTap: () => _open(context),
    );
  }
}
