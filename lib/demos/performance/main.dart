import 'dart:math';
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_app/demos/performance/performance/custom_single_scroll_view.dart';
import 'package:flutter_app/demos/gc_jank/gc_jank_page.dart';
import 'package:flutter_app/demos/performance/performance/time_consuming_page.dart';
import 'package:flutter_app/demos/widgets/demo_list.dart';
import 'package:flutter_app/router/app_router.dart';
import 'package:sentry_flutter/sentry_flutter.dart';

import 'dev_tools_demo/screens/shrinklists.dart';
import 'dev_tools_demo/screens/slivers.dart';
import 'performance/custom_painter_page.dart';
import 'lazy/lazy_main.dart';

import 'memory/gif_memory_page.dart';
import 'memory/leak_single_child_view_page.dart';
import 'memory/load_img_page.dart';
import 'memory/memory_leak_big_page.dart';
import 'memory/memory_leak_buildcontext_page.dart';
import 'memory/memory_leak_file_read_page.dart';
import 'memory/memory_leak_scale_animiation_page.dart';
import 'memory/memory_leak_time_page.dart';

void main() {
  debugProfilePaintsEnabled = true;
  debugProfileLayoutsEnabled = true;
  debugRepaintRainbowEnabled = true;
  runApp(const PerformanceApp());
}

void main2() {
  PictureRecorder recorder = PictureRecorder();

  ContainerLayer containerLayer = ContainerLayer();
  PaintingContext paintingContext = PaintingContext(containerLayer, Rect.zero);

  Paint circle1Paint = Paint();
  circle1Paint.color = Colors.blue;

  // 注释1
  // paintingContext.canvas.save();

  // 对画布进行裁剪
  //
  paintingContext.canvas.clipRect(
      Rect.fromCenter(center: Offset(400, 400), width: 280, height: 600));

  // 在裁剪后的画布上画一个⭕️
  //
  paintingContext.canvas.drawCircle(Offset(400, 400), 300, circle1Paint);

  // 注释2
  // paintingContext.canvas.restore();

  void _painter(PaintingContext context, Offset offset) {
    Paint circle2Paint = Paint();
    circle2Paint.color = Colors.red;
    context.canvas.drawCircle(Offset(400, 400), 250, circle2Paint);
  }

  // 通过 pushClipRect 方法再次执行裁剪
  // 注意此处 needsCompositing 参数为 true
  //
  paintingContext.pushClipRect(
    true,
    Offset.zero,
    Rect.fromCenter(center: Offset(500, 400), width: 200, height: 200),
    _painter,
  );

  Paint circle3Paint = Paint();
  circle3Paint.color = Colors.yellow;

  // 再次画一个⭕️
  //
  paintingContext.canvas.drawCircle(Offset(400, 800), 300, circle3Paint);
  paintingContext.stopRecordingIfNeeded();

  // 绘制结束，生成Picture
  //
  Picture picture = recorder.endRecording();

  SceneBuilder sceneBuilder = SceneBuilder();
  sceneBuilder.pushOffset(0, 0);
  // 将 picture 送入 SceneBuilder
  //
  sceneBuilder.addPicture(Offset(0, 0), picture);
  sceneBuilder.pop();
// 生成 Scene
  //
  Scene scene = sceneBuilder.build();

  window.onDrawFrame = () {
    // 将 scene 送入 Engine 层进行渲染显示
    //
    window.render(scene);
  };
  window.scheduleFrame();
}

class PerformanceApp extends StatelessWidget {
  final bool? isMaterialApp;
  const PerformanceApp({
    Key? key,
    this.isMaterialApp = true,
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    if (isMaterialApp == true) {
      return MaterialApp(
        title: '性能 Demo',
        // showPerformanceOverlay: true,
        theme: ThemeData(
          primarySwatch: Colors.blue,
        ),
        home: const PerformanceHomePage(title: '性能 Demo'),
        // 单跑这个目录时没有 GoRouter，退回命名路由；路由内容仍然来自 lib/router
        routes: appRouteTable,
      );
    }
    return const PerformanceHomePage(title: '性能 Demo');
  }
}

class PerformanceHomePage extends StatefulWidget {
  const PerformanceHomePage({Key? key, this.title}) : super(key: key);
  final String? title;

  @override
  State<PerformanceHomePage> createState() => _PerformanceHomePageState();
}

class _PerformanceHomePageState extends State<PerformanceHomePage> {
  /// 先看卡顿，再看内存泄漏 —— 和排查顺序一致。
  late final List<DemoSection> _sections = <DemoSection>[
    DemoSection(
      title: '渲染与卡顿',
      icon: Icons.speed_outlined,
      items: <DemoItem>[
        DemoItem(
          '复杂计算导致掉帧',
          'TimeConsumingPage',
          action: (_) => pushPage(TimeConsumingPage('复杂耗时计算时，UI 也会卡顿')),
        ),
        DemoItem(
          '自定义 RepaintBoundary',
          'CustomPainterPage',
          action: (_) => pushPage(CustomPainterPage('自定义RepaintBoundary')),
        ),
        DemoItem(
          '懒加载合集（Rive 动画）',
          'LazyPage',
          action: (_) => pushPage(LazyPage('Lazy Performance Demos')),
        ),
        DemoItem(
          '自定义 ScrollView 卡顿',
          'CustomSingleChildScrollView',
          action: (_) => pushPage(CustomSingleChildScrollView('自定义scrollView，卡顿')),
        ),
        DemoItem(
          'DevTools · 列表',
          'WrappedListsPage',
          action: (_) => pushPage(WrappedListsPage()),
        ),
        DemoItem(
          'DevTools · Sliver',
          'SliversPage',
          action: (_) => pushPage(SliversPage()),
        ),
      ],
    ),
    DemoSection(
      title: '内存泄漏',
      icon: Icons.memory,
      items: <DemoItem>[
        DemoItem(
          '大内存占用',
          'BigMemoryPage',
          action: (_) => pushPage(BigMemoryPage()),
        ),
        DemoItem(
          '图片未释放',
          'LoadImgPage',
          action: (_) => pushPage(LoadImgPage()),
        ),
        DemoItem(
          'GIF 逐帧内存 · 全解码 vs 按需',
          'GifMemoryPage',
          action: (_) => pushPage(const GifMemoryPage()),
        ),
        DemoItem(
          '定时器未取消',
          'MemoryLeakTimePage',
          action: (_) => pushPage(MemoryLeakTimePage()),
        ),
        DemoItem(
          'SingleChildScrollView 未释放',
          'LeakSingleChildViewPage',
          action: (_) => pushPage(LeakSingleChildViewPage()),
        ),
        DemoItem(
          'BuildContext 被持有',
          'MemoryLeakBuildcontextPage',
          action: (_) => pushPage(MemoryLeakBuildcontextPage()),
        ),
        DemoItem(
          'AnimationController 未释放',
          'MemoryLeakScaleAnimationPage',
          action: (_) => pushPage(MemoryLeakScaleAnimationPage()),
        ),
        DemoItem(
          'ScrollController 未释放',
          'MemoryLeakScrollControllerPage',
          action: (_) => pushPage(MemoryLeakScrollControllerPage()),
        ),
        DemoItem(
          '文件分片读取',
          'MemoryLeakFileReadPage',
          action: (_) => pushPage(MemoryLeakFileReadPage()),
        ),
      ],
    ),
    DemoSection(
      title: '卡顿 × 内存联合归因',
      icon: Icons.show_chart,
      items: <DemoItem>[
        DemoItem(
          'GC 压力 vs 泄漏 · 对时间线',
          'GcJankPage',
          action: (_) => pushPage(GcJankPage()),
        ),
      ],
    ),
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: widget.title?.isNotEmpty == true
          ? AppBar(
              title: Text(widget.title!),
            )
          : null,
      body: ListView(
        padding: const EdgeInsets.fromLTRB(12, 12, 12, 24),
        children: <Widget>[
          for (final DemoSection section in _sections)
            DemoSectionCard(section: section),
        ],
      ),
    );
  }

  void pushPage(Widget page) async {
    // 路由名用 runtimeType，Sentry 的路由追踪才分得清是哪个页面
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => page,
        settings: RouteSettings(name: "${page.runtimeType}"),
      ),
    );
  }
}
