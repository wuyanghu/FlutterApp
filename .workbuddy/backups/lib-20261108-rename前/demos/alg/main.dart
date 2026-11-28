import 'dart:collection';
import 'dart:math';

import 'package:flutter_app/demos/alg/sliding_window_leetcode.dart';
import 'package:flutter_app/demos/alg/sort_leetcode.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'array_leetcode.dart';
import 'dfs_leetcode.dart';
import 'double_pointer_leetcode.dart';
import 'greed_leetcode.dart';
import 'link_leetcode.dart';
import 'link_util.dart';
import 'monotonous_stack_leetcode.dart';

void main() {
  runApp(const AlgDemoApp());
}

class AlgDemoApp extends StatelessWidget {
  const AlgDemoApp({Key? key}) : super(key: key);

  // This widget is the root of your application.
  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Flutter Demo',
      theme: ThemeData(
        primarySwatch: Colors.blue,
      ),
      home: const AlgHomePage(title: 'ALG'),
    );
  }
}

class AlgHomePage extends StatefulWidget {
  const AlgHomePage({Key? key, required this.title}) : super(key: key);
  final String title;

  @override
  State<AlgHomePage> createState() => _AlgHomePageState();
}

class _AlgHomePageState extends State<AlgHomePage> {
  int _counter = 0;

  int subarraySum(List<int> nums, int k) {
    int curSum = 0;
// sum[j...i] = preSum[i+1]-preSum[j] == k
    Map<int, int> map = {0: 1};
    int count = 0;
    for (int i = 0; i < nums.length; i++) {
      curSum += nums[i];

      if (map.containsKey(curSum - k)) {
        count += map[curSum - k]!;
      }
      map[curSum] = (map[curSum] ?? 0) + 1;

    }
    return count;
  }

  void _incrementCounter() {

    print(subarraySum([1, 1, 1], 2));
    print(subarraySum([1, 2, 3], 3));

    // GreedLeetcode().main();
    // LinkLeetcode().main();
    // MonotonousStackLeetcode().main();
    // DfsLeetcode().main();
    // DoublePointerLeetcode().main();
    // SlidingWindowLeetcode().main();
    // SortLeetcode().main();
    // ArrayLeetCode().main();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.title),
      ),
      body: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: <Widget>[
            const Text(
              'You have pushed the button this many times:',
            ),
            Text(
              '$_counter',
              style: Theme.of(context).textTheme.headlineLarge,
            ),
          ],
        ),
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: _incrementCounter,
        tooltip: 'Increment',
        child: const Icon(Icons.add),
      ), // This trailing comma makes auto-formatting nicer for build methods.
    );
  }
}
