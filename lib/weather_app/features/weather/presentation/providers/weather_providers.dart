import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/weather_models.dart';
import 'di_providers.dart';
import 'selected_place_provider.dart';

/// 选中的地点一变，就自动重建（重新拉取）。
///
/// 有意可空：`null` 是「还没选地点」这个空状态，不是失败 —— 编码进类型后，
/// `error` 分支只留给真正的错误。
///
/// 重试：`ref.invalidate(weatherControllerProvider)`。
class WeatherController extends AsyncNotifier<WeatherReport?> {
  @override
  Future<WeatherReport?> build() async {
    final place = ref.watch(selectedPlaceProvider);
    // 空闲：还没有选中地点。这不是错误 —— UI 针对这种情况显示落地占位。
    if (place == null) return null;

    final repo = ref.watch(weatherRepositoryProvider);
    // repository 的约定是只抛出 AppException 的子类。
    return repo.fetchWeather(place);
  }

  /// 手动下拉 / 按钮刷新。走 invalidate 是为了在重新加载期间保留上一份数据
  /// （底层即 AsyncValue.copyWithPrevious）。
  void refresh() => ref.invalidateSelf();
}

final weatherControllerProvider =
    AsyncNotifierProvider<WeatherController, WeatherReport?>(
  WeatherController.new,
);
