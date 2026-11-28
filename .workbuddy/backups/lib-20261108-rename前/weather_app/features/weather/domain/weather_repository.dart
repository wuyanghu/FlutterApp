import '../../../core/cancel_signal.dart';
import '../../../core/errors/app_exception.dart';
import 'place.dart';
import 'weather_models.dart';

/// 天气数据的契约 —— 接口由 domain 拥有，data 层负责实现。
/// UI / 状态代码只依赖这个抽象。
///
/// 两个方法同属「查天气」这一件事（搜索只是拿坐标的手段），现在没有任何
/// 调用方只要其中一个，所以合成一个接口。
abstract interface class WeatherRepository {
  /// 地点模糊搜索（geocoding）。最多返回 [limit] 条；空列表是「无匹配」，
  /// 属正常结果不是错误。
  ///
  /// [cancel] 触发后在途请求被中止，future 以 [CancelledException] 失败，
  /// 而不是把过期结果交回去。
  ///
  /// 传输失败时抛 [AppException] 的子类。
  Future<List<Place>> searchPlaces(
    String query, {
    int limit,
    CancelSignal? cancel,
  });

  /// [place] 的完整报告：当前天气 + 未来 24 小时逐时 + 7 天逐日预报。
  ///
  /// 传输失败时抛 [AppException] 的子类。
  Future<WeatherReport> fetchWeather(Place place);
}
