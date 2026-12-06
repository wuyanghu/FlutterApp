import 'dart:async';
import 'dart:collection';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_app/my_app/login/login_share.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter_app/demos/leak_detector/leak_detector.dart';
import 'package:flutter/widgets.dart';
import 'package:sentry_flutter/sentry_flutter.dart';
import 'package:leak_tracker/leak_tracker.dart';
import 'package:flutter_app/router/app_router.dart';
import 'package:flutter_app/router/unknown_page.dart';
import 'package:go_router/go_router.dart';

import 'firebase_options.dart';

/// 路由日志记录器（循环队列，保留最近 20 条）
final _routeLog = Queue<Map<String, String>>();
const int _maxRouteLog = 20;

/// 路由日志 Observer
class RouteLogObserver extends NavigatorObserver {
  void _addLog(String action, Route route, Route? previousRoute) {
    final routeName = route.settings.name ?? route.runtimeType.toString();
    final prevName = previousRoute?.settings.name ?? '-';
    final time = DateTime.now().toIso8601String().substring(11, 19); // HH:mm:ss
    _routeLog.addLast({
      'time': time,
      'action': action,
      'route': routeName,
      'from': prevName,
    });
    if (_routeLog.length > _maxRouteLog) {
      _routeLog.removeFirst();
    }
    print('🧭 [$time] $action: $prevName → $routeName');
  }

  @override
  void didPush(Route route, Route? previousRoute) {
    _addLog('push', route, previousRoute);
    super.didPush(route, previousRoute);
  }

  @override
  void didPop(Route route, Route? previousRoute) {
    _addLog('pop', route, previousRoute);
    super.didPop(route, previousRoute);
  }

  @override
  void didRemove(Route route, Route? previousRoute) {
    _addLog('remove', route, previousRoute);
    super.didRemove(route, previousRoute);
  }

  @override
  void didReplace({Route? newRoute, Route? oldRoute}) {
    final time = DateTime.now().toIso8601String().substring(11, 19);
    final newName = newRoute?.settings.name ?? newRoute?.runtimeType.toString() ?? '-';
    final oldName = oldRoute?.settings.name ?? oldRoute?.runtimeType.toString() ?? '-';
    _routeLog.addLast({
      'time': time,
      'action': 'replace',
      'route': newName,
      'from': oldName,
    });
    if (_routeLog.length > _maxRouteLog) {
      _routeLog.removeFirst();
    }
    print('🧭 [$time] replace: $oldName → $newName');
    super.didReplace(newRoute: newRoute, oldRoute: oldRoute);
  }
}

/// 初始化内存泄漏追踪（仅 Debug/Profile 模式生效）
void _initLeakTracking() {
  assert(() {
    // ── leak_detector: 页面级内存泄漏检测 ──
    LeakDetector().init(maxRetainingPath: 300);
    LeakDetector().onLeakedStream.listen((LeakedInfo info) {
      print('');
      print('╔═══════════════════════════════════════════════════════════');
      print('║ leak_detector 检测到页面内存泄漏');
      print('╠═══════════════════════════════════════════════════════════');
      print('║ 泄漏对象总数: ${info.retainingPath.length}');
      print('╟───────────────────────────────────────────────────────────');

      // 分类统计
      final userNodes = <dynamic>[]; // 用户代码相关节点
      final stateNodes = <dynamic>[]; // State 节点
      final controllerNodes = <dynamic>[]; // Controller 节点
      final frameworkCount = info.retainingPath.where((n) {
        final lib = n.libraries ?? '';
        return lib.contains('flutter') || lib.contains('dart:');
      }).length;

      for (final node in info.retainingPath) {
        final clazz = node.clazz;
        final lib = node.libraries ?? '';

        // 过滤出用户代码相关的节点
        if (!lib.contains('flutter') && !lib.contains('dart:')) {
          userNodes.add(node);
        }
        // 收集 State 节点
        if (clazz.endsWith('State') || clazz.contains('State#')) {
          stateNodes.add(node);
        }
        // 收集 Controller 节点
        if (clazz.contains('Controller') || clazz.contains('Timer') || clazz.contains('Subscription')) {
          controllerNodes.add(node);
        }
      }

      print('║  Flutter 框架内部: $frameworkCount 个 (已过滤)');
      print('║  用户代码相关: ${userNodes.length} 个');
      print('║  State 节点: ${stateNodes.length} 个');
      print('║  Controller/Timer: ${controllerNodes.length} 个');
      print('╟───────────────────────────────────────────────────────────');

      // 优先显示用户代码节点
      if (userNodes.isNotEmpty) {
        print('║ 【用户代码节点】');
        for (int i = 0; i < userNodes.length && i < 10; i++) {
          _printLeakedNode(i, userNodes[i]);
        }
      }

      // 显示 Controller/Timer 节点（可能是泄漏根因）
      if (controllerNodes.isNotEmpty) {
        print('║ 【Controller/Timer - 可能是泄漏根因】');
        for (int i = 0; i < controllerNodes.length && i < 5; i++) {
          _printLeakedNode(i, controllerNodes[i]);
        }
      }

      // 显示 State 节点
      if (stateNodes.isNotEmpty) {
        print('║ 【State 节点】');
        for (int i = 0; i < stateNodes.length && i < 5; i++) {
          _printLeakedNode(i, stateNodes[i]);
        }
      }

      // 如果全是框架节点，提示可能的原因
      if (userNodes.isEmpty && controllerNodes.isEmpty) {
        print('║');
        print('║  ⚠️  所有节点都是 Flutter 框架内部引用');
        print('║  可能原因:');
        print('║  1. Timer/AnimationController 未 cancel/dispose');
        print('║  2. ScrollController 未 dispose');
        print('║  3. StreamSubscription 未 cancel');
        print('║  4. 闭包持有 State 引用');
        print('║  建议: 检查页面的 dispose() 方法');
      }

      // 显示最近的路由操作日志
      if (_routeLog.isNotEmpty) {
        print('╟───────────────────────────────────────────────────────────');
        print('║ 【最近路由操作】');
        final logs = _routeLog.toList();
        // 显示最近 10 条
        final start = logs.length > 10 ? logs.length - 10 : 0;
        for (int i = start; i < logs.length; i++) {
          final log = logs[i];
          final action = log['action'] ?? '';
          final route = log['route'] ?? '';
          final from = log['from'] ?? '-';
          final time = log['time'] ?? '';
          final icon = action == 'push' ? '→' : action == 'pop' ? '←' : '↔';
          print('║  [$time] $action $from $icon $route');
        }
      }

      print('╚═══════════════════════════════════════════════════════════');
      print('');
    });
    LeakDetector().onEventStream.listen((DetectorEvent event) {
      if (event.type == DetectorEventType.startAnalyze) {
        print('leak_detector: 开始分析内存...');
      }
    });
    print('✅ leak_detector 已启动（Debug 模式）');

    // ── leak_tracker: Flutter 框架对象泄漏检测 ──
    // 配置诊断信息收集（保留路径、堆栈等）
    LeakTracking.phase = PhaseSettings(
      name: 'app',
      leakDiagnosticConfig: const LeakDiagnosticConfig(
        collectRetainingPathForNotGCed: true, // 为 notGCed 类型收集保留路径
        collectStackTraceOnStart: true, // 记录对象创建时的堆栈
        collectStackTraceOnDisposal: true, // 记录对象销毁时的堆栈
      ),
    );

    LeakTracking.start(
        config: LeakTrackingConfig(
      stdoutLeaks: true,
      checkPeriod: const Duration(seconds: 3),
      numberOfGcCycles: 3,
      maxRequestsForRetainingPath: 10, // 增加保留路径请求数量
      onLeaks: (summary) async {
        final leaks = await LeakTracking.collectLeaks();
        if (leaks.total == 0) return;

        print('');
        print('╔═══════════════════════════════════════════════════════════');
        print('║ leak_tracker 检测到 ${leaks.total} 个内存泄漏');
        print('╠═══════════════════════════════════════════════════════════');

        // 打印 notDisposed 泄漏详情
        if (leaks.notDisposed.isNotEmpty) {
          print('║ 【notDisposed】对象被 GC 但未调用 dispose (${leaks.notDisposed.length}个)');
          print('╟───────────────────────────────────────────────────────────');
          for (final leak in leaks.notDisposed) {
            _printLeakDetail('notDisposed', leak);
          }
        }

        // 打印 notGCed 泄漏详情
        if (leaks.notGCed.isNotEmpty) {
          print('║ 【notGCed】对象已 dispose 但未被 GC (${leaks.notGCed.length}个)');
          print('╟───────────────────────────────────────────────────────────');
          for (final leak in leaks.notGCed) {
            _printLeakDetail('notGCed', leak);
          }
        }

        // 打印 gcedLate 泄漏详情
        if (leaks.gcedLate.isNotEmpty) {
          print('║ 【gcedLate】对象 GC 太晚 (${leaks.gcedLate.length}个)');
          print('╟───────────────────────────────────────────────────────────');
          for (final leak in leaks.gcedLate) {
            _printLeakDetail('gcedLate', leak);
          }
        }

        print('╚═══════════════════════════════════════════════════════════');
        print('');
      },
    ));
    // 监听 Flutter 框架的内存分配事件（State、Controller 等自动注册）
    FlutterMemoryAllocations.instance.addListener(
      (event) => LeakTracking.dispatchObjectEvent(event.toMap()),
    );
    print('✅ leak_tracker 已启动（Debug 模式）');
    return true;
  }());
}

/// 打印单个泄漏的详细信息
void _printLeakDetail(String type, LeakReport leak) {
  print('║  ├─ 类型: ${leak.type}');
  print('║  │  追踪类: ${leak.trackedClass}');
  print('║  │  hashCode: ${leak.code}');

  // 打印保留路径
  final path = leak.retainingPath;
  if (path != null && path.isNotEmpty) {
    print('║  │  保留路径:');
    final parts = path.split('|');
    for (int i = 0; i < parts.length && i < 10; i++) {
      print('║  │    [$i] ${parts[i]}');
    }
    if (parts.length > 10) {
      print('║  │    ... 还有 ${parts.length - 10} 层');
    }
  } else {
    print('║  │  保留路径: (未收集到，可能超过 maxRequestsForRetainingPath 限制)');
  }

  // 打印创建堆栈（如果有）
  final context = leak.context;
  if (context != null) {
    final startStack = context['start'];
    if (startStack != null) {
      print('║  │  创建堆栈:');
      final stackStr = startStack.toString();
      final lines = stackStr.split('\n').take(5);
      for (final line in lines) {
        if (line.trim().isNotEmpty) {
          print('║  │    $line');
        }
      }
    }
  }
  print('║  │');
}

/// 解析并打印 leak_detector 的单个泄漏节点
void _printLeakedNode(int index, dynamic node) {
  try {
    // node 是 RetainingNode 对象
    final clazz = node.clazz ?? 'Unknown';
    final string = node.string ?? '';
    final sourceCodeLocation = node.sourceCodeLocation;
    final parentField = node.parentField;
    final libraries = node.libraries ?? '';

    // 提取关键信息
    String location = '';
    if (sourceCodeLocation != null) {
      final uri = sourceCodeLocation.uri ?? '';
      final lineNum = sourceCodeLocation.lineNum ?? '';
      final columnNum = sourceCodeLocation.columnNum ?? '';
      final code = sourceCodeLocation.code ?? '';
      if (uri.isNotEmpty) {
        // 简化包路径
        final shortUri = uri
            .replaceFirst('package:flutter/src/', 'flutter/')
            .replaceFirst('package:', '');
        location = '$shortUri:$lineNum:$columnNum ($code)';
      }
    }

    print('║  [$index] $clazz');
    if (string.isNotEmpty && string != clazz) {
      // 只显示有意义的部分
      final shortString =
          string.length > 60 ? '${string.substring(0, 60)}...' : string;
      print('║      └─ $shortString');
    }
    if (location.isNotEmpty) {
      print('║      └─ 📍 $location');
    }
    if (parentField != null && parentField.isNotEmpty) {
      print('║      └─ 字段: $parentField');
    }
    if (libraries.isNotEmpty && !libraries.contains('flutter')) {
      print('║      └─ 库: $libraries');
    }
  } catch (e) {
    print('║  [$index] (解析失败: $e)');
  }
}

void main() async {
  // 启动埋点计时：从 main 入口到首帧
  final startupWatch = Stopwatch()..start();

  // 将 debugPrint 指定为空的执行体, 所以它什么也不做
  debugPrint = (String? message, {int? wrapWidth}) {};

  // 构建出错时的全局兜底，只在这里设一次
  ErrorWidget.builder =
      (FlutterErrorDetails errorDetails) => const UnknownPage();

  // ── 内存泄漏追踪（Debug 模式自动启用）──
  // _initLeakTracking();

  // await SentryFlutter.init(
  //       (options) {
  //     options.dsn = 'https://example@sentry.io/add-your-dsn-here';
  //   },
  //   // Init your App.
  //   appRunner: () => runApp(MyApp()),
  // );
  runZonedGuarded(() async {
    // 初始化 Firebase（Crashlytics 依赖它）
    SentryWidgetsFlutterBinding.ensureInitialized();
    await Firebase.initializeApp(
      options: DefaultFirebaseOptions.currentPlatform,
    );
    // Debug 模式默认不采集，避免测试崩溃污染面板。
    // 需要验证时用真实入口启动并加：--dart-define=FORCE_CRASHLYTICS=true
    if (!kIsWeb) {
      await FirebaseCrashlytics.instance.setCrashlyticsCollectionEnabled(
        !kDebugMode || const bool.fromEnvironment('FORCE_CRASHLYTICS'),
      );
    }

    await SentryFlutter.init((options) {
      options.dsn =
          'https://06005edd867f982d76a48de50f1d6cc7@o4509348600741888.ingest.us.sentry.io/4509348760322048';

      // ── 基础配置 ──
      // Sentry 10 起 Logs 默认开启，无需 enableLogs
      options.tracesSampleRate = 1.0; // 性能追踪采样率（1.0 = 100%）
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
      Sentry.logger.info('app_start', attributes: {
        'mode': SentryAttribute.string(kDebugMode ? 'debug' : 'release'),
      });
      runApp(SentryWidget(
          child: DefaultAssetBundle(
        bundle: SentryAssetBundle(),
        child: MyApp(),
      )));
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final startupMs = startupWatch.elapsedMilliseconds;
        Sentry.logger.info('app_first_frame', attributes: {
          'startup_ms': SentryAttribute.int(startupMs),
        });
        Sentry.metrics.distribution(
          'app.startup_ms',
          startupMs,
          unit: SentryMetricUnit.millisecond,
        );
      });
    });

    // 捕获同步 Flutter 错误
    FlutterError.onError = (FlutterErrorDetails details) {
      if (!kIsWeb) {
        FirebaseCrashlytics.instance.recordFlutterFatalError(details);
      }
      Sentry.captureException(details.exception, stackTrace: details.stack);
    };
  }, (exception, stackTrace) async {
    if (!kIsWeb) {
      await FirebaseCrashlytics.instance
          .recordError(exception, stackTrace, fatal: true);
    }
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
  /// 登录态。GoRouter 把它当 refreshListenable，一变就重跑 redirect。
  final ValueNotifier<String?> _token = ValueNotifier<String?>(null);

  late final GoRouter _router = createAppRouter(
    authToken: _token,
    onLoginFinish: loadData,
    observers: [
      SentryNavigatorObserver(setRouteNameAsTransaction: true),
      RouteLogObserver(), // 路由日志记录
      LeakNavigatorObserver(
        checkLeakDelay: 500, // 延迟 500ms 检查，避免误报
        //返回false则不会校验这个页面.
        shouldCheck: (route) {
          List<String> white = [homeRoutePath];
          return route.settings.name != null &&
              !white.contains(route.settings.name);
        },
      ),
    ],
  );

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
    _token.value = perferences.getString("token");
  }

  @override
  Widget build(BuildContext context) {
    print("build");
    return MultiProvider(
        providers: [
          Provider.value(value: 30.0), // 注入字体大小
          // ChangeNotifierProvider.value(value: CounterModel()) // 注入计数器实例
        ],
        child: MaterialApp.router(
          debugShowCheckedModeBanner: false,
          title: '应用名称',
          theme: ThemeData(
            primarySwatch: Colors.blue,
            visualDensity: VisualDensity.adaptivePlatformDensity,
          ),
          // 路由表、登录门禁、返回首页都在 createAppRouter 里
          routerConfig: _router,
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
    WidgetsBinding.instance.removeObserver(this); // 移除监听器
    _router.dispose();
    _token.dispose();
    super.dispose();
  }
}
