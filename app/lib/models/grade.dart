/// 판과 자켓에 쓰는 8단계 등급. 순서는 높은 등급 → 낮은 등급.
/// DB 의 public.grade enum 과 code 가 같아야 합니다.
enum Grade {
  m('M', 'Mint', '미개봉. 재생한 적 없음'),
  nm('NM', 'Near Mint', '새것과 구분이 어려움, 잡음 없음'),
  exPlus('EX+', 'Excellent Plus', '빛에 비춰야 보이는 아주 옅은 흔적'),
  ex('EX', 'Excellent', '옅은 생활 흠집, 잡음 거의 없음'),
  vgPlus('VG+', 'Very Good Plus', '눈에 띄는 흠집, 조용한 구간에서 약한 잡음'),
  vg('VG', 'Very Good', '재생 내내 들리는 잡음, 튀지는 않음'),
  g('G', 'Good', '잡음이 크지만 끝까지 재생됨'),
  p('P', 'Poor', '튐, 반복, 심한 휨');

  const Grade(this.code, this.englishName, this.description);

  final String code;
  final String englishName;
  final String description;

  static Grade fromCode(String code) =>
      Grade.values.firstWhere((g) => g.code == code, orElse: () => throw ArgumentError('알 수 없는 등급: $code'));

  /// 두 등급이 몇 단계 차이인지 (환불 사유 판단용)
  int stepsBetween(Grade other) => (index - other.index).abs();
}
