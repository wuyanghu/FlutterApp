/// 领域实体 —— 纯不可变数据，不含 JSON / HTTP 知识。
///
/// 由 data 层把 Open-Meteo 载荷翻译成它们，换数据提供方只需要动 `data/`。
///
/// [Place] 不在本文件而在 `domain/place.dart`：它不是天气的概念
/// （字段里一个天气词都没有），只是被天气消费。
library;

import 'place.dart';

// 某一时刻观测到的天气状况。
//
// 可空性即语义：带 `?` 的项可能没有（UI 要能不显示）；非空的 temperature /
// weatherCode / isDay 缺了数据就不成立，由转换层整次失败，不把判空推给 UI。
class CurrentWeather {
  const CurrentWeather({
    required this.temperature,
    required this.weatherCode,
    required this.isDay,
    this.apparentTemperature,
    this.humidity,
    this.windSpeed,
    this.precipitation,
  });

  /// 当前温度（°C），非空。
  final double temperature;

  /// WMO 天气现象码（0=晴、3=阴、95=雷暴…），图标映射见 `weather_icon.dart`。非空。
  final int weatherCode;

  /// 白天 / 夜间决定图标用哪一套。它不是可选项：图标只有这两种形态，
  /// 没有"不知道"的第三种 —— 拿 `true` 兜底就是用一个真值表达缺失。
  final bool isDay;

  /// 体感温度（°C）。接口可能不给 → null，UI 不显示这一格。
  final double? apparentTemperature;

  /// 相对湿度（%）。可能不给 → null。
  final int? humidity;

  /// 风速（km/h，Open-Meteo 默认单位）。可能不给 → null。
  final double? windSpeed;

  /// 前一小时的累计降水。`0.0` 是"实测没下雨"，`null` 是"没有这个测量" ——
  /// 这两件事必须分得开，否则界面会显示一条它其实不知道的信息。
  final double? precipitation;
}

// 一个小时级预报，取自 repository 保留的那 24 个小时。
class HourlyWeather {
  const HourlyWeather({
    required this.time,
    required this.temperature,
    required this.weatherCode,
    this.precipitationProbability,
  });

  /// 该小时的时间点（服务端时区），非空。
  final DateTime time;

  /// 该小时温度（°C），非空。
  final double temperature;

  /// WMO 天气码，非空。
  final int weatherCode;

  /// 部分地区 / 部分模型不给；为 null 时 UI 不显示这一格，而不是显示 0%。
  final int? precipitationProbability;
}

// 一天的预报，包含列表要画成条形的那段最低/最高温度区间。
class DailyWeather {
  const DailyWeather({
    required this.date,
    required this.weatherCode,
    required this.temperatureMax,
    required this.temperatureMin,
    this.precipitationProbability,
  });

  /// 该天日期，非空。
  final DateTime date;

  /// WMO 天气码，非空。
  final int weatherCode;

  /// 当天最高温（°C），非空。
  final double temperatureMax;

  /// 当天最低温（°C），非空。
  final double temperatureMin;

  /// 当天降水概率；部分地区 / 部分模型不给 → null。
  final int? precipitationProbability;
}

/// 一次成功预报请求的聚合根。
class WeatherReport {
  const WeatherReport({
    required this.place,
    required this.currentTime,
    required this.current,
    required this.hourly,
    required this.daily,
  });

  /// 所查地点，非空。
  final Place place;

  /// 服务端给出的「现在」（时区由服务端算），非空。
  final DateTime currentTime;

  /// 当前天气，非空。
  final CurrentWeather current;

  /// 24 小时预报，非空。
  final List<HourlyWeather> hourly;

  /// 每日预报，非空。
  final List<DailyWeather> daily;
}
