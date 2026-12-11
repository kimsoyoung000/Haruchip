/// 정산 송금 연결 — 토스 / 카카오페이 앱을 "여는" 링크만 만든다.
///
/// 하루칩은 돈을 직접 다루지 않는다(CLAUDE.md §7-6). 링크를 열어도 송금 완료로 처리하지 않으며,
/// 사용자가 각 앱에서 받는 분·금액을 확인하고 직접 보낸다. 별도 API 키·제휴가 필요 없는 방식만 쓴다.
library;

/// 카카오페이 송금코드 링크 형식 — 백엔드 `RoomDtos.KAKAOPAY_LINK` 와 같다.
/// 임의 URL 을 앱이 열지 않도록 이 형식만 허용한다(§9 SSRF/오픈 리다이렉트 방지).
final RegExp kakaoPayLinkPattern = RegExp(r'^https://qr\.kakaopay\.com/[A-Za-z0-9]{1,64}$');

/// 계좌번호 형식 — 백엔드 검증과 같다 (숫자·하이픈 6~30자).
final RegExp accountNumberPattern = RegExp(r'^[0-9-]{6,30}$');

bool isValidKakaoPayLink(String? link) =>
    link != null && kakaoPayLinkPattern.hasMatch(link.trim());

/// 토스 송금 화면을 받는 계좌·금액이 채워진 상태로 연다.
/// 형식: `supertoss://send?amount=..&bank=..&accountNo=..`
/// (토스 공식 공개 문서는 없고 토스 송금 QR 이 쓰는 형식이다 — 기기에서 동작 확인 필요)
Uri? buildTossTransferUri({
  required String? bankName,
  required String? accountNumber,
  required int amount,
}) {
  final bank = bankName?.trim() ?? '';
  final account = (accountNumber ?? '').replaceAll(RegExp(r'[^0-9]'), '');
  if (bank.isEmpty || account.length < 6 || amount <= 0) return null;
  return Uri(
    scheme: 'supertoss',
    host: 'send',
    queryParameters: {
      'amount': '$amount',
      'bank': bank,
      'accountNo': account,
    },
  );
}

/// 카카오페이 송금코드 링크를 연다. 금액은 링크에 넣을 수 없어 화면에서 안내·복사한다.
Uri? buildKakaoPayUri(String? kakaoPayLink) =>
    isValidKakaoPayLink(kakaoPayLink) ? Uri.parse(kakaoPayLink!.trim()) : null;

/// 송금 받을 정보 입력 검증. 문제가 없으면 null, 있으면 사용자에게 보여줄 문구.
String? validatePayoutInput({
  required String bankName,
  required String accountNumber,
  required String accountHolder,
  required String kakaoPayLink,
}) {
  final filled = [bankName, accountNumber, accountHolder].where((v) => v.trim().isNotEmpty).length;
  if (filled != 0 && filled != 3) return '은행·계좌번호·예금주를 모두 입력하거나 모두 비워 주세요.';
  if (filled == 3 && !accountNumberPattern.hasMatch(accountNumber.trim())) {
    return '계좌번호는 숫자와 - 만 6~30자로 입력해 주세요.';
  }
  if (bankName.trim().length > 20 || accountHolder.trim().length > 20) {
    return '은행명·예금주는 20자 이내로 입력해 주세요.';
  }
  if (kakaoPayLink.trim().isNotEmpty && !isValidKakaoPayLink(kakaoPayLink)) {
    return '카카오페이 송금코드 링크는 https://qr.kakaopay.com/… 형식이어야 해요.';
  }
  return null;
}
