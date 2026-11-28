import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'counter_provider.dart';

/// Riverpod Demo 入口页面
/// 必须用 ProviderScope 包裹，它是所有 Provider 的容器
class RiverpodDemoPage extends StatelessWidget {
  static const String route = '/demo/riverpod';

  const RiverpodDemoPage({super.key});

  @override
  Widget build(BuildContext context) {
    return ProviderScope(
      child: const _RiverpodDemoContent(),
    );
  }
}

class _RiverpodDemoContent extends StatelessWidget {
  const _RiverpodDemoContent({super.key});

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Riverpod Demo'),
          bottom: const TabBar(
            tabs: [
              Tab(text: '计数器'),
              Tab(text: 'Todo List'),
            ],
          ),
        ),
        body: const TabBarView(
          children: [
            _CounterTab(),
            _TodoTab(),
          ],
        ),
      ),
    );
  }
}

// ============================================
// Tab 1: 计数器 - 演示 StateProvider
// ============================================

/// ConsumerWidget 是 Riverpod 提供的 Widget 基类
/// 它的 build 方法多了一个 WidgetRef 参数，用于监听 Provider
class _CounterTab extends ConsumerWidget {
  const _CounterTab({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // ref.watch: 监听 Provider 变化，值变化时触发重建
    final count = ref.watch(counterProvider);

    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Text(
            'StateProvider 示例',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 32),
          Text(
            '$count',
            style: Theme.of(context).textTheme.displayLarge,
          ),
          const SizedBox(height: 24),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              FloatingActionButton(
                heroTag: 'decrement',
                onPressed: () {
                  // ref.read: 读取 Provider 当前值，不监听变化
                  // 适用于事件回调中读取状态
                  ref.read(counterProvider.notifier).state--;
                },
                child: const Icon(Icons.remove),
              ),
              const SizedBox(width: 16),
              FloatingActionButton(
                heroTag: 'reset_counter',
                onPressed: () {
                  ref.read(counterProvider.notifier).state = 0;
                },
                child: const Icon(Icons.refresh),
              ),
              const SizedBox(width: 16),
              FloatingActionButton(
                heroTag: 'increment',
                onPressed: () {
                  ref.read(counterProvider.notifier).state++;
                },
                child: const Icon(Icons.add),
              ),
            ],
          ),
          const SizedBox(height: 32),
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 32),
            child: Text(
              '• ref.watch: 监听变化，触发重建\n'
              '• ref.read: 只读取，不监听\n'
              '• notifier.state: 直接修改状态值',
              style: TextStyle(fontSize: 13, color: Colors.grey),
            ),
          ),
        ],
      ),
    );
  }
}

// ============================================
// Tab 2: Todo List - 演示 StateNotifierProvider
// ============================================

class _TodoTab extends ConsumerWidget {
  const _TodoTab({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // 监听 Todo 列表
    final todos = ref.watch(todoProvider);
    // 监听派生统计信息
    final stats = ref.watch(todoStatsProvider);
    // 用于输入框的控制器
    final textController = TextEditingController();

    return Column(
      children: [
        // 统计信息栏
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(12),
          color: Colors.blue.shade50,
          child: Text(
            stats,
            style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w500),
            textAlign: TextAlign.center,
          ),
        ),
        // 输入区域
        Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  controller: textController,
                  decoration: const InputDecoration(
                    hintText: '添加新的 Todo...',
                    border: OutlineInputBorder(),
                    contentPadding: EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                  ),
                  onSubmitted: (value) {
                    if (value.trim().isNotEmpty) {
                      // 通过 .notifier 获取 StateNotifier 实例，调用业务方法
                      ref.read(todoProvider.notifier).addTodo(value.trim());
                      textController.clear();
                    }
                  },
                ),
              ),
              const SizedBox(width: 8),
              ElevatedButton(
                onPressed: () {
                  final text = textController.text.trim();
                  if (text.isNotEmpty) {
                    ref.read(todoProvider.notifier).addTodo(text);
                    textController.clear();
                  }
                },
                child: const Text('添加'),
              ),
            ],
          ),
        ),
        // 操作按钮
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              TextButton(
                onPressed: () {
                  ref.read(todoProvider.notifier).clearCompleted();
                },
                child: const Text('清除已完成'),
              ),
            ],
          ),
        ),
        // Todo 列表
        Expanded(
          child: todos.isEmpty
              ? const Center(
                  child: Text(
                    '暂无 Todo，添加一个吧！',
                    style: TextStyle(color: Colors.grey, fontSize: 16),
                  ),
                )
              : ListView.builder(
                  itemCount: todos.length,
                  itemBuilder: (context, index) {
                    final todo = todos[index];
                    return _TodoItem(
                      todo: todo,
                      onToggle: () {
                        ref.read(todoProvider.notifier).toggleTodo(todo.id);
                      },
                      onDelete: () {
                        ref.read(todoProvider.notifier).removeTodo(todo.id);
                      },
                    );
                  },
                ),
        ),
      ],
    );
  }
}

/// 单个 Todo 项组件
/// 使用 ConsumerWidget，只监听自己需要的 Provider
class _TodoItem extends ConsumerWidget {
  final Todo todo;
  final VoidCallback onToggle;
  final VoidCallback onDelete;

  const _TodoItem({
    super.key,
    required this.todo,
    required this.onToggle,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return ListTile(
      leading: Checkbox(
        value: todo.completed,
        onChanged: (_) => onToggle(),
      ),
      title: Text(
        todo.title,
        style: TextStyle(
          decoration: todo.completed ? TextDecoration.lineThrough : null,
          color: todo.completed ? Colors.grey : null,
        ),
      ),
      trailing: IconButton(
        icon: const Icon(Icons.delete_outline, color: Colors.red),
        onPressed: onDelete,
      ),
    );
  }
}
