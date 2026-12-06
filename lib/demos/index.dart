import 'package:flutter/material.dart';
import 'package:flutter_app/my_app/ffi/ffi_log_page.dart';
import 'package:flutter_app/my_app/native_page/native_page_channel.dart';
import 'package:flutter_app/demos/alg/main.dart' show AlgHomePage;
import 'package:flutter_app/demos/gesture/gesture_arena_page.dart'
    show GestureArenaPage;
import 'package:flutter_app/demos/layout_boundary/layout_boundary_page.dart'
    show LayoutBoundaryDemoPage;
import 'package:flutter_app/demos/flutter_demo/main.dart' show FlutterDemoHomePage;
import 'package:flutter_app/demos/leak_detector/leak_detector.dart'
    show LeakedInfo, getLeakedRecording, showLeakedInfoPage;
import 'package:flutter_app/demos/pdf/pdf_viewer_page.dart' show PdfViewerPage;
import 'package:flutter_app/demos/performance/main.dart' show PerformanceApp;
import 'package:flutter_app/demos/video_pool/main.dart' show VideoPoolPage;
import 'package:flutter_app/demos/page_restore/page_restore_page.dart'
    show PageRestorePage;
import 'package:flutter_app/demos/repaint_boundary/repaint_boundary_page.dart'
    show RepaintBoundaryPage;
import 'package:flutter_app/demos/transferable_typed_data/transferable_typed_data_page.dart'
    show TransferableTypedDataPage;
import 'package:flutter_app/router/app_router.dart'
    show pushRoute, weatherHomePath;

/// 所有独立 Demo 的统一入口。
///
/// 这些 Demo 原本是 component_demos/ 下的五个独立 package，各自带着
/// 自己的 pubspec、platform 目录和 main()。并入主工程后只剩 lib/demos/
/// 下的源码，统一从这一页进入。
///
/// 按主题分组 + 顶部搜索。搜索除了标题和副标题，还匹配 [keywords]——
/// 那些词把子列表里的条目名也收了进来，所以「布局边界」「GC」这种
/// 藏在二级页里的东西能直接搜到，搜到了再按分组进去找。
class DemosPage extends StatefulWidget {
  const DemosPage({Key? key, this.hideAppBar = false}) : super(key: key);

  /// 作为首页的 Tab 内容时置 true：标题栏由宿主 AppBar 提供，
  /// 否则会出现上下两条标题栏。
  final bool hideAppBar;

  @override
  State<DemosPage> createState() => _DemosPageState();
}

class _DemosPageState extends State<DemosPage> {
  /// 搜索关键词，空串时按分组完整渲染。
  String _query = '';

  /// 搜索框控制器：清空按钮要能连输入框里的文字一起清掉。
  final TextEditingController _searchController = TextEditingController();

  /// 分组与条目，建一次就够，里面全是常量描述。
  late final List<_DemoGroup> _groups = _buildGroups();

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  /// 按关键词过滤后的分组，空分组会被丢掉。
  List<_DemoGroup> get _visibleGroups {
    if (_query.isEmpty) {
      return _groups;
    }
    final String query = _query.toLowerCase();
    return <_DemoGroup>[
      for (final _DemoGroup group in _groups)
        if (group.title.toLowerCase().contains(query))
          group
        else
          _DemoGroup(
            title: group.title,
            icon: group.icon,
            entries: group.entries
                .where((_DemoEntry entry) => entry.matches(query))
                .toList(),
          ),
    ].where((_DemoGroup group) => group.entries.isNotEmpty).toList();
  }

  /// 收录的条目总数，只在搜索时用来显示「找到几个」。
  int get _matchedCount =>
      _visibleGroups.fold(0, (int sum, _DemoGroup g) => sum + g.entries.length);

  @override
  Widget build(BuildContext context) {
    final List<_DemoGroup> groups = _visibleGroups;
    return Scaffold(
      appBar: widget.hideAppBar ? null : AppBar(title: const Text('Demos')),
      body: Column(
        children: <Widget>[
          // 搜索框固定在顶部，滚走了就不方便了。
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
            child: TextField(
              controller: _searchController,
              onChanged: (String value) => setState(() => _query = value.trim()),
              decoration: InputDecoration(
                isDense: true,
                prefixIcon: const Icon(Icons.search, size: 20),
                hintText: '搜 demo：零拷贝 / 卡顿 / 布局边界 / 缓存 …',
                hintStyle: const TextStyle(fontSize: 13),
                suffixIcon: _query.isEmpty
                    ? null
                    : IconButton(
                        icon: const Icon(Icons.close, size: 18),
                        tooltip: '清空',
                        onPressed: () {
                          _searchController.clear();
                          setState(() => _query = '');
                        },
                      ),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
            ),
          ),
          if (_query.isNotEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  '找到 $_matchedCount 个',
                  style: const TextStyle(fontSize: 12, color: Colors.grey),
                ),
              ),
            ),
          Expanded(
            child: groups.isEmpty
                ? const _EmptyHint()
                : ListView(
                    padding: const EdgeInsets.only(bottom: 32),
                    children: <Widget>[
                      for (final _DemoGroup group in groups) ...<Widget>[
                        _GroupHeader(group: group),
                        for (final _DemoEntry entry in group.entries)
                          _DemoRow(
                            entry: entry,
                            query: _query,
                          ),
                      ],
                    ],
                  ),
          ),
        ],
      ),
    );
  }

  /// 全部分组。同一条目只登记一次，分组只影响它出现在哪一段。
  List<_DemoGroup> _buildGroups() {
    return <_DemoGroup>[
      _DemoGroup(
        title: '渲染与交互',
        icon: Icons.layers_outlined,
        entries: <_DemoEntry>[
          _DemoEntry(
            icon: Icons.auto_awesome_mosaic,
            title: 'RepaintBoundary · 重绘边界',
            subtitle: '四种加法对比 paint 次数；单场景模式实测 Raster 帧耗时',
            keywords: <String>[
              '重绘', 'raster', '光栅化', 'paint', '图层', '帧耗时',
              '缓存', '掉帧', 'Repaint Rainbow',
            ],
            builder: (_) => const RepaintBoundaryPage(),
          ),
          _DemoEntry(
            icon: Icons.crop_free,
            title: '布局边界实验台',
            subtitle: 'parentUsesSize / sizedByParent / 紧约束如何决定 RelayoutBoundary',
            keywords: <String>[
              'RelayoutBoundary', '布局边界', '重布局', 'parentUsesSize',
              'sizedByParent', 'isTight', '紧约束', 'markNeedsLayout',
            ],
            builder: (_) => const LayoutBoundaryDemoPage(),
          ),
          _DemoEntry(
            icon: Icons.gesture,
            title: '手势机制',
            subtitle: '命中测试如何收集 HitTestResult、手势竞技场谁胜出、嵌套滚动为什么要让位',
            keywords: <String>[
              '命中测试', 'HitTest', '竞技场', '手势冲突', '嵌套滚动', '滑动冲突',
            ],
            builder: (_) => const GestureArenaPage(),
          ),
        ],
      ),
      _DemoGroup(
        title: '性能与内存',
        icon: Icons.speed_outlined,
        entries: <_DemoEntry>[
          _DemoEntry(
            icon: Icons.speed,
            title: '性能优化 Demo',
            subtitle: '卡顿、内存泄漏复现、GC 压力 vs 泄漏联合归因、DevTools 调试面板',
            keywords: <String>[
              '卡顿', '掉帧', '内存泄漏', 'GC', 'DevTools', '图片内存',
              '自定义 RepaintBoundary', 'Sliver', '懒加载', '定时器未取消',
              'AnimationController 未释放', 'ScrollController 未释放',
              'GIF 逐帧内存', 'BuildContext 被持有', '大内存占用',
            ],
            builder: (_) => const PerformanceApp(isMaterialApp: false),
          ),
          _DemoEntry(
            icon: Icons.bug_report,
            title: '内存泄漏记录',
            subtitle: 'leak_detector 已通过 LeakNavigatorObserver 全局挂载，这里看历史记录',
            keywords: <String>['leak_detector', '泄漏记录', '引用链', 'GC root'],
            builder: (_) => const LeakRecordPage(),
          ),
        ],
      ),
      _DemoGroup(
        title: '并发与原生',
        icon: Icons.memory,
        entries: <_DemoEntry>[
          _DemoEntry(
            icon: Icons.swap_horiz,
            title: 'TransferableTypedData · 零拷贝传 Isolate',
            subtitle: '普通 send 深拷贝 vs 所有权转移，拆开看拷贝发生在哪一步',
            keywords: <String>[
              '零拷贝', 'Isolate', 'materialize', '深拷贝', '大字节',
              'SendPort', '跨 isolate 传输',
            ],
            builder: (_) => const TransferableTypedDataPage(),
          ),
          _DemoEntry(
            icon: Icons.developer_board,
            title: 'C 日志核心（dart:ffi）',
            subtitle: '环形缓冲和级别过滤在 C 里，Dart 只做字符串转换',
            keywords: <String>['ffi', 'native', 'C 互操作', '环形缓冲', 'toNativeUtf8'],
            builder: (_) => const FfiLogPage(),
          ),
          _DemoEntry(
            icon: Icons.phone_iphone,
            title: 'Swift 原生页面',
            subtitle: 'SwiftUI + UIKit 混编，走 MethodChannel 从 Flutter 打开，只有 iOS 有',
            keywords: <String>[
              'MethodChannel', 'SwiftUI', 'UIKit', '混编', '原生页面',
            ],
            action: (BuildContext context) async {
              final NativePageResult result =
                  await NativePageChannel.openSwiftStudy();
              if (!result.isOpened && context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text(result.hint)),
                );
              }
            },
          ),
        ],
      ),
      _DemoGroup(
        title: '文档与媒体',
        icon: Icons.picture_as_pdf_outlined,
        entries: <_DemoEntry>[
          _DemoEntry(
            icon: Icons.picture_as_pdf,
            title: 'PDF 阅读器 · easy_pdf_viewer',
            subtitle: '打开 1000+ 页的内置 PDF：原生逐页栅格化，Dart 侧懒加载 + 缩放翻页',
            keywords: <String>[
              'PDF', 'easy_pdf_viewer', '阅读器', '翻页', '缩放', 'PdfRenderer',
              'CGPDFDocument', '大文件', '懒加载', 'lazyLoad',
            ],
            route: PdfViewerPage.route,
          ),
        ],
      ),
      _DemoGroup(
        title: '架构与工程',
        icon: Icons.account_tree_outlined,
        entries: <_DemoEntry>[
          _DemoEntry(
            icon: Icons.cloud_outlined,
            title: '天气应用（Clean Architecture）',
            subtitle: 'app / core / features 分层，Riverpod + Dio，Open-Meteo 实时天气',
            keywords: <String>[
              'Clean Architecture', '分层', 'Riverpod', 'Dio', '工程结构', '天气',
            ],
            route: weatherHomePath,
          ),
          _DemoEntry(
            icon: Icons.restore_page,
            title: '页面状态恢复 · 快照',
            subtitle: '状态存在页面外；切 Tab 后位置/草稿还在；内存告警分级释放',
            keywords: <String>['状态恢复', '快照', '内存告警', 'Tab 切换', '草稿'],
            builder: (_) => const PageRestorePage(),
          ),
          _DemoEntry(
            icon: Icons.video_collection_outlined,
            title: '视频实例池 · 两种场景',
            subtitle: '列表内联播放用池；跳详情页只传 position，不传实例',
            keywords: <String>[
              'video_player', '实例池', '播放器复用', '内联播放', '详情页',
            ],
            builder: (_) => const VideoPoolPage(),
          ),
        ],
      ),
      _DemoGroup(
        title: '组件与状态管理',
        icon: Icons.widgets_outlined,
        entries: <_DemoEntry>[
          _DemoEntry(
            icon: Icons.widgets,
            title: 'Flutter 实战 Demo',
            subtitle: '动画、绘制、Tab、列表，以及 bloc / getx / riverpod / provider 四种状态管理',
            keywords: <String>[
              '状态管理', 'Bloc', 'GetX', 'Riverpod', 'Provider', 'InheritedWidget',
              'CustomPaint', '打勾动画', 'Hero 动画', '交错动画', 'Stagger',
              'Future', 'Stream', 'compute', '手写 Isolate', 'Switch', 'Slider',
              'ListView 顶部空白', 'Tab 异常',
            ],
            builder: (_) => const FlutterDemoHomePage(title: 'flutter demo'),
          ),
        ],
      ),
      _DemoGroup(
        title: '算法',
        icon: Icons.functions,
        entries: <_DemoEntry>[
          _DemoEntry(
            icon: Icons.account_tree,
            title: '算法题',
            subtitle: '数组 / 链表 / 双指针 / 滑动窗口 / 单调栈 / DFS / 贪心 / 排序，共 9 类',
            keywords: <String>[
              '算法', '链表', '双指针', '滑动窗口', '单调栈', 'DFS', '贪心', '排序',
            ],
            builder: (_) => const AlgHomePage(title: 'ALG'),
          ),
        ],
      ),
    ];
  }
}

/// 一个分组：标题 + 组内条目。
class _DemoGroup {
  const _DemoGroup({
    required this.title,
    required this.icon,
    required this.entries,
  });

  /// 分组名，也是搜索时的匹配目标之一。
  final String title;

  /// 分组图标。
  final IconData icon;

  /// 组内条目。
  final List<_DemoEntry> entries;
}

/// 一个入口条目。跳转方式三选一：路由、直接 push、或触发一个动作。
class _DemoEntry {
  const _DemoEntry({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.keywords,
    this.builder,
    this.route,
    this.action,
  }) : assert(
          builder != null || route != null || action != null,
          'builder / route / action 至少给一个',
        );

  /// 条目前面的图标。
  final IconData icon;

  /// 条目名，也是搜索的主要匹配目标。
  final String title;

  /// 一句话说明它演示什么。
  final String subtitle;

  /// 搜索用的补充词：子列表里的条目名、同义词都放这里。
  final List<String> keywords;

  /// 直接 push 一个页面。
  final WidgetBuilder? builder;

  /// 走 GoRouter 的路径，URL 可寻址。
  final String? route;

  /// 触发一个动作而不是跳页面，比如调原生。
  final Future<void> Function(BuildContext context)? action;

  /// 关键词是否命中标题、副标题或补充词。
  bool matches(String query) {
    final String q = query.toLowerCase();
    if (title.toLowerCase().contains(q)) {
      return true;
    }
    if (subtitle.toLowerCase().contains(q)) {
      return true;
    }
    for (final String keyword in keywords) {
      if (keyword.toLowerCase().contains(q)) {
        return true;
      }
    }
    return false;
  }

  /// 命中的补充词，用来在卡片上标一句「这里也有」。
  ///
  /// 只有标题和副标题都没命中时才返回，否则重复显示没意义。
  List<String> matchedKeywords(String query) {
    if (query.isEmpty) {
      return const <String>[];
    }
    final String q = query.toLowerCase();
    if (title.toLowerCase().contains(q) ||
        subtitle.toLowerCase().contains(q)) {
      return const <String>[];
    }
    return keywords
        .where((String keyword) => keyword.toLowerCase().contains(q))
        .toList();
  }
}

/// 分组标题，粘在列表里当分隔。
class _GroupHeader extends StatelessWidget {
  const _GroupHeader({required this.group});

  /// 要显示的分组。
  final _DemoGroup group;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
      child: Row(
        children: <Widget>[
          Icon(group.icon, size: 16, color: theme.colorScheme.primary),
          const SizedBox(width: 6),
          Text(
            group.title,
            style: theme.textTheme.titleSmall?.copyWith(
              color: theme.colorScheme.primary,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(width: 6),
          Text(
            '${group.entries.length}',
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.outline,
            ),
          ),
        ],
      ),
    );
  }
}

/// 一条入口卡片。跳转方式按条目里填的那个字段决定。
class _DemoRow extends StatelessWidget {
  const _DemoRow({required this.entry, required this.query});

  /// 这个条目描述什么、怎么跳。
  final _DemoEntry entry;

  /// 当前搜索词，用来标出命中位置；空串表示没在搜索。
  final String query;

  void _open(BuildContext context) {
    final String? path = entry.route;
    if (path != null) {
      pushRoute(context, path);
      return;
    }
    final WidgetBuilder? pageBuilder = entry.builder;
    if (pageBuilder != null) {
      Navigator.of(context).push(MaterialPageRoute<void>(builder: pageBuilder));
      return;
    }
    entry.action!(context);
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final List<String> hits = entry.matchedKeywords(query);
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => _open(context),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 8, 12),
          child: Row(
            children: <Widget>[
              Icon(entry.icon, size: 28),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(entry.title, style: theme.textTheme.titleSmall),
                    const SizedBox(height: 3),
                    Text(
                      entry.subtitle,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.outline,
                      ),
                    ),
                    if (hits.isNotEmpty) ...<Widget>[
                      const SizedBox(height: 3),
                      Text(
                        '含：${hits.join('、')}',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.primary,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              Icon(
                Icons.chevron_right,
                size: 20,
                color: theme.colorScheme.outline,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 搜不到时的提示，顺手给几个能搜到的词。
class _EmptyHint extends StatelessWidget {
  const _EmptyHint();

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Icon(Icons.search_off, size: 40, color: Colors.grey.shade400),
            const SizedBox(height: 10),
            const Text(
              '没找到匹配的 demo',
              style: TextStyle(fontSize: 14, fontWeight: FontWeight.w500),
            ),
            const SizedBox(height: 6),
            const Text(
              '试试：零拷贝 / 卡顿 / 布局边界 / 状态管理 / 手势',
              style: TextStyle(fontSize: 12, color: Colors.grey),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }
}

/// 历史泄漏记录的列表页。
///
/// 记录由 leak_detector 在 Debug 下写入本地 sqlite，正文不在这里做二次分析，
/// 点开单条交给库自带的 [showLeakedInfoPage] 展示引用链。
class LeakRecordPage extends StatefulWidget {
  const LeakRecordPage({Key? key}) : super(key: key);

  @override
  State<LeakRecordPage> createState() => _LeakRecordPageState();
}

class _LeakRecordPageState extends State<LeakRecordPage> {
  late Future<List<LeakedInfo>> _records;

  @override
  void initState() {
    super.initState();
    _records = getLeakedRecording();
  }

  String _formatTime(LeakedInfo info) {
    final int? ms = info.timestamp;
    if (ms == null) {
      return '时间未知';
    }
    final DateTime time = DateTime.fromMillisecondsSinceEpoch(ms);
    String two(int v) => v.toString().padLeft(2, '0');
    return '${time.year}-${two(time.month)}-${two(time.day)} '
        '${two(time.hour)}:${two(time.minute)}:${two(time.second)}';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('内存泄漏记录'),
        actions: <Widget>[
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: () => setState(() => _records = getLeakedRecording()),
          ),
        ],
      ),
      body: FutureBuilder<List<LeakedInfo>>(
        future: _records,
        builder: (BuildContext context,
            AsyncSnapshot<List<LeakedInfo>> snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) {
            return Center(child: Text('读取失败：${snapshot.error}'));
          }
          final List<LeakedInfo> records = snapshot.data ?? const <LeakedInfo>[];
          if (records.isEmpty) {
            return const Center(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: Text(
                  '还没有记录。\n\n泄漏检测只在 Debug 下生效，'
                  '并且需要退出页面后再等一小会儿才会写库。',
                  textAlign: TextAlign.center,
                ),
              ),
            );
          }
          return ListView.separated(
            itemCount: records.length,
            separatorBuilder: (_, __) => const Divider(height: 1),
            itemBuilder: (BuildContext context, int index) {
              final LeakedInfo info = records[index];
              return ListTile(
                leading: const Icon(Icons.link),
                title: Text(_formatTime(info)),
                subtitle: Text(
                  '${info.gcRootType ?? "未知 GC root"} · '
                  '引用链 ${info.retainingPath.length} 节',
                ),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => showLeakedInfoPage(context, info),
              );
            },
          );
        },
      ),
    );
  }
}
