// This is a basic Flutter widget test.
//
// To perform an interaction with a widget in your test, use the WidgetTester
// utility that Flutter provides. For example, you can send taps and scroll
// gestures. You can also use WidgetTester to find child widgets in the widget
// tree, read text, and verify that the values of widget properties are correct.

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:leak_tracker_flutter_testing/leak_tracker_flutter_testing.dart';

import 'package:flutter_app/main.dart';

/// 全局测试配置：启用内存泄漏追踪
/// 所有 testWidgets 都会自动检测泄漏
Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  LeakTesting.enable();
  // LeakTesting.warnForUnsupportedPlatforms = false;
  // 可选：忽略特定类的泄漏（如框架内部对象）
  // LeakTesting.settings = LeakTesting.settings.withIgnored(
  //   classes: ['SomeInternalClass'],
  // );
  await testMain();
}

void main() {
  testWidgets('App smoke test', (WidgetTester tester) async {
    // Build our app and trigger a frame.
    await tester.pumpWidget(MyApp());

    // 等待异步初始化完成（SharedPreferences、LoginShare 等）
    await tester.pumpAndSettle(const Duration(seconds: 2));

    // 测试结束后，leak_tracker 会自动：
    // 1. 强制 GC
    // 2. 检查是否有未释放的对象（notDisposed）
    // 3. 检查是否有无法回收的对象（notGCed）
    // 如果有泄漏，测试会直接 Fail 并打印泄漏详情
  });
}
