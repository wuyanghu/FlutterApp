import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_app/my_app/circle_of_friends/circle_page.dart';
import 'package:flutter_app/my_app/login/login.dart';
import 'package:flutter_app/my_app/tabbar/my_home_page.dart';
import 'package:flutter_app/demos/flutter_demo/animations/custom_hero_page.dart';
import 'package:flutter_app/demos/flutter_demo/animations/custom_route_animation.dart';
import 'package:flutter_app/demos/flutter_demo/animations/flutter_hero_page.dart';
import 'package:flutter_app/demos/flutter_demo/animations/scale_animation1_page.dart';
import 'package:flutter_app/demos/flutter_demo/animations/scale_animation2_page.dart';
import 'package:flutter_app/demos/flutter_demo/animations/scale_animation_page.dart';
import 'package:flutter_app/demos/flutter_demo/animations/stagger_animation_page.dart';
import 'package:flutter_app/demos/flutter_demo/async_example/future_example.dart';
import 'package:flutter_app/demos/flutter_demo/async_example/stream_example.dart';
import 'package:flutter_app/demos/flutter_demo/flutter_in_action/wp_chapters_screen.dart';
import 'package:flutter_app/demos/flutter_demo/list_demo/list_page.dart';
import 'package:flutter_app/demos/flutter_demo/slider/symmetric_slider_demo.dart';
import 'package:flutter_app/demos/flutter_demo/state_management/bloc/bloc_demo_page.dart';
import 'package:flutter_app/demos/flutter_demo/state_management/bloc/bloc_example.dart';
import 'package:flutter_app/demos/flutter_demo/state_management/getx/get_page.dart';
import 'package:flutter_app/demos/flutter_demo/state_management/inherited_widget/share_data_widget.dart';
import 'package:flutter_app/demos/flutter_demo/state_management/provider/provider_demo.dart';
import 'package:flutter_app/demos/flutter_demo/state_management/provider/share_provider_page.dart';
import 'package:flutter_app/demos/flutter_demo/state_management/provider/shopping.dart';
import 'package:flutter_app/demos/flutter_demo/state_management/riverpod/riverpod_demo_page.dart';
import 'package:flutter_app/demos/flutter_demo/switch/switch_demo.dart';
import 'package:flutter_app/demos/flutter_demo/tab_demo/tab_demo.dart';
import 'package:flutter_app/demos/flutter_demo/video_player.dart';
import 'package:flutter_app/demos/flutter_demo/painting/custom_paint/custom_paint_page.dart';
import 'package:flutter_app/demos/flutter_demo/painting/custom_paint/gradient_circular_progress_indicator_page.dart';
import 'package:flutter_app/demos/flutter_demo/painting/custom_paint/turn_box_page.dart';
import 'package:flutter_app/demos/flutter_demo/painting/renderobject_paint/custom_checkbox_page.dart';
import 'package:flutter_app/demos/flutter_demo/painting/renderobject_paint/done_widget.dart';
import 'package:flutter_app/demos/pdf/pdf_viewer_page.dart';
import 'package:flutter_app/demos/performance/lazy/iv_builder_page.dart';
import 'package:flutter_app/demos/performance/lazy/iv_builder_table_page.dart';
import 'package:flutter_app/demos/performance/lazy/iv_slow_page.dart';
import 'package:flutter_app/demos/performance/lazy/list_view_builder_page.dart';
import 'package:flutter_app/demos/performance/lazy/procedural_generation_page.dart';
import 'package:flutter_app/demos/performance/lazy/single_child_scroll_view_page.dart';
import 'package:flutter_app/demos/performance/memory/leak_single_child_view_page.dart';
import 'package:flutter_app/demos/performance/memory/load_img_page.dart';
import 'package:flutter_app/demos/performance/memory/memory_leak_big_page.dart';
import 'package:flutter_app/demos/performance/memory/memory_leak_buildcontext_page.dart';
import 'package:flutter_app/demos/performance/memory/memory_leak_file_read_page.dart';
import 'package:flutter_app/demos/performance/memory/memory_leak_scale_animiation_page.dart';
import 'package:flutter_app/demos/performance/memory/memory_leak_time_page.dart';
import 'package:flutter_app/router/unknown_page.dart';
import 'package:flutter_app/weather_app/app/home_screen.dart';
import 'package:flutter_app/weather_app/core/theme/app_theme.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

/// 首页与登录页。
const String homeRoutePath = '/';
const String loginRoutePath = '/login';
const String weatherHomePath = '/weather';

/// 一条路由：路径 + 页面构造函数。
///
/// 路径统一写成 `/模块/页面`，模块有四类：
///   - `/demo/*`         flutter_demo 下的示例
///   - `/performance/*`  性能与内存示例
///   - `/weather`        整个 weather_app 子应用（自带 app/core/features 分层）
///   - 其余（`/circle`）  主 App 自己的功能页
class AppRouteEntry {
  AppRouteEntry(this.path, this.builder);

  final String path;
  final WidgetBuilder builder;
}

/// 全部跳转页面的唯一注册点。
///
/// 新增页面：在页面类里写 `static const String route = '/模块/名字'`，
/// 然后在这里加一行。列表页里的 `DemoItem(route: XxxPage.route)` 会自动对上。
final List<AppRouteEntry> demoRouteEntries = <AppRouteEntry>[
  // ── 性能 / 内存 ──
  AppRouteEntry(SingleChildScrollViewPage.route,
      (BuildContext context) => SingleChildScrollViewPage()),
  AppRouteEntry(ListViewBuilderPage.route,
      (BuildContext context) => ListViewBuilderPage()),
  AppRouteEntry(IVSlowPage.route, (BuildContext context) => IVSlowPage()),
  AppRouteEntry(
      IVBuilderPage.route, (BuildContext context) => IVBuilderPage()),
  AppRouteEntry(IVBuilderTablePage.route,
      (BuildContext context) => IVBuilderTablePage()),
  AppRouteEntry(ProceduralGenerationPage.route,
      (BuildContext context) => ProceduralGenerationPage()),
  AppRouteEntry(BigMemoryPage.route, (BuildContext context) => BigMemoryPage()),
  AppRouteEntry(LoadImgPage.route, (BuildContext context) => LoadImgPage()),
  AppRouteEntry(MemoryLeakTimePage.route,
      (BuildContext context) => MemoryLeakTimePage()),
  AppRouteEntry(LeakSingleChildViewPage.route,
      (BuildContext context) => LeakSingleChildViewPage()),
  AppRouteEntry(MemoryLeakBuildcontextPage.route,
      (BuildContext context) => MemoryLeakBuildcontextPage()),
  AppRouteEntry(MemoryLeakScaleAnimationPage.route,
      (BuildContext context) => MemoryLeakScaleAnimationPage()),
  AppRouteEntry(MemoryLeakScrollControllerPage.route,
      (BuildContext context) => MemoryLeakScrollControllerPage()),
  AppRouteEntry(MemoryLeakFileReadPage.route,
      (BuildContext context) => MemoryLeakFileReadPage()),

  // ── flutter demo ──
  AppRouteEntry(WPChaters.route, (BuildContext context) => WPChaters()),
  AppRouteEntry(InheritedWidgetTestRoute.route,
      (BuildContext context) => InheritedWidgetTestRoute()),
  AppRouteEntry(ProviderRoute.route, (BuildContext context) => ProviderRoute()),
  AppRouteEntry(ProviderDemo.route, (BuildContext context) => ProviderDemo()),
  AppRouteEntry(ShareProviderPage.route,
      (BuildContext context) => ShareProviderPage()),
  AppRouteEntry(BlocDemoPage.route, (BuildContext context) => BlocDemoPage()),
  AppRouteEntry(BlocExample.route, (BuildContext context) => BlocExample()),
  AppRouteEntry(GetPage.route, (BuildContext context) => GetPage()),
  AppRouteEntry(
      RiverpodDemoPage.route, (BuildContext context) => RiverpodDemoPage()),
  AppRouteEntry(CustomPaintPage.route,
      (BuildContext context) => CustomPaintPage()),
  AppRouteEntry(GradientCircularProgressPage.route,
      (BuildContext context) => GradientCircularProgressPage()),
  AppRouteEntry(TurnBoxPage.route, (BuildContext context) => TurnBoxPage()),
  AppRouteEntry(CustomCheckboxPage.route,
      (BuildContext context) => CustomCheckboxPage()),
  AppRouteEntry(DonePage.route, (BuildContext context) => DonePage()),
  AppRouteEntry(ScaleAnimationRoute.route,
      (BuildContext context) => ScaleAnimationRoute()),
  AppRouteEntry(ScaleAnimationRoute1.route,
      (BuildContext context) => ScaleAnimationRoute1()),
  AppRouteEntry(ScaleAnimationRoute2.route,
      (BuildContext context) => ScaleAnimationRoute2()),
  AppRouteEntry(CustomHeroAnimation.route,
      (BuildContext context) => CustomHeroAnimation()),
  AppRouteEntry(CustomRouteAnimation.route,
      (BuildContext context) => const CustomRouteAnimation(count: 0)),
  AppRouteEntry(HeroAnimationRouteA.route,
      (BuildContext context) => HeroAnimationRouteA()),
  AppRouteEntry(StaggerRoute.route, (BuildContext context) => StaggerRoute()),
  AppRouteEntry(VideoPlayerPage.route,
      (BuildContext context) => VideoPlayerPage()),
  AppRouteEntry(StreamExample.route, (BuildContext context) => StreamExample()),
  AppRouteEntry(FutureExample.route, (BuildContext context) => FutureExample()),
  AppRouteEntry(ListPage.route, (BuildContext context) => ListPage()),
  AppRouteEntry(SymmetricSliderDemo.route,
      (BuildContext context) => SymmetricSliderDemo()),
  AppRouteEntry(SwitchDemo.route, (BuildContext context) => SwitchDemo()),
  AppRouteEntry(TabDemo.route, (BuildContext context) => TabDemo()),

  // ── 文档与媒体 ──
  AppRouteEntry(PdfViewerPage.route, (BuildContext context) => PdfViewerPage()),

  // ── 完整子应用 ──
  // 直接跳 weather_app 的 HomeScreen，不额外包一层入口 Widget。
  // HomeScreen 是 ConsumerWidget，ProviderScope 和天气主题属于宿主装配，
  // 放在这里而不是塞进 weather_app/ 目录，那边的分层代码一个字都不用改。
  AppRouteEntry(
    weatherHomePath,
    (BuildContext context) => ProviderScope(
      child: Theme(
        data: AppTheme.light(),
        child: const HomeScreen(),
      ),
    ),
  ),

  // ── 主 App ──
  AppRouteEntry(CirclePage.route, (BuildContext context) => CirclePage()),
];

/// 命名路由表，给单独跑某个 demo 目录时的内层 MaterialApp 用。
///
/// 主 App 走 GoRouter 不需要这张表；但 `PerformanceApp(isMaterialApp: true)` 和
/// `FlutterDemoStandaloneApp` 会自己套一层 MaterialApp，那层里没有 GoRouter，
/// 只能靠命名路由，[pushRoute] 找不到 Router 时也退回这里。
final Map<String, WidgetBuilder> appRouteTable = <String, WidgetBuilder>{
  for (final AppRouteEntry entry in demoRouteEntries) entry.path: entry.builder,
};

/// 登录门禁：返回要跳去的路径，返回 null 表示原地不动。
///
/// 抽成纯函数是为了能单测 —— GoRouter 的 redirect 跑起来依赖 widget 树。
String? resolveRedirect({required bool loggedIn, required String location}) {
  final bool atLogin = location == loginRoutePath;
  if (!loggedIn) {
    return atLogin ? null : loginRoutePath;
  }
  return atLogin ? homeRoutePath : null;
}

/// 建主 App 的 GoRouter。
///
/// 登录状态放在 [authToken] 里，变化时 refreshListenable 会触发 redirect 重跑：
/// 没 token 一律落到 /login，有 token 还停在 /login 就回首页。
GoRouter createAppRouter({
  required ValueListenable<String?> authToken,
  required VoidCallback onLoginFinish,
  List<NavigatorObserver> observers = const <NavigatorObserver>[],
}) {
  return GoRouter(
    initialLocation: homeRoutePath,
    refreshListenable: authToken,
    observers: observers,
    redirect: (BuildContext context, GoRouterState state) => resolveRedirect(
      loggedIn: authToken.value != null,
      location: state.matchedLocation,
    ),
    routes: <RouteBase>[
      GoRoute(
        path: homeRoutePath,
        name: homeRoutePath,
        builder: (BuildContext context, GoRouterState state) =>
            MyHomePage(title: 'Flutter WP Demo Home Page'),
      ),
      GoRoute(
        path: loginRoutePath,
        name: loginRoutePath,
        builder: (BuildContext context, GoRouterState state) =>
            Login(loginFinish: onLoginFinish),
      ),
      for (final AppRouteEntry entry in demoRouteEntries)
        GoRoute(
          // name 用来给 LeakNavigatorObserver 和 Sentry 认页面，必须唯一
          path: entry.path,
          name: entry.path,
          builder: (BuildContext context, GoRouterState state) =>
              entry.builder(context),
        ),
    ],
    errorBuilder: (BuildContext context, GoRouterState state) =>
        const UnknownPage(),
  );
}

/// 统一的跳转入口。
///
/// 主 App 里有 GoRouter 就走路由；单独跑 demo 目录时那层 MaterialApp 没有
/// GoRouter，退回命名路由，两种场景都能跳。
void pushRoute(BuildContext context, String path, {Object? arguments}) {
  final GoRouter? router = GoRouter.maybeOf(context);
  if (router != null) {
    router.push(path, extra: arguments);
    return;
  }
  Navigator.pushNamed(context, path, arguments: arguments);
}
