import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// 分层约束的机器检查：约定会腐化，写在 README 里不会报错，这个测试会。
///
/// 扫描文件而不是看 `pubspec`：依赖声明是包级别的，分层是单文件级别的
/// 约束，粒度对不上（包里确实有 dio，但不该出现在 domain）。
void main() {
  // 并入主工程后 lib/ 下还有 demos 等别的模块，扫描范围必须收窄到
  // weather_app 子树，否则分层规则会被无关文件干扰（也避免假绿）。
  List<File> dartFiles() => Directory('lib/weather_app')
      .listSync(recursive: true)
      .whereType<File>()
      .where((f) => f.path.endsWith('.dart'))
      .toList();

  Iterable<String> importsOf(File f) => RegExp(
        r'''^\s*(?:import|export)\s+['"]([^'"]+)['"]''',
        multiLine: true,
      ).allMatches(f.readAsStringSync()).map((m) => m.group(1)!);

  /// 把相对 import 还原成相对 `lib/` 的路径 —— 分层规则是按目录说的，而
  /// 文件里写的是 `../../../` 这种相对写法，不还原就看不出它落在哪一层。
  String resolveImport(String fromPath, String importPath) {
    if (!importPath.startsWith('.')) return importPath;
    final segments = fromPath.split('/')..removeLast();
    for (final part in importPath.split('/')) {
      if (part == '.') continue;
      if (part == '..') {
        segments.removeLast();
        continue;
      }
      segments.add(part);
    }
    return segments.join('/');
  }

  /// 文件所属的 feature 名；不在 feature 下则返回 null。
  String? featureOf(String path) =>
      RegExp(r'features/([^/]+)/').firstMatch(path)?.group(1);

  // 场景：前置探针 —— 文件数 ≥ 15，防止目录拿错/正则失效导致后续断言假绿。
  test('scans a non-trivial number of files', () {
    // 目录拿错或正则失效时，下面每条断言都会因为「没找到违规」而假绿 ——
    // 这条先把这个漏洞堵上。
    expect(dartFiles().length, greaterThanOrEqualTo(15));
  });

  // 场景：分层校验 —— domain 不得 import Flutter / Dio / data / presentation（保持纯 Dart 契约层）。
  test('domain imports neither Flutter, Dio, nor the outer layers', () {
    final violations = <String>[];
    for (final f in dartFiles().where((f) => f.path.contains('/domain/'))) {
      for (final import in importsOf(f)) {
        if (import.startsWith('package:flutter') ||
            import.startsWith('package:dio') ||
            import.contains('/data/') ||
            import.contains('/presentation/')) {
          violations.add('${f.path} → $import');
        }
      }
    }
    // 这条约束的分量在于：domain 能在纯 Dart VM 里跑测试，而不是「我觉得分层了」。
    expect(violations, isEmpty,
        reason: 'domain 一旦依赖 Flutter / Dio / 外层，就不再是纯 Dart 契约层');
  });

  // 场景：分层校验 —— presentation 不得 import data（di_providers 装配处是唯一例外）。
  test('presentation does not reach into data, except for DI assembly', () {
    final violations = <String>[];
    for (final f in dartFiles().where((f) => f.path.contains('/presentation/'))) {
      // DI 装配处是唯一允许知道具体实现的地方 —— 换数据源只改它一个文件。
      // 这个例外必须显式写出来，否则「presentation 直接 import data」会一点点扩散。
      if (f.path.endsWith('di_providers.dart')) continue;
      for (final import in importsOf(f)) {
        if (import.contains('/data/')) violations.add('${f.path} → $import');
      }
    }
    expect(violations, isEmpty,
        reason: 'presentation 只能看见 domain；具体实现由 DI 装配处注入');
  });

  // 场景：分层校验 —— data 不得依赖 presentation（依赖方向单向）。
  test('data does not depend on presentation', () {
    final violations = <String>[];
    for (final f in dartFiles().where((f) => f.path.contains('/data/'))) {
      for (final import in importsOf(f)) {
        if (import.contains('/presentation/')) {
          violations.add('${f.path} → $import');
        }
      }
    }
    expect(violations, isEmpty, reason: '依赖方向必须单向：presentation → domain ← data');
  });

  // 场景：分层校验 —— core 最内层不得认识 features（否则提不出来）。
  test('core does not depend on features', () {
    final violations = <String>[];
    for (final f in dartFiles().where((f) => f.path.contains('/core/'))) {
      for (final import in importsOf(f)) {
        if (resolveImport(f.path, import).contains('/features/')) {
          violations.add('${f.path} → $import');
        }
      }
    }
    expect(violations, isEmpty,
        reason: 'core 是最内层：它一旦认识 feature，就再也提不出来了');
  });

  // 场景：分层校验 —— feature 之间互不可见（防止顺手 import 导致拆不开）。
  test('features do not import each other', () {
    final violations = <String>[];
    for (final f in dartFiles().where((f) => featureOf(f.path) != null)) {
      final own = featureOf(f.path);
      for (final import in importsOf(f)) {
        final target = featureOf(resolveImport(f.path, import));
        if (target == null || target == own) continue;
        violations.add('${f.path} → $import');
      }
    }
    // 这条现在只有一个 feature，价值在第二个加进来那天：那时「顺手 import」
    // 是最省事的写法，也是两个 feature 再也拆不开的第一步。
    expect(violations, isEmpty, reason: 'feature 之间必须互不可见');
  });
}
