# FlutterApp
flutter study
# [demo](https://github.com/wuyanghu/FlutterApp)

# 工程结构

```
lib/
├── main.dart          入口：Sentry、泄漏检测初始化 → my_app
├── my_app/            业务代码（登录、朋友圈、抽屉、tabbar、FFI 页）
├── best_ui/           第三方 UI 模板，约 9000 行，当参考看，别在里面加业务
├── generated/         intl 生成的本地化代码
├── router/            唯一的路由表（GoRouter）：路径、登录门禁、跳转入口
├── weather_app/       天气子应用：app/ core/ features/weather/ 分层，整体搬入
└── demos/             各类独立 Demo，统一从「Demos 总入口」进
    ├── index.dart
    ├── alg/           数组 / 链表 / 双指针 / 滑动窗口 / 单调栈 / DFS / 贪心 / 排序
    ├── flutter_demo/  组件、动画、绘制，以及 bloc / getx / riverpod / provider
    ├── performance/   懒加载、Rive 动画、内存泄漏复现、DevTools
    ├── leak_detector/ 页面泄漏检测，全局挂在 navigatorObservers 上
    └── log_core_ffi/  Dart 通过 dart:ffi 调 C 日志核心
native/log_core_ffi/   FFI 的 C 源码（Android 走 CMake，iOS 编进 Runner target）
ios/SwiftStudyNative/  Swift 原生页面，本地 pod，SwiftUI + UIKit 混编
tool/                  build_runner 素材、一次性脚本，不参与 App 编译
assets/demos/          Demo 专用资源
assets/data/           离线假数据，Util.mock() 按 action 拼路径读这里
```

**命名规范**：`lib/` 下所有目录和 `.dart` 文件一律 snake_case（`best_ui/`、
`my_app/help/network/request.dart`、`flutter_demo/flutter_in_action/wp2_chapter.dart`），
新加文件按这个来。类名仍是 PascalCase，两者别混。

**入口**：首页第一个 Tab 就是「Demos 总入口」（第二个 Tab 是性能优化）。
左上角菜单里也留了一份，从任意 Tab 都能直接打开。

**demos 的来历**：这五个原本是 `component_demos/` 下各自独立的 package，各有 pubspec 和
platform 目录。已经并进主工程，别再拆回去 —— 子包的 `build/` 产物 `flutter clean` 清不到，
堆起来能到几个 G，而真正的源码只有 1.3M。

**动 FFI 的原生代码要改两处**：C 源码在 `native/log_core_ffi/`，Android 由
`android/app/build.gradle` 的 `externalNativeBuild` 挂上去，iOS 是在
`ios/Runner.xcodeproj` 里直接引用那个 `.c`。新增源文件时两边都要加，否则只有一个平台能跑。

**`lib/weather_app/` 别拆着改**：它原本是一个独立的 Flutter 工程，`app/`（应用壳）、
`core/`（最内层）、`features/weather/{data,domain,presentation}/`（分层实现）是刻意的设计，
目录层级和源码里的相对 import 一字未动，连入口壳都没往里加 —— 跳转在
`lib/router/app_router.dart` 里直接指向 `app/home_screen.dart`。不要把某个 class
单独抽到别处。`test/weather_app/architecture_test.dart` 会扫
`lib/weather_app/` 检查依赖方向：domain 不碰 Flutter/Dio/外层，presentation 不碰 data
（`di_providers.dart` 是唯一例外），core 不认识 features，feature 之间互不可见。

**`FlutterApp/` 目录**：2025-05 的整包快照，git 不追踪，别在那里改代码。

# 路由

用 **go_router**，全部注册在 `lib/router/app_router.dart` 的 `demoRouteEntries` 里，44 条。
选它不选 auto_route 的原因：不用给 40 多个页面加 `@RoutePage()` 跑 build_runner（工程里已有
`tool/flutter_demo_codegen` 那套 builder，混一起容易互相覆盖），而且现有的
`Map<String, WidgetBuilder>` 模式可以直接映射过来。

**路径规则**：`/模块/页面`，四类 —— `/demo/*`、`/performance/*`、`/weather`（整个天气子应用，
顶级路径），其余零散的功能页（如 `/circle`）。页面自己的常量就是路径，例如
`SwitchDemo.route = '/demo/switch'`；天气页没有自己的 Widget 类，路径是
`app_router.dart` 里的 `weatherHomePath = '/weather'`。

**加一个页面**：① 页面类上写 `static const String route = '/demo/xxx';`
② 在 `appRouteTable` 的同一个列表 `demoRouteEntries` 里加一行 `AppRouteEntry(XxxPage.route, ...)`
③ 列表页里 `DemoItem(route: XxxPage.route)`。**别写字面量路径**，`lazy_main.dart` 之前就写着
`route: '/iv-slow'`，改路径后静默失效。

**跳转只有一种写法**：`pushRoute(context, XxxPage.route)`。它内部先找 GoRouter，找不到就退回
`Navigator.pushNamed` —— 单独跑 `performance/` 目录时那层 MaterialApp 里没有 GoRouter，靠这个兜底。

**登录门禁**在 `createAppRouter` 的 `redirect` 里，用的是 `resolveRedirect` 这个纯函数：
没 token 一律落 `/login`，有 token 还停在 `/login` 就回首页。`_MyApp._token` 是 `ValueNotifier`，
既当 `refreshListenable` 也给门禁取状态，登录/退出改这个值就行，不用再 `setState`。

**还没做的两件事**，等真有需求再说：
- 底部三个 Tab 仍是 `_selectedIndex` 切换，不是路由，所以没法用 URL 直接打开「Me」。要做得换成
  `StatefulShellRoute.indexedStack`，会改掉 Tab 切换的手感。
- 还有 17 处 `Navigator.push(MaterialPageRoute(...))` 是直接 new 页面对象（大多带构造参数），
  没走路由表。它们在 GoRouter 下能正常工作，只是不进 URL。

# 天气应用（weather_app）

原工程在 `工程/weather_app`，是一个独立的 Flutter 工程。整体搬进 `lib/weather_app/`，
原目录保留不动。搬的是 `lib/` 和 `test/`，`.dart_tool/`、`build/`、平台目录不进主工程。

**结构原封不动**：`app/` → `core/` → `features/weather/{data,domain,presentation}/`
这四层，以及源码里的 36 处相对 import，全部逐字节照搬 —— `lib/weather_app/` 里
**没有新增任何文件**，原来的 `main.dart` / `WeatherApp` 也留着，测试还在用。

**跳转直接指向 `HomeScreen`**：`/weather` 这条路由的 builder 就是
`ProviderScope` + `Theme(AppTheme.light())` + `HomeScreen`。前两层是宿主装配
（`HomeScreen` 是 `ConsumerWidget`，且天气卡片要自己的主题），放在 `app_router.dart`
里，不塞进 `weather_app/`。**不套第二个 MaterialApp**，页面栈交给 GoRouter，返回键才通。

**测试**：放在 `test/weather_app/` 下，import 前缀从 `package:weather_app/...` 换成
`package:flutter_app/weather_app/...`。`architecture_test.dart` 的扫描目录从
`Directory('lib')` 收窄成 `Directory('lib/weather_app')`，否则会扫到 demos 那些无关模块，
分层断言就变成假绿了。`test/weather_home_test.dart` 验证 `/weather` 的 builder
直接产出 `HomeScreen`、自带 ProviderScope，以及 GoRouter 能推过去。

**入口**：首页「Demos 总入口」→「天气应用」，或者直接 `/weather`。
天气是完整子应用，所以占顶级路径，不塞进 `/demo/*`。路径常量是
`app_router.dart` 里的 `weatherHomePath`，别写字面量。

**环境跟着抬了两处**（不改 weather_app 源码的代价）：
- `sdk` 下限 `2.17.0` → `3.12.0`：源码用了 `sealed class`、switch 表达式、私有命名参数
  （`this._reporter`）和重复通配符 `(_, _)`，这些是 Dart 3.12 的语言特性。
- `dio` `5.8.0+1` → `5.11.1`：5.8/5.9 删掉了 `DioExceptionType.transformTimeout`，
  而 weather_app 的错误映射表和测试里都在用它。5.11.1 就是原工程开发和跑测试的版本。

抬 SDK 连带给主工程老代码补了 7 处纯语法适配（Dart 3 不再允许的老写法）：
`title_view.dart` 默认值的 `:` 改 `=`、`range_slider_view.dart` 的 switch 补 `case null`、
`request.dart` 的 `DYBase` 改成 `mixin class`（`refresh.dart` 用 `with` 混入它）。逻辑没动。

# iOS 原生混编（SwiftStudy）

原来的 SwiftStudy 是个独立 iOS App，去掉 App 壳后整体搬进 `ios/SwiftStudyNative/`，
做成**本地 CocoaPod** 编进 Runner。

- **为什么不逐文件加进 pbxproj**：几十个 Swift 文件要一个个补 PBXBuildFile 和 Sources 阶段，
  以后增删文件还得再改一次工程文件。本地 pod 只要一行 `source_files`，目录里加减文件不用动工程。
- **App 壳丢掉了**：原工程的 AppDelegate / SceneDelegate / Main.storyboard / Info.plist /
  Assets.xcassets 都没搬，启动流程完全由 Runner 控制。
- **入口只有一处**：「Demos 总入口」里的「Swift 原生页面」。
  Dart 侧在 `lib/my_app/native_page/native_page_channel.dart`，走 MethodChannel `swift_study/page`；
  iOS 侧在 `Runner/AppDelegate.swift` 里接住，把 `MenuView` 包成 `UIHostingController` 全屏 present。
- **不要在外面套 UINavigationController**：`MenuView` 自带 `NavigationStack`，再套一层会出现
  两条导航栏；而且 present 出来的页面没有系统返回入口。现在是纯容器 VC + 右上角悬浮关闭按钮。
- **最低版本被抬到 iOS 17**：界面用了 `NavigationStack`（16+）和 `@Observable`（17+），
  所以 `ios/Podfile` 和 Runner 的 `IPHONEOS_DEPLOYMENT_TARGET` 都改成了 17.0。
- **只有 iOS 有实现**：Android 侧调这个通道会返回 false，界面弹提示。

## 蓝牙 BLE Demo（`ios/SwiftStudyNative/Sources/Bluetooth/`）

原生页「蓝牙 BLE（广播 / 接收）」，一台设备当从机、另一台当主机联调。

| 文件 | 作用 |
| --- | --- |
| `BLEProtocol.swift` | service / 特征 UUID、应用层帧格式 `[0xA5][长度 2][载荷][校验 1]`、`BLEFrameDecoder` 攒包解帧 |
| `BLEPeripheralController.swift` | 从机：注册服务 → 广播 → 等订阅 → 按 MTU 切包推数据 → 收主机写的指令 |
| `BLECentralController.swift` | 主机：扫描 → 连接 → 发现服务 / 特征 → 订阅 CCCD → 收 notify，断线指数退避重连 |
| `BLEDemoView.swift` | SwiftUI 页面，角色切换 + 状态卡 + 日志 |

- **为什么自己定帧格式**：BLE 保证的是字节流，一次 notify 回调可能是半条消息，也可能两条粘在一起。
  长度前缀 + 缓冲区是接收端唯一的解法，直接按回调切业务数据必错。
- **`NSBluetoothAlwaysUsageDescription` 已加**：缺这个键会被系统静默拒绝，表现是「什么都没发生」。
- **模拟器上没有蓝牙**：状态会停在「设备不支持蓝牙」，必须两台真机。

改 Swift 源码不用 `pod install`；**新增 / 删除源文件必须重跑**，`Pods.xcodeproj` 的文件列表是
`pod install` 时按 `source_files` 通配生成的。改 podspec（比如加 framework）同理。

# 效果图
## 个人页
![IMG_0327.PNG](https://cdn.nlark.com/yuque/0/2021/png/12914552/1621942682663-4d4fbdf3-98d3-4f6c-ad80-fb2ddcef9529.png#align=left&display=inline&height=667&margin=%5Bobject%20Object%5D&name=IMG_0327.PNG&originHeight=1334&originWidth=750&size=89764&status=done&style=none&width=375)
![IMG_0330.PNG](https://cdn.nlark.com/yuque/0/2021/png/12914552/1621942698039-b31d57f2-34e4-4d7a-8318-893eaf5b771f.png#align=left&display=inline&height=667&margin=%5Bobject%20Object%5D&name=IMG_0330.PNG&originHeight=1334&originWidth=750&size=75473&status=done&style=none&width=375)


## 


## 登录


![IMG_0331.PNG](https://cdn.nlark.com/yuque/0/2021/png/12914552/1621942732322-4aa6f8dc-98ff-45b3-b6d3-2d796baa5bd7.png#align=left&display=inline&height=667&margin=%5Bobject%20Object%5D&name=IMG_0331.PNG&originHeight=1334&originWidth=750&size=86064&status=done&style=none&width=375)


## 朋友圈


![](https://cdn.nlark.com/yuque/0/2021/png/12914552/1621942476782-4b62b5cf-445e-4348-b299-520d9f3bd1cc.png#align=left&display=inline&height=569&margin=%5Bobject%20Object%5D&originHeight=569&originWidth=320&size=0&status=done&style=none&width=320)


![](https://cdn.nlark.com/yuque/0/2021/png/12914552/1621942476874-8c1f7b51-3781-473a-845a-a854d7bf0c62.png#align=left&display=inline&height=569&margin=%5Bobject%20Object%5D&originHeight=569&originWidth=320&size=0&status=done&style=none&width=320)


![](https://cdn.nlark.com/yuque/0/2021/png/12914552/1621942476878-5f8fd9f0-6162-4279-9e32-0bc1e67f1753.png#align=left&display=inline&height=569&margin=%5Bobject%20Object%5D&originHeight=569&originWidth=320&size=0&status=done&style=none&width=320)


![](https://cdn.nlark.com/yuque/0/2021/png/12914552/1621942476867-b8e6f1e2-b177-4a4c-a987-f14db44c64a6.png#align=left&display=inline&height=569&margin=%5Bobject%20Object%5D&originHeight=569&originWidth=320&size=0&status=done&style=none&width=320)


![](https://cdn.nlark.com/yuque/0/2021/png/12914552/1621942476805-bc9a56f0-5333-4559-abcc-020af921d3d5.png#align=left&display=inline&height=569&margin=%5Bobject%20Object%5D&originHeight=569&originWidth=320&size=0&status=done&style=none&width=320)


![](https://cdn.nlark.com/yuque/0/2021/png/12914552/1621942476818-274019b5-9430-4cad-924c-aaf482a5786b.png#align=left&display=inline&height=569&margin=%5Bobject%20Object%5D&originHeight=569&originWidth=320&size=0&status=done&style=none&width=320)


![IMG_0328.PNG](https://cdn.nlark.com/yuque/0/2021/png/12914552/1621942694100-797a33f1-4a43-4138-b8be-3172dadf97e6.png#align=left&display=inline&height=667&margin=%5Bobject%20Object%5D&name=IMG_0328.PNG&originHeight=1334&originWidth=750&size=771962&status=done&style=none&width=375)


![IMG_0329.PNG](https://cdn.nlark.com/yuque/0/2021/png/12914552/1621942696946-93d8c65b-3c5c-4120-98d1-bdeccdd3fa88.png#align=left&display=inline&height=667&margin=%5Bobject%20Object%5D&name=IMG_0329.PNG&originHeight=1334&originWidth=750&size=261982&status=done&style=none&width=375)


# 如何转json
推荐一个网站:[在线json转model](https://javiercbk.github.io/json_to_dart/)。
如果碰到报错，可能是关键字错误。另外，实际应用中要处理null,否则赋值到组件中会报错。
# 图片框架
使用:cached_network_image
如果是空url，就不要访问了，直接使用Image.asset。
列表访问太多的空url,控制台不停的报异常，情况差的时候内存溢出了。


```
18. * thread #16, name = 'io.flutter.worker.4', stop reason = EXC_RESOURCE RESOURCE_TYPE_MEMORY (limit=1450 MB, unused=0x0)
    frame #0: 0x00000001035e1874 Flutter`ycc_rgb_convert + 144
Flutter`ycc_rgb_convert:
->  0x1035e1874 <+144>: strb   w20, [x3]
    0x1035e1878 <+148>: ldr    x20, [x13, x7, lsl #3]
    0x1035e187c <+152>: ldr    x19, [x12, x19, lsl #3]
    0x1035e1880 <+156>: add    x19, x19, x20
Target 0: (Runner) stopped.
```


# null处理
在赋值给Widget，一定要处理好null,否则直接报错。
# CircularProgressIndicator被拉伸


```
Widget customCircularProgressIndicator() {
    return Center(
        child: SizedBox(
      width: 40,
      height: 40,
      child: CircularProgressIndicator(),
    ));
  }
```


