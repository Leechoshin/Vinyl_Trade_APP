/// 서버(bid_increment 함수)와 같은 규칙. 화면에 "최소 얼마부터"를 보여주는 용도이고,
/// 실제 판단은 서버가 합니다.
int bidIncrement(int price) {
  if (price < 10000) return 500;
  if (price < 50000) return 1000;
  if (price < 100000) return 2000;
  if (price < 500000) return 5000;
  return 10000;
}

int minNextBid({required int startPrice, required int currentPrice, required int bidCount}) =>
    bidCount == 0 ? startPrice : currentPrice + bidIncrement(currentPrice);

/// 현재가의 3배를 넘는 입찰은 한 번 더 확인
bool needsExtraConfirm({required int amount, required int currentPrice}) => amount > currentPrice * 3;
