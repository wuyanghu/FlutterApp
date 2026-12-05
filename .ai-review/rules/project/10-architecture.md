# 工程架构

## 目录职责

- `lib/my_app/`：主 App 业务，按功能分目录（`circle_of_friends` / `help` / `login` / `media` / `mine` / `tabbar` 等）。
- `lib/weather_app/`：独立天气模块，按 app / domain / data 分层。
- `lib/demos/`：技术演示，允许直接使用底层 API，不套业务架构约束。
- `lib/best_ui/`：UI 模板集合，以展示为主。
- `lib/router/`：集中式路由表。

## 依赖方向

- 业务模块不要反向依赖 `lib/demos/` 或 `lib/best_ui/`。
- 跨模块调用走公开入口（页面、服务、模型），不要直接取对方内部实现。
- UI 层不要直接拼 SQL、直接访问数据库；经数据层封装。
- 新增页面走 `lib/router` 的命名路由，不要用裸 `MaterialPageRoute` 绕过路由表；改路由时检查参数解析和空值处理。

## 状态管理

- 遵循所在目录已有的方案（bloc / riverpod / get / provider），不要在同一个页面里混用两套。
- `Get.put` / `Provider` 的创建位置与生命周期要匹配页面；不要在 `build()` 里重复注册。
- `setState` 只用于局部 UI 状态；跨页面共享状态走项目已有的状态管理。
