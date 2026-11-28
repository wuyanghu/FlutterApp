import 'package:flutter_riverpod/flutter_riverpod.dart';

// ============================================
// 1. StateProvider - 简单状态（适合基础类型）
// ============================================

/// 简单的计数器 Provider
/// StateProvider 适合管理不需要复杂逻辑的简单状态
final counterProvider = StateProvider<int>((ref) {
  return 0;
});

// ============================================
// 2. StateNotifierProvider - 复杂状态逻辑
// ============================================

/// Todo 数据模型
class Todo {
  final String id;
  final String title;
  final bool completed;

  Todo({
    required this.id,
    required this.title,
    this.completed = false,
  });

  Todo copyWith({String? id, String? title, bool? completed}) {
    return Todo(
      id: id ?? this.id,
      title: title ?? this.title,
      completed: completed ?? this.completed,
    );
  }
}

/// Todo 状态管理器
/// StateNotifier  encapsulates 状态修改逻辑，对外暴露方法
class TodoNotifier extends StateNotifier<List<Todo>> {
  TodoNotifier() : super([]);

  void addTodo(String title) {
    state = [
      ...state,
      Todo(id: DateTime.now().millisecondsSinceEpoch.toString(), title: title),
    ];
  }

  void toggleTodo(String id) {
    state = [
      for (final todo in state)
        if (todo.id == id)
          todo.copyWith(completed: !todo.completed)
        else
          todo,
    ];
  }

  void removeTodo(String id) {
    state = state.where((todo) => todo.id != id).toList();
  }

  void clearCompleted() {
    state = state.where((todo) => !todo.completed).toList();
  }

  /// 派生计算：未完成数量
  int get uncompletedCount => state.where((todo) => !todo.completed).length;

  /// 派生计算：已完成数量
  int get completedCount => state.where((todo) => todo.completed).length;
}

/// Todo 状态 Provider
final todoProvider = StateNotifierProvider<TodoNotifier, List<Todo>>((ref) {
  return TodoNotifier();
});

// ============================================
// 3. Provider - 只读计算值（派生状态）
// ============================================

/// 未完成的 Todo 列表（派生自 todoProvider）
/// Provider 不可变，适合做过滤/计算
final uncompletedTodosProvider = Provider<List<Todo>>((ref) {
  final todos = ref.watch(todoProvider);
  return todos.where((todo) => !todo.completed).toList();
});

/// 统计信息 Provider
final todoStatsProvider = Provider<String>((ref) {
  final todos = ref.watch(todoProvider);
  final total = todos.length;
  final completed = todos.where((t) => t.completed).length;
  return '总计: $total | 已完成: $completed | 未完成: ${total - completed}';
});
