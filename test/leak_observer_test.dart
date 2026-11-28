import 'package:flutter/material.dart';
import 'package:flutter_app/demos/leak_detector/src/leak_navigator_observer.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

/// go_router 用 Navigator.pages 驱动，换页发生在 build 阶段。
/// LeakNavigatorObserver.didRemove 如果在 build 里去遍历元素树，
/// 会抛 `visitChildElements() called during build`（App 启动、登录态一翻转就崩）。
void main() {
  testWidgets('刷新登录态触发换页时，didRemove 不会崩', (WidgetTester tester) async {
    final ValueNotifier<bool> loggedIn = ValueNotifier<bool>(false);

    final GoRouter router = GoRouter(
      initialLocation: '/a',
      refreshListenable: loggedIn,
      redirect: (BuildContext context, GoRouterState state) {
        // 症状路径：refreshListenable 一变，redirect 把 /a 换成 /b，
        // 这个替换在 build 阶段完成，会走到 NavigatorObserver.didRemove。
        if (loggedIn.value && state.matchedLocation == '/a') {
          return '/b';
        }
        return null;
      },
      observers: <NavigatorObserver>[
        LeakNavigatorObserver(checkLeakDelay: 0),
      ],
      routes: <RouteBase>[
        GoRoute(
          path: '/a',
          builder: (BuildContext context, GoRouterState state) =>
              const Text('page-a'),
        ),
        GoRoute(
          path: '/b',
          builder: (BuildContext context, GoRouterState state) =>
              const Text('page-b'),
        ),
      ],
    );
    addTearDown(router.dispose);

    await tester.pumpWidget(MaterialApp.router(routerConfig: router));
    expect(find.text('page-a'), findsOneWidget);

    loggedIn.value = true;
    await tester.pumpAndSettle();

    expect(find.text('page-b'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
