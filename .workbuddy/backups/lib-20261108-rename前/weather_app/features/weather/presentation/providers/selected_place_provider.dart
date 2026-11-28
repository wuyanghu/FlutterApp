import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/place.dart';

/// 当前选中的地点；用户点中搜索结果之前都是 `null`。
///
/// 两套状态机之间唯一的中转：搜索侧写入，天气侧 `ref.watch`。
/// 现在只有天气一个消费方，所以跟着天气住。
final selectedPlaceProvider = StateProvider<Place?>((ref) => null);
