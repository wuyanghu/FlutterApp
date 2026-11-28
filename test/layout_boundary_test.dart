import 'package:flutter/material.dart';
import 'package:flutter_app/demos/layout_boundary/layout_boundary_page.dart';
import 'package:flutter_app/demos/layout_boundary/layout_stats.dart';
import 'package:flutter_app/demos/layout_boundary/probe_box.dart';
import 'package:flutter_test/flutter_test.dart';

Widget _host({
  required LayoutStats stats,
  required ValueNotifier<double> width,
  required bool usesChildSize,
  bool sizedByParent = false,
  double? shellHeight = 60,
}) {
  return MaterialApp(
    home: Center(
      child: SizedBox(
        width: 300,
        child: ValueListenableBuilder<double>(
          valueListenable: width,
          builder: (BuildContext context, double value, Widget? _) {
            return ProbeBox(
              label: 'probe',
              stats: stats,
              usesChildSize: usesChildSize,
              sizedByParent: sizedByParent,
              shellHeight: shellHeight,
              child: SizedBox(width: value, height: 60),
            );
          },
        ),
      ),
    ),
  );
}

void main() {
  testWidgets('parentUsesSize=false：孩子变宽不会触发父重排', (WidgetTester tester) async {
    final LayoutStats stats = LayoutStats();
    final ValueNotifier<double> width = ValueNotifier<double>(100);
    await tester.pumpWidget(
      _host(stats: stats, width: width, usesChildSize: false),
    );

    final int before = stats.of('probe').layoutCount;
    width.value = 200;
    await tester.pump();

    expect(
      stats.of('probe').layoutCount,
      before,
      reason: '父没读孩子的 size，孩子的重排应该被截断在它自己内部',
    );
  });

  testWidgets('parentUsesSize=true：孩子变宽会让父重排', (WidgetTester tester) async {
    final LayoutStats stats = LayoutStats();
    final ValueNotifier<double> width = ValueNotifier<double>(100);
    await tester.pumpWidget(
      _host(stats: stats, width: width, usesChildSize: true),
    );

    final int before = stats.of('probe').layoutCount;
    width.value = 200;
    await tester.pump();

    expect(
      stats.of('probe').layoutCount,
      greaterThan(before),
      reason: '父读了孩子的 size，孩子一改父就得跟着重算',
    );
  });

  testWidgets('sizedByParent=true：外壳尺寸不跟内容走', (WidgetTester tester) async {
    final LayoutStats stats = LayoutStats();
    final ValueNotifier<double> width = ValueNotifier<double>(100);
    await tester.pumpWidget(
      _host(
        stats: stats,
        width: width,
        usesChildSize: true,
        sizedByParent: true,
        shellHeight: 96,
      ),
    );

    expect(stats.of('probe').size?.height, 96);
    expect(stats.of('probe').resizeCount, greaterThan(0));
  });

  testWidgets('实验台页面能渲染，切开关不崩', (WidgetTester tester) async {
    await tester.pumpWidget(const MaterialApp(home: LayoutBoundaryDemoPage()));
    await tester.pump();

    expect(find.text('RelayoutBoundary 实验台'), findsOneWidget);

    await tester.tap(find.text('父读孩子 size'));
    await tester.pump();
    await tester.tap(find.textContaining('孩子 80 →'));
    await tester.pump();

    // 卸载页面，同时验证 dispose 会取消轮询定时器。
    await tester.pumpWidget(const SizedBox());
  });
}
