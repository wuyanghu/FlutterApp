import 'package:flutter/material.dart';
import 'package:flutter_app/my_app/ffi/ffi_log_page.dart';
import 'package:flutter_app/my_app/native_page/native_page_channel.dart';
import 'package:flutter_app/demos/alg/main.dart' show AlgHomePage;
import 'package:flutter_app/demos/gesture/gesture_arena_page.dart'
    show GestureArenaPage;
import 'package:flutter_app/demos/flutter_demo/main.dart' show FlutterDemoHomePage;
import 'package:flutter_app/demos/leak_detector/leak_detector.dart'
    show LeakedInfo, getLeakedRecording, showLeakedInfoPage;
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
class DemosPage extends StatelessWidget {
  const DemosPage({Key? key, this.hideAppBar = false}) : super(key: key);

  /// 作为首页的 Tab 内容时置 true：标题栏由宿主 AppBar 提供，
  /// 否则会出现上下两条标题栏。
  final bool hideAppBar;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: hideAppBar ? null : AppBar(title: const Text('Demos')),
      body: ListView(
        padding: const EdgeInsets.symmetric(vertical: 8),
        children: <Widget>[

          _DemoTile(
            icon: Icons.widgets,
            title: 'Flutter 实战 Demo',
            subtitle: '动画、绘制、Tab、列表，以及 bloc / getx / riverpod / provider 四种状态管理',
            builder: (_) => const FlutterDemoHomePage(
              title: 'flutter demo',
            ),
          ),
          _DemoTile(
            icon: Icons.account_tree,
            title: '算法题',
            subtitle: '数组 / 链表 / 双指针 / 滑动窗口 / 单调栈 / DFS / 贪心 / 排序，共 9 类',
            builder: (_) => const AlgHomePage(title: 'ALG'),
          ),
          _DemoTile(
            icon: Icons.gesture,
            title: '手势机制',
            subtitle: '命中测试如何收集 HitTestResult、手势竞技场谁胜出、嵌套滚动为什么要让位',
            builder: (_) => const GestureArenaPage(),
          ),
          _DemoTile(
            icon: Icons.speed,
            title: '性能优化 Demo',
            subtitle: '卡顿、内存泄漏复现、GC 压力 vs 泄漏联合归因、DevTools 调试面板',
            builder: (_) => const PerformanceApp(isMaterialApp: false),
          ),
          _DemoTile(
            icon: Icons.video_collection_outlined,
            title: '视频实例池 · 两种场景',
            subtitle: '列表内联播放用池；跳详情页只传 position，不传实例',
            builder: (_) => const VideoPoolPage(),
          ),
          _DemoTile(
            icon: Icons.restore_page,
            title: '页面状态恢复 · 快照',
            subtitle: '状态存在页面外；切 Tab 后位置/草稿还在；内存告警分级释放',
            builder: (_) => const PageRestorePage(),
          ),
          _DemoTile(
            icon: Icons.auto_awesome_mosaic,
            title: 'RepaintBoundary · 四种加法对比',
            subtitle: '不加 / 包静态 / 包错 / 包动画，看 paint 次数谁涨谁不涨',
            builder: (_) => const RepaintBoundaryPage(),
          ),
          _DemoTile(
            icon: Icons.swap_horiz,
            title: 'TransferableTypedData · 零拷贝传 Isolate',
            subtitle: '普通 send 深拷贝 vs 所有权转移，拆开看拷贝发生在哪一步',
            builder: (_) => const TransferableTypedDataPage(),
          ),
          _DemoTile(
            icon: Icons.cloud_outlined,
            title: '天气应用（Clean Architecture）',
            subtitle: 'app / core / features 分层，Riverpod + Dio，Open-Meteo 实时天气',
            route: weatherHomePath,
          ),
          _DemoTile(
            icon: Icons.memory,
            title: 'C 日志核心（dart:ffi）',
            subtitle: '环形缓冲和级别过滤在 C 里，Dart 只做字符串转换',
            builder: (_) => const FfiLogPage(),
          ),
          _DemoTile(
            icon: Icons.bug_report,
            title: '内存泄漏记录',
            subtitle: 'leak_detector 已通过 LeakNavigatorObserver 全局挂载，这里看历史记录',
            builder: (_) => const LeakRecordPage(),
          ),
          _DemoActionTile(
            icon: Icons.phone_iphone,
            title: 'Swift 原生页面',
            subtitle: 'SwiftUI + UIKit 混编，走 MethodChannel 从 Flutter 打开，只有 iOS 有',
            onTap: (BuildContext context) async {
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
    );
  }
}

/// 跳转到 Flutter 页面的入口。
///
/// `route` 和 `builder` 二选一：有路由常量的走 GoRouter（URL 可寻址），
/// 没有的（内嵌子首页）仍旧直接 push 一个 widget。
class _DemoTile extends StatelessWidget {
  const _DemoTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    this.builder,
    this.route,
  }) : assert(builder != null || route != null, 'builder 和 route 至少给一个');

  final IconData icon;
  final String title;
  final String subtitle;
  final WidgetBuilder? builder;
  final String? route;

  @override
  Widget build(BuildContext context) {
    return _DemoCard(
      icon: icon,
      title: title,
      subtitle: subtitle,
      onTap: () {
        final String? path = route;
        if (path != null) {
          pushRoute(context, path);
          return;
        }
        Navigator.of(context).push(
          MaterialPageRoute<void>(builder: builder!),
        );
      },
    );
  }
}

/// 触发一次动作的入口，比如调原生页面。
class _DemoActionTile extends StatelessWidget {
  const _DemoActionTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final Future<void> Function(BuildContext context) onTap;

  @override
  Widget build(BuildContext context) {
    return _DemoCard(
      icon: icon,
      title: title,
      subtitle: subtitle,
      onTap: () {
        onTap(context);
      },
    );
  }
}

class _DemoCard extends StatelessWidget {
  const _DemoCard({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      child: ListTile(
        leading: Icon(icon, size: 32),
        title: Text(title),
        subtitle: Text(subtitle),
        trailing: const Icon(Icons.chevron_right),
        onTap: onTap,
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
