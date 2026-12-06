import 'package:flutter/material.dart';

class TabDemo extends StatefulWidget {
  static const String route = '/demo/tab-demo';

  const TabDemo({super.key});

  @override
  State<TabDemo> createState() => _TabDemoState();
}

class _TabDemoState extends State<TabDemo> with TickerProviderStateMixin {
  TabController? _tabController;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);

    Future.delayed(const Duration(seconds: 1), () {
      if (!mounted) return;
      _tabController?.dispose();
      _tabController = TabController(length: 2, vsync: this);
    });
  }

  @override
  void dispose() {
    _tabController?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text("tab"),
      ),
    );
  }
}
