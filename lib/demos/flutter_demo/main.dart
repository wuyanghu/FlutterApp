import 'package:flutter_app/demos/flutter_demo/painting/renderobject_paint/done_widget.dart';
import 'package:flutter_app/demos/flutter_demo/state_management/provider/shopping.dart';
import 'package:flutter_app/demos/flutter_demo/painting/renderobject_paint/custom_checkbox_page.dart';
import 'package:flutter_app/demos/flutter_demo/painting/custom_paint/custom_paint_page.dart';
import 'package:flutter_app/demos/flutter_demo/painting/custom_paint/gradient_circular_progress_indicator_page.dart';
import 'package:flutter_app/demos/flutter_demo/painting/custom_paint/turn_box_page.dart';
import 'package:flutter_app/demos/flutter_demo/state_management/inherited_widget/share_data_widget.dart';
import 'package:flutter_app/demos/flutter_demo/state_management/provider/provider_demo.dart';
import 'package:flutter_app/demos/flutter_demo/state_management/provider/share_provider_page.dart';
import 'package:flutter_app/demos/flutter_demo/state_management/bloc/bloc_demo_page.dart';
import 'package:flutter_app/demos/flutter_demo/state_management/bloc/bloc_example.dart';
import 'package:flutter_app/demos/flutter_demo/state_management/getx/get_page.dart';
import 'package:flutter_app/demos/flutter_demo/state_management/riverpod/riverpod_demo_page.dart';
import 'package:flutter_app/demos/flutter_demo/switch/switch_demo.dart';
import 'package:flutter_app/demos/flutter_demo/tab_demo/tab_demo.dart';
import 'package:flutter_app/demos/flutter_demo/util/util.dart';
import 'package:flutter_app/demos/layout_boundary/layout_boundary_page.dart';
import 'package:flutter_app/demos/feed_demo/ui/feed_page.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'dart:isolate';
import 'animations/custom_hero_page.dart';
import 'animations/custom_route_animation.dart';
import 'animations/flutter_hero_page.dart';
import 'animations/scale_animation1_page.dart';
import 'animations/scale_animation2_page.dart';
import 'animations/scale_animation_page.dart';
import 'animations/stagger_animation_page.dart';
import 'async_example/future_example.dart';
import 'async_example/stream_example.dart';
import 'flutter_in_action/wp_chapters_screen.dart';
import 'list_demo/list_page.dart';
import 'slider/symmetric_slider_demo.dart';
import 'package:flutter_app/demos/leak_detector/leak_detector.dart';
import 'package:flutter/widgets.dart';
import 'package:sentry_flutter/sentry_flutter.dart';
import 'package:flutter_app/demos/flutter_demo/video_player.dart';
import 'package:flutter_app/demos/widgets/demo_list.dart';
import 'package:flutter_app/router/app_router.dart';

/// 单独跑这个目录时用：`flutter run -t lib/demos/flutter_demo/main.dart`。
///
/// 主工程入口是 lib/main.dart，那边走 GoRouter；这里没有 Router，靠
/// [appRouteTable] 的命名路由兜底。类名不叫 MyApp 是为了不和主入口重名。
void main() {
  runApp(const FlutterDemoStandaloneApp());
}

class FlutterDemoStandaloneApp extends StatelessWidget {
  const FlutterDemoStandaloneApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Flutter Demo',
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: Colors.deepPurple),
        useMaterial3: true,
      ),
      home: const FlutterDemoHomePage(
        title: 'Flutter Demo Home Page',
        hideAppBar: false,
      ),
      routes: appRouteTable,
    );
  }
}

class FlutterDemoHomePage extends StatefulWidget {
  const FlutterDemoHomePage({super.key, required this.title, this.hideAppBar});
  final String title;
  final bool? hideAppBar;

  @override
  State<FlutterDemoHomePage> createState() => _FlutterDemoHomePageState();
}

class _FlutterDemoHomePageState extends State<FlutterDemoHomePage> {
  /// 所有入口按功能分组。route 和 action 二选一：
  /// 有 route 就 pushNamed，没有就走 action。
  late final List<DemoSection> _sections = <DemoSection>[
    DemoSection(
      title: '实战章节',
      icon: Icons.menu_book_outlined,
      items: <DemoItem>[
        DemoItem('flutter 实战', 'WPChaters', route: WPChaters.route),
      ],
    ),
    DemoSection(
      title: '内容 Feed',
      icon: Icons.dynamic_feed_outlined,
      items: <DemoItem>[
        DemoItem(
          'Square Feed Demo',
          '长列表 / 富文本 / 乐观更新 / 视频实例池',
          action: (BuildContext context) {
            Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => const FeedPage(),
              ),
            );
          },
        ),
      ],
    ),
    DemoSection(
      title: '状态管理',
      icon: Icons.account_tree_outlined,
      items: <DemoItem>[
        DemoItem('InheritedWidget 数据共享', '7.2 InheritedWidgetTestRoute',
            route: InheritedWidgetTestRoute.route),
        DemoItem('Provider 跨组件共享', '7.3 ProviderRoute',
            route: ProviderRoute.route),
        DemoItem('Provider Demo', 'ProviderDemo',
            route: ProviderDemo.route),
        DemoItem('ShareProviderPage', '同一个 Provider 多处消费',
            route: ShareProviderPage.route),
        DemoItem('Bloc Demo', 'BlocDemoPage', route: BlocDemoPage.route),
        DemoItem('Bloc 官方 demo', 'BlocExample', route: BlocExample.route),
        DemoItem('GetX', 'GetPage', route: GetPage.route),
        DemoItem('Riverpod', 'RiverpodDemoPage',
            route: RiverpodDemoPage.route),
      ],
    ),
    DemoSection(
      title: '自绘与渲染',
      icon: Icons.brush_outlined,
      items: <DemoItem>[
        DemoItem('CustomPaint 五子棋盘', 'CustomPaintPage',
            route: CustomPaintPage.route),
        DemoItem('渐变环形进度条', 'GradientCircularProgressPage',
            route: GradientCircularProgressPage.route),
        DemoItem('TurnBox 旋转', 'TurnBoxPage', route: TurnBoxPage.route),
        DemoItem('自定义 Checkbox', 'CustomCheckboxPage',
            route: CustomCheckboxPage.route),
        DemoItem('Done 打勾动画', 'DonePage', route: DonePage.route),
        DemoItem(
          '布局边界实验台',
          'parentUsesSize / sizedByParent 如何决定 RelayoutBoundary',
          action: (BuildContext context) {
            Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => const LayoutBoundaryDemoPage(),
              ),
            );
          },
        ),
      ],
    ),
    DemoSection(
      title: '动画',
      icon: Icons.animation,
      items: <DemoItem>[
        DemoItem('缩放动画（基础）', 'ScaleAnimationRoute',
            route: ScaleAnimationRoute.route),
        DemoItem('AnimatedImage 逐帧缩放', 'ScaleAnimationRoute1',
            route: ScaleAnimationRoute1.route),
        DemoItem('AnimatedBuilder 缩放', 'ScaleAnimationRoute2',
            route: ScaleAnimationRoute2.route),
        DemoItem('自定义路由动画', 'CustomRouteAnimation',
            route: CustomRouteAnimation.route),
        DemoItem('自定义 Hero 动画', 'CustomHeroAnimation',
            route: CustomHeroAnimation.route),
        DemoItem('Hero 动画', 'HeroAnimationRouteA',
            route: HeroAnimationRouteA.route),
        DemoItem('交错动画 Stagger', 'StaggerRoute', route: StaggerRoute.route),
      ],
    ),
    DemoSection(
      title: '常用组件',
      icon: Icons.widgets_outlined,
      items: <DemoItem>[
        DemoItem('Symmetric Slider', 'SymmetricSliderDemo',
            route: SymmetricSliderDemo.route),
        DemoItem('Switch', 'SwitchDemo', route: SwitchDemo.route),
        DemoItem('Tab 异常示例', 'TabDemo', route: TabDemo.route),
        DemoItem('ListView 顶部空白', 'ListPage', route: ListPage.route),
      ],
    ),
    DemoSection(
      title: '异步与并发',
      icon: Icons.bolt_outlined,
      items: <DemoItem>[
        DemoItem('Future 探究', 'FutureExample', route: FutureExample.route),
        DemoItem('Stream', 'StreamExample', route: StreamExample.route),
        DemoItem('compute() 开 Isolate', '结果打在控制台',
            action: (BuildContext context) {
          IsolateExample().computeExample();
        }),
        DemoItem('手写 Isolate', '结果打在控制台',
            action: (BuildContext context) {
          IsolateExample().startIsolate();
        }),
      ],
    ),
    DemoSection(
      title: '监控与调试',
      icon: Icons.monitor_heart_outlined,
      items: <DemoItem>[
        DemoItem('内存泄漏记录', 'leak_detector 历史记录',
            action: (BuildContext context) {
          getLeakedRecording().then((List<LeakedInfo> infoList) {
            showLeakedInfoListPage(context, infoList);
          });
        }),
        DemoItem('Sentry 读取本地 json', 'asset-bundle 事务埋点',
            action: (BuildContext context) async {
          final SentrySpanV2 span =
              Sentry.startInactiveSpan('asset-bundle-transaction-1');
          await DefaultAssetBundle.of(context)
              .loadString('assets/markdown.md');
          span.status = SentrySpanStatusV2.ok;
          span.end();
        }),
        DemoItem('video_player 播放', 'VideoPlayerPage',
            route: VideoPlayerPage.route),
      ],
    ),
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: widget.hideAppBar == true
          ? null
          : AppBar(
              backgroundColor: Theme.of(context).colorScheme.inversePrimary,
              title: Text(widget.title),
            ),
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

void isolateFunction(SendPort sendPort) {
  sendPort.send('Hello from Isolate!');
}
