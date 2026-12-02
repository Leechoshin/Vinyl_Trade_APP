/// 판 등급 8단계 (높은 등급 → 낮은 등급). DB 의 public.grade 와 code 가 같아야 합니다.
enum Grade {
  m('M', '미개봉. 재생한 적 없음'),
  nm('NM', '새것과 구분이 어려움, 잡음 없음'),
  exPlus('EX+', '빛에 비춰야 보이는 아주 옅은 흔적'),
  ex('EX', '옅은 생활 흠집, 잡음 거의 없음'),
  vgPlus('VG+', '눈에 띄는 흠집, 조용한 구간에서 약한 잡음'),
  vg('VG', '재생 내내 들리는 잡음, 튀지는 않음'),
  g('G', '잡음이 크지만 끝까지 재생됨'),
  p('P', '튐, 반복, 심한 휨');

  const Grade(this.code, this.description);

  final String code;
  final String description;

  static Grade fromCode(String code) => Grade.values.firstWhere((g) => g.code == code);
}

/// 거래가를 어디서 샀는지 (DB price_reports.source 와 같아야 함)
const tradeSources = {
  'bunjang': '번개장터',
  'daangn': '당근',
  'joongna': '중고나라',
  'offline': '오프라인 매장',
  'discogs': 'Discogs',
  'ebay': 'eBay',
  'other': '기타',
};
