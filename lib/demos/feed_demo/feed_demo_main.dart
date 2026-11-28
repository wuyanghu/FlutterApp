import 'package:flutter/material.dart';

import 'ui/feed_page.dart';

/// 单独运行：
/// flutter run -t lib/demos/feed_demo/feed_demo_main.dart
void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const FeedDemoApp());
}

class FeedDemoApp extends StatelessWidget {
  const FeedDemoApp({super.key});

  @override
  Widget build(BuildContext context) {
    return const MaterialApp(
      title: 'Square Feed Demo',
      debugShowCheckedModeBanner: false,
      home: FeedPage(),
    );
  }
}
