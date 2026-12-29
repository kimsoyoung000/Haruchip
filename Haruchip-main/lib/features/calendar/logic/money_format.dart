/// 원화 표시 — 세 자리마다 쉼표 (예: 94000 → "94,000원").
String formatWon(int amount) {
  final digits = amount.abs().toString().replaceAll(RegExp(r'\B(?=(\d{3})+(?!\d))'), ',');
  return '${amount < 0 ? '-' : ''}$digits원';
}
