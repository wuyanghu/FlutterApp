#!/usr/bin/env python3
import os

filepath = '/Users/wupeng/interview/面试/Sentry原理与Flutter集成.md'

with open(filepath, 'r', encoding='utf-8') as f:
    content = f.read()

old_section = """### P0 - 自动性能追踪（启动 + 路由）

**冷启动追踪**：
1. Native SDK 记录 app.start 时间戳
2. SentryFlutter.init() 读取 Native 启动时间，创建 app.start Transaction
3. runApp() -> 首个 Widget 渲染完成 -> TTID（首帧 build 完成）
4. TTFD 需手动调用 reportFullyDisplayed()，或 30s 超时自动结束

**路由追踪（SentryNavigatorObserver）**：
1. Navigator.push -> 创建 ui.load Transaction
2. 页面 build 完成 -> TTID span 结束
3. Transaction finish -> 附带帧率数据"""

new_section = """### P0 - 自动性能追踪（启动 + 路由）

#### 冷启动追踪（源码级）

**Flutter 侧** `NativeAppStartIntegration`：
- 通过 `addTimingsCallback` 等待第一帧渲染完成
- 取 `FrameTiming.rasterFinishWallTime` 作为 `appStartEnd` 时间戳
- 通过 MethodChannel 读取 Native SDK 的启动数据
- 有 V1（static）和 V2（stream）两条生命周期路径

**Native 侧** `SentryAppStartTracker`（iOS 为例）：
- 冷启动起点：`processStartTimestamp`（进程创建时间）
- 温启动起点：`moduleInitializationTimestamp`（模块初始化时间）
- 终点：Flutter 第一帧渲染完成
- 安全阈值：启动超 `SENTRY_APP_START_MAX_DURATION` 则丢弃

**创建的 Span 层级**：
```
app.start.cold（总启动时间）
  ├── Pre Runtime Init（进程创建 → Runtime 初始化）
  ├── Runtime Init（Runtime 初始化 → didFinishLaunching）
  └── app start（didFinishLaunching → 第一帧渲染完成）
```

**Measurement**：`setMeasurement("app_start_cold", duration * 1000)` 写入毫秒值

#### TTID / TTFD（源码级）

由 `SentryTimeToDisplayTracker` 实现：

**TTID（首屏时间）**：
- Span operation = `ui.load.initial.display`
- 触发：`reportInitialDisplay()` 在 `viewWillAppear` 中自动调用
- 实际结束：等**下一帧渲染完成**（`SentryFramesTracker` 监听 `framesTrackerHasNewFrame:`）
- Measurement：`time_to_initial_display`（毫秒）

**TTFD（完整显示时间）**：
- Span operation = `ui.load.full.display`
- 需**手动调用** `reportFullyDisplayed()`
- 不调用则 30s 超时，以 `deadlineExceeded` 状态结束
- Measurement：`time_to_full_display`（毫秒）
- TTID 与 TTFD 的 startTimestamp 相同（= Transaction 开始时间）

#### 路由追踪（SentryNavigatorObserver）

- `Navigator.push` → `SentryNavigatorObserver.didPush`
- 创建 Transaction（name = 路由名, operation = `ui.load`）
- 同时创建 TTID Span（`ui.load.initial.display`）
- 下一帧渲染完成 → TTID 结束 → 写入 measurement
- Transaction finish → 附带帧率 4 个指标（total/slow/frozen/delay）

#### 完整数据流

```
App 冷启动：
  Native SDK 记录 processStartTimestamp
  → Flutter 第一帧渲染完成（addTimingsCallback）
  → 读取 Native 启动数据
  → 创建 app.start.cold Transaction + 子 Span
  → setMeasurement("app_start_cold", ms)
  → 同时启动 TTID/TTFD 追踪

路由导航：
  Navigator.push(RouteName)
  → SentryNavigatorObserver.didPush
  → 创建 Transaction(name="RouteName", op="ui.load")
  → 创建 TTID Span (ui.load.initial.display)
  → 下一帧渲染完成 → TTID 结束 → measurement("time_to_initial_display")
  → [可选] reportFullyDisplayed() → TTFD 结束 → measurement("time_to_full_display")
  → Transaction finish → 附带帧率指标
```"""

if old_section in content:
    content = content.replace(old_section, new_section)
    with open(filepath, 'w', encoding='utf-8') as f:
        f.write(content)
    print(f'OK: updated, {len(content)} chars, {content.count(chr(10))+1} lines')
else:
    print('ERROR: old section not found!')
    # Debug: show what we're looking for
    print('---looking for---')
    print(old_section[:100])
