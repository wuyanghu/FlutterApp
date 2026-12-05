# 异步与生命周期

- `await` 之后使用 `BuildContext`：必须先判断 `mounted`（State）或 `context.mounted`，再 `setState`、`Navigator`、`showDialog`、`ScaffoldMessenger`。
- `initState()` 里不要直接 `await`；异步初始化放 `Future.microtask` 或标记后执行。
- `setState` 的回调里不要有 `await`；先取数据再 `setState`。
- `StreamSubscription`、`ValueNotifier` / `ChangeNotifier`、`AnimationController`、`Timer`：
  创建处要检查是否有对应的 `cancel` / `dispose` / `removeListener`。
- `FutureBuilder` / `StreamBuilder`：future 不要建在 `build()` 内，避免每次重建都重新请求。
- `compute` / `Isolate` 里不要碰 UI 对象或 `BuildContext`。
- 路由 pop 后继续更新页面状态：确认 `mounted` 判断存在。
