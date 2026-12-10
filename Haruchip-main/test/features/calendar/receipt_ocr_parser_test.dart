import 'package:flutter_test/flutter_test.dart';
import 'package:haruchip/features/calendar/logic/receipt_ocr_parser.dart';

void main() {
  test('receipt extracts labelled amount and merchant', () {
    final drafts = parseReceiptDrafts('가맹점명: 하루식당\n결제금액\n84,000원\n카드번호 1234');
    expect(drafts.single.title, '하루식당');
    expect(drafts.single.amount, 84000);
  });
  test('card list offers separate selectable amounts and ignores cancelled line', () {
    final drafts = parseReceiptDrafts('식당 84,000원\n카페 20,000원\n승인취소 30,000원\n2026.12.09');
    expect(drafts.map((d) => d.amount), [84000, 20000]);
  });
  test('unlabelled identifiers and dates do not become amounts', () {
    expect(parseReceiptDrafts('2026.12.09\n승인번호 123456\n카드번호 1234'), isEmpty);
  });
}
