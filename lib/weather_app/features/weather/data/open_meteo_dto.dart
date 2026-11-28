/// Open-Meteo 响应 DTO：只描述接口返回的形状，不是业务对象
/// （业务对象是 domain 的 `Place` 与 `WeatherReport`）。
///
/// 两个 endpoint 的解析集中于此，接口字段变动只改这里。
///
/// 数值字段一律可空：天气里 0 本身就是有效值（WMO 0 = 晴、0° = 零度），
/// 缺失用 null 区分，不能用 0 兜底。
///
/// 字段缺了怎么处理交给转换层；取值走 `core/utils/json.dart`，
/// 它只回答「有没有」，不返回默认值。
library;

import '../../../core/utils/json.dart';

// /search 的响应载荷，保持 API 自己的那种结构。
class GeocodingResponse {
  const GeocodingResponse(this.results);

  /// 命中地点列表；空列表即「无匹配」。
  final List<PlaceDto> results;

  static GeocodingResponse fromJson(Map<String, dynamic> json) {
    final list = (json['results'] as List<Object?>?) ?? const [];
    return GeocodingResponse(
      list
          .map(
            (e) => PlaceDto.fromJson(
              (e as Map<Object?, Object?>).cast<String, dynamic>(),
            ),
          )
          .toList(),
    );
  }
}

// 一条 geocoder 命中结果，按 JSON 字段名取值；在 repo 中转为领域 Place。
//
// 纯展示信息（country / admin1 / countryCode / featureCode）用 `?? ''`：
// 空串在 UI 侧就是「不显示」；坐标与名字必须可空，缺了交给转换层丢弃。
class PlaceDto {
  const PlaceDto({
    required this.id,
    required this.name,
    required this.country,
    required this.countryCode,
    required this.admin1,
    required this.latitude,
    required this.longitude,
    required this.admin2,
    required this.featureCode,
    required this.population,
  });

  /// GeoNames 地点 ID，可空（接口可能不给）。
  final int? id;
  /// 地点名称，可空（缺了交给转换层丢弃）。
  final String? name;
  /// 国家名；接口缺省时填空串（UI 不显示）。
  final String country;
  /// ISO 国家码（CN / TW / HK…）；缺省为空串。
  final String countryCode;
  /// 一级行政区（省 / 州）；缺省为空串。
  final String admin1;
  /// 纬度，可空（缺了整条丢弃）。
  final double? latitude;
  /// 经度，可空（缺了整条丢弃）。
  final double? longitude;
  /// 二级行政区（市 / 县）；缺省为空串。
  final String admin2;

  /// GeoNames 分类（`PPLA2` 城市、`PPL` 村庄、`AIRP` 机场…）与普查人口数 ——
  /// 结果排序就是建立在这两个信号之上。
  final String featureCode;
  /// 人口，用于排序；可空。
  final int? population;

  static PlaceDto fromJson(Map<String, dynamic> j) => PlaceDto(
    id: Json.toIntOrNull(j['id']),
    name: j['name'] as String?,
    country: (j['country'] as String?) ?? '',
    countryCode: (j['country_code'] as String?) ?? '',
    admin1: (j['admin1'] as String?) ?? '',
    latitude: Json.toDoubleOrNull(j['latitude']),
    longitude: Json.toDoubleOrNull(j['longitude']),
    admin2: (j['admin2'] as String?) ?? '',
    featureCode: (j['feature_code'] as String?) ?? '',
    population: Json.toIntOrNull(j['population']),
  );
}

// /forecast 的响应载荷：current + hourly + daily。
class ForecastResponse {
  const ForecastResponse(this.current, this.hourly, this.daily);

  /// 当前天气快照。
  final CurrentDto current;
  /// 逐小时预报块。
  final HourlyDto hourly;
  /// 每日预报块。
  final DailyDto daily;

  static ForecastResponse fromJson(Map<String, dynamic> j) => ForecastResponse(
    CurrentDto.fromJson(
      (j['current'] as Map<Object?, Object?>).cast<String, dynamic>(),
    ),
    HourlyDto.fromJson(
      (j['hourly'] as Map<Object?, Object?>).cast<String, dynamic>(),
    ),
    DailyDto.fromJson(
      (j['daily'] as Map<Object?, Object?>).cast<String, dynamic>(),
    ),
  );
}

// `current` 对象，键就是我们请求的那些参数名。
class CurrentDto {
  const CurrentDto({
    required this.temperature,
    required this.apparentTemperature,
    required this.humidity,
    required this.windSpeed,
    required this.precipitation,
    required this.weatherCode,
    required this.isDay,
    required this.time,
  });

  /// 当前温度（°C），可空（接口可能不给）。
  final double? temperature;
  /// 体感温度（°C），可空。
  final double? apparentTemperature;
  /// 相对湿度（%），可空。
  final int? humidity;
  /// 风速（km/h），可空。
  final double? windSpeed;
  /// 当前小时累计降水，可空。
  final double? precipitation;
  /// WMO 天气码，可空。
  final int? weatherCode;
  /// 白天 / 夜间（1 / 0），可空。
  final bool? isDay;

  /// 观测时刻。24h 裁剪与「今天」判断全靠它，缺失必须整次失败，
  /// 不能回落到 `DateTime.now()`（那会用设备时间冒充服务端时间）。
  final String? time;

  static CurrentDto fromJson(Map<String, dynamic> j) => CurrentDto(
    temperature: Json.toDoubleOrNull(j['temperature_2m']),
    apparentTemperature: Json.toDoubleOrNull(j['apparent_temperature']),
    humidity: Json.toIntOrNull(j['relative_humidity_2m']),
    windSpeed: Json.toDoubleOrNull(j['wind_speed_10m']),
    precipitation: Json.toDoubleOrNull(j['precipitation']),
    weatherCode: Json.toIntOrNull(j['weather_code']),
    isDay: Json.toBoolOrNull(j['is_day']),
    time: j['time'] as String?,
  );
}

// `hourly` 块：并行数组，每个小时一项。
class HourlyDto {
  const HourlyDto(
    this.time,
    this.temperature,
    this.weatherCode,
    this.precipitationProbability,
  );

  /// 各小时 / 天的时间点（服务端时区）。
  final List<String> time;
  /// 各小时温度（°C），缺失项为 null。
  final List<double?> temperature;
  /// 各小时 / 天 WMO 天气码，缺失项为 null。
  final List<int?> weatherCode;
  /// 各小时 / 天降水概率（%），缺失项为 null。
  final List<int?> precipitationProbability;

  static HourlyDto fromJson(Map<String, dynamic> j) {
    final times = (j['time'] as List<Object?>?)?.cast<String>() ?? const [];
    final n = times.length;

    /// 按 `time` 的长度对齐并行数组：短一截的那些位置给 null（那一个小时
    /// 的这一项缺失），整个 key 不存在时整列都是 null。两种情况都不填默认
    /// 值 —— 由转换层决定这一小时要不要。
    List<T?> sized<T>(List<Object?>? raw, T? Function(Object?) f) => [
      for (var i = 0; i < n; i++)
        f(raw != null && i < raw.length ? raw[i] : null),
    ];

    return HourlyDto(
      times,
      sized(j['temperature_2m'] as List<Object?>?, Json.toDoubleOrNull),
      sized(j['weather_code'] as List<Object?>?, Json.toIntOrNull),
      sized(j['precipitation_probability'] as List<Object?>?, Json.toIntOrNull),
    );
  }
}

// `daily` 块：并行数组，每一天一项。
class DailyDto {
  const DailyDto(
    this.time,
    this.weatherCode,
    this.temperatureMax,
    this.temperatureMin,
    this.precipitationProbability,
  );

  /// 各小时 / 天的时间点（服务端时区）。
  final List<String> time;
  /// 各小时 / 天 WMO 天气码，缺失项为 null。
  final List<int?> weatherCode;
  /// 当天最高温（°C），缺失项为 null。
  final List<double?> temperatureMax;
  /// 当天最低温（°C），缺失项为 null。
  final List<double?> temperatureMin;
  /// 各小时 / 天降水概率（%），缺失项为 null。
  final List<int?> precipitationProbability;

  static DailyDto fromJson(Map<String, dynamic> j) {
    final times = (j['time'] as List<Object?>?)?.cast<String>() ?? const [];
    final n = times.length;
    List<T?> sized<T>(List<Object?>? raw, T? Function(Object?) f) => [
      for (var i = 0; i < n; i++)
        f(raw != null && i < raw.length ? raw[i] : null),
    ];

    return DailyDto(
      times,
      sized(j['weather_code'] as List<Object?>?, Json.toIntOrNull),
      sized(j['temperature_2m_max'] as List<Object?>?, Json.toDoubleOrNull),
      sized(j['temperature_2m_min'] as List<Object?>?, Json.toDoubleOrNull),
      sized(
        j['precipitation_probability_max'] as List<Object?>?,
        Json.toIntOrNull,
      ),
    );
  }
}
