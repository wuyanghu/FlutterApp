import 'package:flutter/material.dart';
import 'package:flutter_app/demos/performance/util/scaffold_mixin.dart';

class LeakSingleChildViewPage extends StatefulWidget {
  static const String route = '/performance/leak-single-child-view';

  const LeakSingleChildViewPage({Key? key,}): super(key: key);

  @override
  State<LeakSingleChildViewPage> createState() =>
      _LeakSingleChildViewPageState();
}

class _LeakSingleChildViewPageState extends State<LeakSingleChildViewPage> {
  @override
  Widget build(BuildContext context) {
    return buildScaffold(
        "single",
        SingleChildScrollView(
          child: Column(
            children: List.generate(1000, (index) {
              return ListTile(title: Text('Item $index'));
            }),
          ),
        ));
  }
}
