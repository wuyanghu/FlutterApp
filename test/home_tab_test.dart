import 'package:flutter/material.dart';
import 'package:flutter_app/my_app/tabbar/my_home_page.dart';
import 'package:flutter_app/demos/index.dart';
import 'package:flutter_test/flutter_test.dart';

/// 首页的入口分工：第一屏就是 Demos 总入口，Flutter 实战 demo 收进它的
/// 二级入口（DemosPage 里的磁贴），不再单独占一个 Tab。
/// 抽屉里也不再重复列 FFI / Swift —— 它们只在 Demos 里有一份。
void main() {
  testWidgets('首页第一个 Tab 直接渲染 Demos 总入口', (WidgetTester tester) async {
    await tester.pumpWidget(MaterialApp(home: MyHomePage(title: '首页')));
    await tester.pump();

    // Tab 标签
    expect(find.text('Demos 总入口'), findsOneWidget);
    expect(find.text('性能优化'), findsOneWidget);

    // Tab 内容：DemosPage 在 Tab 里不该再带一条 AppBar
    expect(find.byType(DemosPage), findsOneWidget);
    expect(find.byType(AppBar), findsOneWidget);

    // Demos 首项可见，说明内容真的铺开了
    expect(find.text('RepaintBoundary · 重绘边界'), findsOneWidget);

    // 后续分组在列表下方，按真实交互滚动过去再断言
    final Finder demosList = find.descendant(
      of: find.byType(DemosPage),
      matching: find.byType(ListView),
    );
    await tester.dragUntilVisible(
      find.text('Flutter 实战 Demo'),
      demosList,
      const Offset(0, -300),
    );
    expect(find.text('Flutter 实战 Demo'), findsOneWidget);

    await tester.dragUntilVisible(
      find.text('算法题'),
      demosList,
      const Offset(0, -300),
    );
    expect(find.text('算法题'), findsOneWidget);
  });

  testWidgets('抽屉里不再重复 FFI 与 Swift 入口', (WidgetTester tester) async {
    await tester.pumpWidget(MaterialApp(home: MyHomePage(title: '首页')));
    await tester.pump();

    final ScaffoldState scaffold =
        tester.firstState<ScaffoldState>(find.byType(Scaffold));
    scaffold.openDrawer();
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));

    expect(find.text('Demos 总入口'), findsWidgets);
    expect(find.text('FFI 日志核心'), findsNothing);
    expect(find.text('Swift 原生页面'), findsNothing);
  });
}
