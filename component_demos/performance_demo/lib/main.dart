import 'dart:math';
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:performance_demo/performance/custom_single_scroll_view.dart';
import 'package:performance_demo/performance/time_consuming_page.dart';
import 'package:sentry_flutter/sentry_flutter.dart';

import 'dev_tools_demo/screens/shrinklists.dart';
import 'dev_tools_demo/screens/slivers.dart';
import 'performance/custom_painter_page.dart';
import 'lazy/iv_builder_page.dart';
import 'lazy/iv_builder_table_page.dart';
import 'lazy/iv_slow_page.dart';
import 'lazy/lazy_main.dart';
import 'lazy/list_view_builder_page.dart';
import 'lazy/procedural_generation_page.dart';
import 'lazy/single_child_scroll_view_page.dart';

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
        routes: routes,
      );
    }
    return const PerformanceHomePage(title: '性能 Demo');
  }

  static Map<String, WidgetBuilder> routes = <String, Widget Function(BuildContext)>{
    SingleChildScrollViewPage.routeName: (BuildContext context) =>
        SingleChildScrollViewPage(),
    ListViewBuilderPage.routeName: (BuildContext context) =>
        ListViewBuilderPage(),
    IVSlowPage.routeName: (BuildContext context) => IVSlowPage(),
    IVBuilderPage.routeName: (BuildContext context) => IVBuilderPage(),
    IVBuilderTablePage.routeName: (BuildContext context) =>
        IVBuilderTablePage(),
    ProceduralGenerationPage.routeName: (BuildContext context) =>
        ProceduralGenerationPage(),
    BigMemoryPage.route: (BuildContext context) => BigMemoryPage(),
    LoadImgPage.route: (BuildContext context) => LoadImgPage(),
    MemoryLeakTimePage.route: (BuildContext context) => MemoryLeakTimePage(),
    LeakSingleChildViewPage.route: (BuildContext context) =>
        LeakSingleChildViewPage(),
    MemoryLeakBuildcontextPage.route: (BuildContext context) =>
        MemoryLeakBuildcontextPage(),
    MemoryLeakScaleAnimationPage.route: (BuildContext context) =>
        MemoryLeakScaleAnimationPage(),
    MemoryLeakScrollControllerPage.route: (BuildContext context) =>
        MemoryLeakScrollControllerPage(),
    MemoryLeakFileReadPage.route: (BuildContext context) =>
        MemoryLeakFileReadPage(),
  };
}

class PerformanceHomePage extends StatefulWidget {
  const PerformanceHomePage({Key? key, this.title}) : super(key: key);
  final String? title;

  @override
  State<PerformanceHomePage> createState() => _PerformanceHomePageState();
}

class _Foo {
  int foo() => 42;
}

class _PerformanceHomePageState extends State<PerformanceHomePage> {
  int _counter = 0;
  _Foo _bar() => _Foo();

  void _incrementCounter() {
    setState(() {
      _counter++;
    });
  }

  @override
  Widget build(BuildContext context) {
    List<String> titles = [
      "复杂耗时计算时,也会UI也会卡顿",
      "自定义RepaintBoundary",
      "Lazy Performance Demos",
      "自定义scrollView，卡顿",
      "dev_tools_demo",
      "dev_tools_demo2",
      "内存泄漏-大内存",
      "内存泄漏-图片",
      "内存泄漏-time",
      "内存泄漏-singleChildView",
      "内存泄漏-buildContext",
      "内存泄漏-AnimationController",
      "内存泄漏-scrollController",
      "内存泄漏-文件分片",
    ];
    return Scaffold(
      appBar: widget.title?.isNotEmpty == true
          ? AppBar(
              title: Text(widget.title!),
            )
          : null,
      body: ListView.builder(
        itemBuilder: (BuildContext context, int index) {
          return Container(
            color: Colors.white,
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
            child: GestureDetector(
              onTap: () {
                if (index == 0) {
                  pushPage(TimeConsumingPage(titles[index]));
                } else if (index == 1) {
                  pushPage(CustomPainterPage(titles[index]));
                } else if (index == 2) {
                  pushPage(LazyPage(titles[index]));
                } else if (index == 3) {
                  pushPage(CustomSingleChildScrollView(titles[index]));
                } else if (index == 4) {
                  pushPage(WrappedListsPage());
                } else if (index == 5) {
                  pushPage(SliversPage());
                } else if (index == 6) {
                  pushPage(BigMemoryPage());
                } else if (index == 7) {
                  pushPage(LoadImgPage());
                } else if (index == 8) {
                  pushPage(MemoryLeakTimePage());
                } else if (index == 9) {
                  pushPage(LeakSingleChildViewPage());
                } else if (index == 10) {
                  pushPage(MemoryLeakBuildcontextPage());
                } else if (index == 11) {
                  pushPage(MemoryLeakScaleAnimationPage());
                } else if (index == 12) {
                  pushPage(MemoryLeakScrollControllerPage());
                } else if (index == 13) {
                  pushPage(MemoryLeakFileReadPage());
                } else if (index == 6) {
                  pushPage(BigMemoryPage());
                } else if (index == 7) {
                  pushPage(LoadImgPage());
                } else if (index == 8) {
                  pushPage(MemoryLeakTimePage());
                } else if (index == 9) {
                  pushPage(LeakSingleChildViewPage());
                } else if (index == 10) {
                  pushPage(MemoryLeakBuildcontextPage());
                } else if (index == 11) {
                  pushPage(MemoryLeakScaleAnimationPage());
                } else if (index == 12) {
                  pushPage(MemoryLeakScrollControllerPage());
                } else if (index == 13) {
                  pushPage(MemoryLeakFileReadPage());
                }
              },
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      titles[index],
                      style: TextStyle(fontSize: 16),
                    ),
                  )
                ],
              ),
            ),
          );
        },
        itemCount: titles.length,
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: _incrementCounter,
        tooltip: 'Increment',
        child: const Icon(Icons.add),
      ), // This trailing comma makes auto-formatting nicer for build methods.
    );
  }

  void pushPage(Widget page) async {
    // final transaction = Sentry.startTransaction(
    //   'load-${page.runtimeType}-page',
    //   'ui.load',
    //   bindToScope: true,
    // );

    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => page,
        settings: RouteSettings(name: "${page.runtimeType}"),
      ),
    );
    // print("pushPage pop");
    // transaction.finish(status: const SpanStatus.ok());
  }
}
