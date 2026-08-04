import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_app/MyApp/Login/Login.dart';
import 'package:flutter_app/MyApp/Login/LoginShare.dart';
import 'package:flutter_app/MyApp/Tabbar/my_home_page.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:leak_detector/leak_detector.dart';
import 'package:flutter/widgets.dart';
import 'package:sentry_flutter/sentry_flutter.dart';
import 'package:performance_demo/main.dart';
import 'package:leak_tracker/leak_tracker.dart';
import 'package:flutter_demo/main.dart';

import 'MyApp/CircleOfFriends/circle_page.dart';

/// 初始化内存泄漏追踪（仅 Debug/Profile 模式生效）
void _initLeakTracking() {
  assert(() {
    LeakTracking.start(
        config: LeakTrackingConfig(
      stdoutLeaks: true,
      checkPeriod: const Duration(seconds: 3),
      numberOfGcCycles: 3,
      maxRequestsForRetainingPath: 5,
      onLeaks: (summary) async {
        final leaks = await LeakTracking.collectLeaks();
        final counts = <String, int>{};
        for (final leak in leaks.notGCed) {
          counts[leak.trackedClass] = (counts[leak.trackedClass] ?? 0) + 1;
        }
        final top = counts.entries.toList()
          ..sort((a, b) => b.value.compareTo(a.value));
        print('=== not GCed top10 ===');
        top.take(10).forEach((e) => print('  ${e.key}: ${e.value}'));
      },
    ));
    // 监听 Flutter 框架的内存分配事件（State、Controller 等自动注册）
    FlutterMemoryAllocations.instance.addListener(
      (event) => LeakTracking.dispatchObjectEvent(event.toMap()),
    );
    debugPrint('✅ leak_tracker 已启动（Debug 模式）');
    return true;
  }());
}

void main() async {
  // 将 debugPrint 指定为空的执行体, 所以它什么也不做
  debugPrint = (String? message, {int? wrapWidth}) {};

  // ── 内存泄漏追踪（Debug 模式自动启用）──
  _initLeakTracking();

  // await SentryFlutter.init(
  //       (options) {
  //     options.dsn = 'https://example@sentry.io/add-your-dsn-here';
  //   },
  //   // Init your App.
  //   appRunner: () => runApp(MyApp()),
  // );
  runZonedGuarded(() async {
    await SentryFlutter.init((options) {
      options.dsn =
          'https://06005edd867f982d76a48de50f1d6cc7@o4509348600741888.ingest.us.sentry.io/4509348760322048';

      // ── 基础配置 ──
      options.tracesSampleRate = 1.0; // 性能追踪采样率（1.0 = 100%）
      options.profilesSampleRate = 1.0; // 性能分析采样率
      options.sendDefaultPii = true; // 发送默认 PII（用户 IP、设备信息等）
      options.debug = kDebugMode; // Debug 模式下输出 SDK 日志

      // ── 错误上下文增强 ──
      options.attachViewHierarchy = true; // 附加视图层级树（ASCII）到错误事件
      options.attachScreenshot = true; // 自动附加截图到错误事件

      // ── Mobile Vitals（帧率 & 启动追踪）──
      options.enableTimeToFullDisplayTracing = true; // 追踪首屏渲染时间（TTID）
      // enableFramesTracking 默认为 true，自动追踪慢帧/冻结帧/帧延迟
      // enableAutoPerformanceTracing 默认为 true，自动追踪冷/热启动

      // ── 稳定性监控 ──
      // anrEnabled 默认为 true（Android ANR 检测，主线程阻塞 >5s）
      // enableAppHangTracking 默认为 true（iOS App Hang 检测，主线程阻塞 >2s）
      // enableWatchdogTerminationTracking 默认为 true（iOS OOM 追踪）

      // ── Session Replay（会话回放）──
      options.replay.sessionSampleRate = 0.1; // 10% 的会话录制回放
      options.replay.onErrorSampleRate = 1.0; // 发生错误时 100% 附带 30s 回放

      // ── 用户交互追踪（SentryWidget 已自动包裹 SentryUserInteractionWidget）──
      // enableUserInteractionTracing 默认为 true，自动追踪点击/长按
      // enableUserInteractionBreadcrumbs 默认为 true，记录交互面包屑
    }, appRunner: () {
      SentryWidgetsFlutterBinding.ensureInitialized();
      return runApp(SentryWidget(
          child: DefaultAssetBundle(
        bundle: SentryAssetBundle(),
        child: MyApp(),
      )));
    });

    // 捕获同步 Flutter 错误
    FlutterError.onError = (FlutterErrorDetails details) {
      Sentry.captureException(details.exception, stackTrace: details.stack);
    };
  }, (exception, stackTrace) async {
    await Sentry.captureException(exception, stackTrace: stackTrace);
  });
  // runApp(MyApp());
}

void main_dev() {
  Provider.debugCheckInvalidValueType = null;

  // 将 debugPrint 指定为同步打印数据
  debugPrint = (String? message, {int? wrapWidth}) =>
      debugPrintSynchronously(message, wrapWidth: wrapWidth);

  runApp(MyApp());
}

class MyApp extends StatefulWidget {
  @override
  State<StatefulWidget> createState() {
    return _MyApp();
  }
}

class _MyApp extends State with WidgetsBindingObserver {
  String? token;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this); // 注册监听器

    // LeakTracking 已在 main() 入口处全局启动，无需重复调用

    loadData();
    LoginShare.getInstance().logOut(() {
      loadData();
    });
  }

  void loadData() async {
    SharedPreferences perferences = await SharedPreferences.getInstance();
    token = perferences.getString("token");
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    print("build");
    ErrorWidget.builder = (FlutterErrorDetails errorDetails) {
      return UnknownPage();
    };
    return MultiProvider(
        providers: [
          Provider.value(value: 30.0), // 注入字体大小
          // ChangeNotifierProvider.value(value: CounterModel()) // 注入计数器实例
        ],
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          title: '应用名称',
          theme: ThemeData(
            primarySwatch: Colors.blue,
            visualDensity: VisualDensity.adaptivePlatformDensity,
          ),
          navigatorObservers: [
            SentryNavigatorObserver(setRouteNameAsTransaction: true),
            // LeakNavigatorObserver(
            //   checkLeakDelay: 0,
            //   //返回false则不会校验这个页面.
            //   shouldCheck: (route) {
            //     List<String> white = ['/', '_FlutterDemoHomePageState'];
            //     return route.settings.name != null &&
            //         !white.contains(route.settings.name);
            //   },
            // ),
          ],
          //注册路由表
          routes: {
            ...PerformanceApp.routes,
            ...getFlutterDemoRoutes(),
            ...{
              CirclePage.route: (BuildContext context) => CirclePage(),
            }
          },
          onUnknownRoute: (RouteSettings setting) =>
              MaterialPageRoute(builder: (context) {
            return UnknownPage(); //统一处理没有生效,不是没有生效
          }),

          // onGenerateRoute: (RouteSettings settings) {
          //   return MaterialPageRoute(builder: (context) {
          //     String? routeName = settings.name;
          //     if (routeName == null) {
          //       return "/";
          //     }
          //     return "";
          //     // 如果访问的路由页需要登录，但当前未登录，则直接返回登录页路由，
          //     // 引导用户登录；其它情况则正常打开路由。
          //   });
          // },

          home: token == null
              ? Login(
                  loginFinish: () {
                    print("登录回调刷新");
                    loadData();
                  },
                )
              : MyHomePage(title: 'Flutter WP Demo Home Page'),
        ));
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) async {
    print("$state");
    if (state == AppLifecycleState.resumed) {
      print("进入前台");
    } else if (state == AppLifecycleState.inactive) {
      print("进入后台");
    }
  }

  @override
  void dispose() {
    super.dispose();
    WidgetsBinding.instance.removeObserver(this); // 移除监听器
  }
}

class UnknownPage extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: GestureDetector(
        child: Container(
          color: Colors.red,
          child: Center(
            child: Text(
              "错误页面",
              style: TextStyle(fontSize: 30, fontWeight: FontWeight.bold),
            ),
          ),
        ),
        onTap: () {
          print("发生异常了，点击我重新初始化");
        },
      ),
    );
  }
}
