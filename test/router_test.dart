import 'package:flutter_app/router/app_router.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('路由表', () {
    test('每条路径都以 / 开头且互不重复', () {
      final List<String> paths =
          demoRouteEntries.map((AppRouteEntry e) => e.path).toList();
      expect(paths, isNotEmpty);
      for (final String path in paths) {
        expect(path.startsWith('/'), isTrue, reason: '$path 缺少前导斜杠');
      }
      expect(paths.toSet().length, paths.length, reason: '有重复路径');
    });

    test('命名路由表和 GoRoute 表一一对应', () {
      final Set<String> fromEntries =
          demoRouteEntries.map((AppRouteEntry e) => e.path).toSet();
      expect(appRouteTable.keys.toSet(), fromEntries);
    });

    test('每条路径都带模块前缀', () {
      const Set<String> prefixes = <String>{'/demo/', '/performance/'};
      // /circle 是主 App 功能页，/weather 是整个子应用，两者各占一个顶级路径。
      const Set<String> topLevel = <String>{
        '/circle',
        weatherHomePath,
      };
      final List<String> stray = demoRouteEntries
          .map((AppRouteEntry e) => e.path)
          .where((String p) =>
              !prefixes.any(p.startsWith) && !topLevel.contains(p))
          .toList();
      expect(stray, isEmpty, reason: '这些路径没有模块前缀：$stray');
    });

    test('天气子应用已注册', () {
      expect(
        demoRouteEntries.map((AppRouteEntry e) => e.path),
        contains(weatherHomePath),
      );
    });
  });

  group('登录门禁', () {
    test('未登录访问业务页 → 去登录页', () {
      expect(
        resolveRedirect(loggedIn: false, location: '/demo/switch'),
        loginRoutePath,
      );
    });

    test('未登录停在登录页 → 不动', () {
      expect(
        resolveRedirect(loggedIn: false, location: loginRoutePath),
        isNull,
      );
    });

    test('已登录停在登录页 → 回首页', () {
      expect(
        resolveRedirect(loggedIn: true, location: loginRoutePath),
        homeRoutePath,
      );
    });

    test('已登录访问业务页 → 不动', () {
      expect(
        resolveRedirect(loggedIn: true, location: '/performance/iv-slow'),
        isNull,
      );
    });
  });
}
