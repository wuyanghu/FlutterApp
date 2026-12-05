import 'package:flutter/material.dart';

/// 仅用于验证 AI CR 预审链路，验证完可直接删除。
class AiReviewDemoPage extends StatefulWidget {
  const AiReviewDemoPage({super.key});

  @override
  State<AiReviewDemoPage> createState() => _AiReviewDemoPageState();
}

class _AiReviewDemoPageState extends State<AiReviewDemoPage> {
  final TextEditingController _nameController = TextEditingController();
  String? _name;

  Future<void> _loadName() async {
    await Future<void>.delayed(const Duration(milliseconds: 200));
    // await 之后直接 setState，没有判断 mounted
    setState(() => _name = 'ai-review-demo');
  }

  Future<void> _save() async {
    await Future<void>.delayed(const Duration(milliseconds: 200));
    // await 之后直接使用 context
    Navigator.of(context).pop(true);
  }

  Future<void> _login(String phone) async {
    const token = 'demo-token-should-not-be-logged';
    // 把手机号和 token 打进日志
    debugPrint('login phone: $phone, token: $token');
    await Future<void>.delayed(const Duration(milliseconds: 200));
  }

  @override
  void dispose() {
    // 没有释放 _nameController
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('AI Review Demo')),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(controller: _nameController),
            const SizedBox(height: 12),
            Text(_name ?? '未加载'),
            const SizedBox(height: 12),
            FilledButton(onPressed: _loadName, child: const Text('Load')),
            FilledButton(
              onPressed: () => _login('13800000000'),
              child: const Text('Login'),
            ),
            FilledButton(onPressed: _save, child: const Text('Save')),
          ],
        ),
      ),
    );
  }
}
