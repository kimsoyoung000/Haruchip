import 'dart:math';

/// 서버 `VARCHAR(64)` / `ClientDocs.ID_PATTERN` (`^[A-Za-z0-9._:-]{1,64}$`) 및
/// `PartnerRoomCodes` (`[A-Za-z0-9-]{1,32}`) 규약을 항상 만족하는
/// 32자 이하 순수 ASCII(소문자 영문·숫자·`-`) 랜덤 ID 생성기.
final Random _secureRandom = Random.secure();
const String _kAlphabet = '0123456789abcdefghijklmnopqrstuvwxyz';
int _sequence = 0;

/// [prefix] + base36 타임스탬프 + 시퀀스 + 암호학적 난수 조합으로
/// 전체 길이 32자 이하의 순수 ASCII ID를 생성한다.
String generateCompactId([String prefix = 'id']) {
  final cleanPrefix = prefix
      .toLowerCase()
      .replaceAll(RegExp(r'[^a-z0-9-]'), '')
      .replaceAll(RegExp(r'-+'), '-')
      .replaceAll(RegExp(r'^-|-$'), '');
  final safePrefix = cleanPrefix.isEmpty
      ? 'id'
      : (cleanPrefix.length > 10 ? cleanPrefix.substring(0, 10) : cleanPrefix);

  final ts = DateTime.now().microsecondsSinceEpoch.toRadixString(36);
  _sequence = (_sequence + 1) % 1296; // 36^2
  final seq = _sequence.toRadixString(36).padLeft(2, '0');

  // 전체 길이가 최대 32자를 넘지 않도록 난수 길이 조절 (최소 6자 확보)
  final baseLen = safePrefix.length + 1 + ts.length + seq.length;
  final randLen = (32 - baseLen).clamp(6, 10);
  final buf = StringBuffer()
    ..write(safePrefix)
    ..write('-')
    ..write(ts)
    ..write(seq);
  for (var i = 0; i < randLen; i++) {
    buf.write(_kAlphabet[_secureRandom.nextInt(_kAlphabet.length)]);
  }
  final result = buf.toString();
  return result.length <= 32 ? result : result.substring(0, 32);
}

/// 짧은 랜덤 ASCII suffix (예: 8자).
String generateCompactSuffix([int length = 8]) {
  final buf = StringBuffer();
  for (var i = 0; i < length; i++) {
    buf.write(_kAlphabet[_secureRandom.nextInt(_kAlphabet.length)]);
  }
  return buf.toString();
}

/// 기존 긴/특수문자 포함 ID를 `PartnerRoomCodes`가 허용하는
/// `[A-Za-z0-9-]{1,32}` 토큰으로 결정적 축약한다.
String toCompactAsciiToken(String raw, {int maxLength = 24}) {
  final clean = raw.replaceAll(RegExp(r'[^A-Za-z0-9-]'), '');
  if (clean.isNotEmpty && clean.length <= maxLength && clean == raw) {
    return clean;
  }
  // FNV-1a 64-bit(대신 32-bit 2회) 결정적 해시로 충돌 최소화 + 32자 이하 보장
  var h1 = 0x811c9dc5;
  var h2 = 0x9e3779b9;
  for (final unit in raw.codeUnits) {
    h1 ^= unit;
    h1 = (h1 * 0x01000193) & 0xFFFFFFFF;
    h2 ^= (unit + 31);
    h2 = (h2 * 0x01000193) & 0xFFFFFFFF;
  }
  final hash =
      '${h1.toRadixString(36).padLeft(7, '0')}${h2.toRadixString(36).padLeft(7, '0')}';
  final headMax = (maxLength - hash.length - 1).clamp(0, 12);
  final head = clean.length > headMax ? clean.substring(0, headMax) : clean;
  final token = head.isEmpty ? 't$hash' : '$head-$hash';
  return token.length <= maxLength ? token : token.substring(0, maxLength);
}
