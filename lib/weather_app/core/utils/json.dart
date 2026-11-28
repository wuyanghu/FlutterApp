/// 从 JSON 取值的工具：只回答「有没有」，不替调用方编一个值。
///
/// 只有 `…OrNull` 一族 —— 拿不到就返回 null，由转换层决定「这一项不显示」
/// 还是「这条数据不成立」。工具本身不具备把缺失变成合法值的能力。
///
/// 住 core 是因为它与业务无关：JSON 取值该不该容错是解析层的通用判断。
class Json {
  const Json._();

  static int? toIntOrNull(Object? v) => (v is num) ? v.toInt() : null;

  static double? toDoubleOrNull(Object? v) => (v is num) ? v.toDouble() : null;

  /// Open-Meteo 的 `is_day` 是 0 / 1 —— 缺失时返回 null，而不是当成"夜间"。
  static bool? toBoolOrNull(Object? v) => (v is num) ? v == 1 : null;
}
