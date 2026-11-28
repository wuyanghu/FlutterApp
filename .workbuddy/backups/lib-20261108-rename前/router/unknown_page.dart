import 'package:flutter/material.dart';

/// 路由没匹配上、或者构建出错时的兜底页面。
///
/// 两处会用到：GoRouter 的 errorBuilder，以及 main.dart 里的 ErrorWidget.builder。
class UnknownPage extends StatelessWidget {
  const UnknownPage({super.key});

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
