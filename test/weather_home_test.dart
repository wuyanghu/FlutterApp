import 'package:flutter/material.dart';
import 'package:flutter_app/router/app_router.dart';
import 'package:flutter_app/weather_app/app/home_screen.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

/// 天气子应用整体搬进来后没有单独建入口 Widget：路由表里那条 builder
/// 自己负责 ProviderScope 和天气主题，直接产出 HomeScreen。
void main() {
  testWidgets('/weather 的 builder 直接产出 HomeScreen，且自带 ProviderScope',
      (WidgetTester tester) async {
    final WidgetBuilder builder = appRouteTable[weatherHomePath]!;

    // 外层只有宿主的 MaterialApp，没有任何额外的 Riverpod 作用域，
    // 这样能验证 ProviderScope 确实由 builder 自己带上了。
    await tester.pumpWidget(MaterialApp(home: Builder(builder: builder)));
    await tester.pump();

    expect(find.byType(HomeScreen), findsOneWidget);
    expect(find.text('搜索一个地点查看天气'), findsOneWidget);
    // 两个 MaterialApp 会让页面栈分叉：宿主必须是唯一那个。
    expect(
      find.byWidgetPredicate((Widget w) => w is MaterialApp),
      findsOneWidget,
    );
  });

  testWidgets('GoRouter 推 /weather 能到天气页，且没被登录门禁挡住',
      (WidgetTester tester) async {
    final ValueNotifier<String?> token = ValueNotifier<String?>('已登录');
    final GoRouter router = createAppRouter(
      authToken: token,
      onLoginFinish: () {},
    );
    addTearDown(router.dispose);
    addTearDown(token.dispose);

    await tester.pumpWidget(MaterialApp.router(routerConfig: router));
    await tester.pump();

    router.push(weatherHomePath);
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));

    expect(find.byType(HomeScreen), findsOneWidget);
    expect(router.state.matchedLocation, weatherHomePath);
  });
}
