/// 零散的时间 / 数字格式化辅助。
///
/// 刻意保持手写而不引入 `intl` —— 这里的格式化面很小，少一个依赖就少一条要
/// 盯着的升级路径。
class Formatters {
  Formatters._();

  static const _weekdays = ['周一', '周二', '周三', '周四', '周五', '周六', '周日'];

  /// 本地时间，形如 "14:05"。
  static String hhmm(DateTime t) =>
      '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';

  /// 本地化的星期名；当天显示为 "今天"。
  ///
  /// [now] 必须显式传入（应传 `WeatherReport.currentTime`）：时区由服务端算，
  /// 设备时区未必是所查城市的，用 `DateTime.now()` 会算错「今天」。
  ///
  /// 顺带它成了纯函数，测试能直接换一个「现在」来断言。
  static String weekday(DateTime d, DateTime now) {
    if (d.year == now.year && d.month == now.month && d.day == now.day) {
      return '今天';
    }
    return _weekdays[d.weekday - 1];
  }
}
