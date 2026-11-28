import 'package:flutter/material.dart';

import 'layout_boundary_page.dart';

/// 独立入口：
/// `flutter run -t lib/demos/layout_boundary/main.dart`
void main() => runApp(const LayoutBoundaryApp());

class LayoutBoundaryApp extends StatelessWidget {
  const LayoutBoundaryApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'RelayoutBoundary',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorSchemeSeed: Colors.indigo,
        useMaterial3: true,
      ),
      home: const LayoutBoundaryDemoPage(),
    );
  }
}
