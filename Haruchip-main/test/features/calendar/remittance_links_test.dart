import 'package:flutter_test/flutter_test.dart';
import 'package:haruchip/features/calendar/logic/remittance_links.dart';
import 'package:haruchip/features/calendar/models/schedule_room.dart';

void main() {
  group('토스 송금 링크', () {
    test('은행·계좌(숫자만)·금액이 채워진 supertoss://send 링크를 만든다', () {
      final uri = buildTossTransferUri(bankName: ' 토스뱅크 ', accountNumber: '1000-1234-5678', amount: 12500)!;
      expect(uri.scheme, 'supertoss');
      expect(uri.host, 'send');
      expect(uri.queryParameters, {'amount': '12500', 'bank': '토스뱅크', 'accountNo': '100012345678'});
    });

    test('계좌가 없거나 금액이 0 이하면 링크를 만들지 않는다', () {
      expect(buildTossTransferUri(bankName: null, accountNumber: '123456789', amount: 1000), isNull);
      expect(buildTossTransferUri(bankName: '국민', accountNumber: '', amount: 1000), isNull);
      expect(buildTossTransferUri(bankName: '국민', accountNumber: '123456789', amount: 0), isNull);
    });
  });

  group('카카오페이 송금코드 링크', () {
    test('qr.kakaopay.com https 링크만 허용한다', () {
      expect(buildKakaoPayUri('https://qr.kakaopay.com/Ej8abc123').toString(), 'https://qr.kakaopay.com/Ej8abc123');
      expect(buildKakaoPayUri('http://qr.kakaopay.com/abc'), isNull);
      expect(buildKakaoPayUri('https://evil.example.com/qr.kakaopay.com/abc'), isNull);
      expect(buildKakaoPayUri('https://qr.kakaopay.com.evil.com/abc'), isNull);
      expect(buildKakaoPayUri('javascript:alert(1)'), isNull);
      expect(buildKakaoPayUri(null), isNull);
    });
  });

  group('송금 받을 정보 입력 검증', () {
    test('계좌 3칸은 모두 채우거나 모두 비워야 한다', () {
      expect(validatePayoutInput(bankName: '', accountNumber: '', accountHolder: '', kakaoPayLink: ''), isNull);
      expect(validatePayoutInput(bankName: '국민', accountNumber: '123-456-789', accountHolder: '소은', kakaoPayLink: ''), isNull);
      expect(validatePayoutInput(bankName: '국민', accountNumber: '123456789', accountHolder: '', kakaoPayLink: ''), isNotNull);
    });

    test('잘못된 계좌번호·카카오페이 링크는 거부한다', () {
      expect(validatePayoutInput(bankName: '국민', accountNumber: '12a456', accountHolder: '소은', kakaoPayLink: ''), isNotNull);
      expect(validatePayoutInput(bankName: '', accountNumber: '', accountHolder: '', kakaoPayLink: 'https://toss.im/x'), isNotNull);
      expect(validatePayoutInput(bankName: '', accountNumber: '', accountHolder: '', kakaoPayLink: 'https://qr.kakaopay.com/abc'), isNull);
    });
  });

  group('RoomMember payout', () {
    test('서버 응답의 payout(카카오페이 링크 포함)을 읽고 copyWith 에서 유지한다', () {
      final m = RoomMember.fromJson({
        'uid': 'u1',
        'name': '소은',
        'payout': {
          'bankName': '토스뱅크',
          'accountNumber': '1000-1234',
          'accountHolder': '소은',
          'kakaoPayLink': 'https://qr.kakaopay.com/abc',
        },
      });
      expect(m.payoutKakaoPayLink, 'https://qr.kakaopay.com/abc');
      final renamed = m.copyWith(name: '새이름');
      expect(renamed.payoutBankName, '토스뱅크');
      expect(renamed.payoutKakaoPayLink, 'https://qr.kakaopay.com/abc');
      final cleared = m.copyWith(clearPayout: true);
      expect(cleared.payoutAccountNumber, isNull);
      expect(cleared.payoutKakaoPayLink, isNull);
    });
  });
}
