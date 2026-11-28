import 'package:flutter/material.dart';
import 'package:flutter_app/demos/widgets/demo_list.dart';

import 'model/wp_chapter_model.dart';

class WPChaters extends StatefulWidget {
  static const String route = '/demo/wp-chapters';

  @override
  _WPChatersState createState() => _WPChatersState();
}

class _WPChatersState extends State<WPChaters> {
  List<WPChapterModel> homeList = WPChapterModel.homeList;

  /// 章节号 -> 这一章讲什么。编号取自标题开头的「2.1」「4.2.1」。
  static const Map<String, String> _chapterNames = <String, String>{
    '2': '第一个 Flutter 应用',
    '3': '基础组件',
    '4': '布局类组件',
    '5': '容器类组件',
    '6': '可滚动组件',
    '7': '功能型组件',
    '8': '事件处理与通知',
    '9': '动画',
  };

  static const Map<String, IconData> _chapterIcons = <String, IconData>{
    '2': Icons.rocket_launch_outlined,
    '3': Icons.text_fields,
    '4': Icons.dashboard_outlined,
    '5': Icons.crop_square,
    '6': Icons.view_agenda_outlined,
    '7': Icons.widgets_outlined,
    '8': Icons.touch_app_outlined,
    '9': Icons.animation,
  };

  late final List<DemoSection> _sections = _buildSections();

  /// 按章节号分组。Map 保持插入顺序，所以组的顺序就是列表里的出现顺序。
  List<DemoSection> _buildSections() {
    final Map<String, List<DemoItem>> grouped = <String, List<DemoItem>>{};
    for (final WPChapterModel chapter in homeList) {
      final Widget screen = chapter.navigateScreen;
      grouped.putIfAbsent(_chapterNumber(chapter.title), () => <DemoItem>[]).add(
            DemoItem(
              chapter.title,
              screen.runtimeType.toString(),
              action: (BuildContext context) => _open(context, screen),
            ),
          );
    }
    return grouped.entries.map((MapEntry<String, List<DemoItem>> entry) {
      return DemoSection(
        title: '第 ${entry.key} 章 · ${_chapterNames[entry.key] ?? ''}',
        icon: _chapterIcons[entry.key] ?? Icons.menu_book_outlined,
        items: entry.value,
      );
    }).toList();
  }

  /// 标题都以章节号开头，取第一个点之前的部分。
  String _chapterNumber(String title) {
    final int dot = title.indexOf('.');
    if (dot <= 0) {
      return '其他';
    }
    return title.substring(0, dot).trim();
  }

  /// 路由名用 runtimeType，Sentry 的路由追踪才分得清进的是哪一章。
  void _open(BuildContext context, Widget page) {
    Navigator.push(
      context,
      MaterialPageRoute<dynamic>(
        builder: (BuildContext context) => page,
        settings: RouteSettings(name: '${page.runtimeType}'),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('flutter 实战')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(12, 12, 12, 24),
        children: <Widget>[
          for (final DemoSection section in _sections)
            DemoSectionCard(section: section),
        ],
      ),
    );
  }
}
