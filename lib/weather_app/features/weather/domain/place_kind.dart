/// 地理编码命中项的分类，取自 GeoNames `feature_code`。
///
/// 用途：[rank] 给结果排序（让真正想搜的命中浮到同名村落之上）；
/// [label] 说明这一行是什么，用于区分同名命中。
enum PlaceKind {
  capital(0, '首都'),
  specialRegion(1, '特别行政区'),
  provinceSeat(2, '省会'),
  city(3, '地级市'),
  district(4, '区县'),
  village(5, '村镇'),
  area(6, '行政区域'),
  other(7, '');

  const PlaceKind(this.rank, this.label);

  /// 值越小，在结果列表里排得越靠前。
  final int rank;

  /// 展示用的类别名；挂上徽章只会添噪而不给信息的类别留空。
  final String label;

  bool get hasLabel => label.isNotEmpty;

  /// GeoNames feature code → 类别。
  ///
  /// 首字母是 feature class（`P` 居民点、`A` 行政区、其余为点状 / 建筑类）。
  /// `P`/`A` 之外降级为 [other] 而非丢弃：查机场天气仍是合理请求。
  static PlaceKind fromFeatureCode(String code) {
    switch (code) {
      case 'PPLC':
        return capital;
      case 'PPLA':
        return provinceSeat;
      case 'PPLA2':
        return city;
      case 'PPLA3':
      case 'PPLA4':
      case 'PPLA5':
      case 'PPLX':
        return district;
      case 'PPL':
      case 'PPLL':
      case 'PPLQ':
      case 'PPLR':
      case 'PPLS':
        return village;
    }
    if (code.startsWith('ADM') || code.startsWith('PCL')) return area;
    return other;
  }
}
