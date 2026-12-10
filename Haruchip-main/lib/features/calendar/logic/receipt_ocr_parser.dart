/// OCR 결과는 정산 초안일 뿐이며 사용자 확인 없이 저장하지 않는다.
class ReceiptDraft {
  const ReceiptDraft(this.title, this.amount);
  final String title;
  final int amount;
}

List<ReceiptDraft> parseReceiptDrafts(String text) {
  final lines = text.split(RegExp(r'\r?\n')).map((s) => s.trim()).where((s) => s.isNotEmpty).toList();
  final label = RegExp(r'(총\s*결제\s*금액|결제\s*금액|승인\s*금액|이용\s*금액|합계|총액|total)', caseSensitive: false);
  final merchant = RegExp(r'^(?:가맹점명|상호명?|사용처|이용처)\s*[:：]?\s*(.+)$');
  final money = RegExp(r'(?:₩\s*)?([0-9]+(?:,[0-9]{3})*)\s*원');
  final digits = RegExp(r'^\s*(?:₩\s*)?([0-9]+(?:,[0-9]{3})*)\s*원?\s*$');
  final excluded = RegExp(r'취소|환불|승인번호|카드번호|할인|부가세|공급가|포인트');
  final drafts = <ReceiptDraft>[];
  var title = '';
  for (var i = 0; i < lines.length; i++) {
    final line = lines[i];
    if (excluded.hasMatch(line) || RegExp(r'[-−]\s*₩?\s*\d').hasMatch(line)) continue;
    final name = merchant.firstMatch(line)?.group(1)?.trim();
    if (name != null && name.isNotEmpty) title = name;
    final hasLabel = label.hasMatch(line);
    final tail = hasLabel ? line.substring(label.firstMatch(line)!.end).replaceFirst(RegExp(r'^\s*[:：]\s*'), '') : line;
    final match = money.firstMatch(tail) ?? (hasLabel ? digits.firstMatch(tail) ?? (i + 1 < lines.length ? digits.firstMatch(lines[i + 1]) : null) : null);
    final amount = int.tryParse(match?.group(1)?.replaceAll(',', '') ?? '');
    if (amount == null || amount <= 0 || amount > 1000000000) continue;
    final prefix = match != null && !hasLabel ? line.substring(0, match.start).trim() : '';
    final draft = ReceiptDraft(prefix.isNotEmpty ? prefix : title, amount);
    if (!drafts.any((d) => d.title == draft.title && d.amount == draft.amount)) drafts.add(draft);
  }
  return drafts;
}
