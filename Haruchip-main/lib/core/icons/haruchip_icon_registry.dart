import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// 하루칩 오픈소스 벡터 아이콘 스타일 구분
enum HaruChipIconStyle {
  /// 파스텔 면 채움 형태의 플랫 벡터 SVG (`assets/icons/simple/`)
  simple,

  /// 세련된 2px 두께의 미니멀 라인 벡터 SVG (`assets/icons/line/`)
  line,
}

/// 아이콘 피커 및 레지스트리에서 사용하는 안전한 아이콘 메타데이터 항목
@immutable
class HaruChipIconItem {
  const HaruChipIconItem({
    required this.key,
    required this.slug,
    required this.labelKo,
    required this.group,
    required this.style,
    required this.assetPath,
  });

  /// DB 및 로컬 저장소에 저장되는 안전한 화이트리스트 식별자 (예: `simple_heart`, `line_cake`)
  final String key;

  /// 아이콘 기본 슬러그 (예: `heart`, `cake`)
  final String slug;

  /// 접근성 및 검색/툴팁용 한국어 명칭
  final String labelKo;

  /// 피커 그룹명 (`하트/기호`, `기념일/음식`, `동물/자연`, `목표/시험`)
  final String group;

  /// 아이콘 스타일 (simple / line)
  final HaruChipIconStyle style;

  /// 번들 내부 SVG 에셋 경로
  final String assetPath;
}

/// 보안 강화형 하루칩 아이콘 레지스트리
///
/// - 원격 URL 다운로드를 금지하고 앱 바이너리 내부 번들 에셋만 사용한다.
/// - DB 문자열이나 외부 입력을 직접 파일 경로로 해석하지 않고,
///   정규식(`^[a-z0-9_]+$`) 및 사전 정의된 화이트리스트 맵([_safeIconMap])을
///   통과한 키만 에셋 경로로 변환하여 Path Traversal(`../` 등)을 원천 차단한다.
class HaruChipIconRegistry {
  HaruChipIconRegistry._();

  static const String assetPrefix = 'asset:';
  static const String filePrefix = 'file:';
  static const String defaultIconKey = 'simple_default_chip';
  static const String defaultFallbackAsset = 'assets/icons/simple/default_chip.svg';

  static final RegExp _validKeyPattern = RegExp(r'^[a-z0-9_]+$');

  /// 피커 [아이콘] 탭에서 노출되는 4대 카테고리 그룹 순서
  static const List<String> groups = <String>[
    '하트/기호',
    '기념일/음식',
    '동물/자연',
    '목표/시험',
  ];

  /// 화이트리스트 기반 안전 에셋 매핑 테이블 (원본 Simple 56종 + Line 56종 + Fallback 2종)
  static const Map<String, String> _safeIconMap = <String, String>{
    // 안전 Fallback
    'simple_default_chip': 'assets/icons/simple/default_chip.svg',
    'line_default_chip': 'assets/icons/line/default_chip.svg',

    // 1. 하트/기호 (10종 × Simple/Line)
    'simple_heart': 'assets/icons/simple/heart.svg',
    'line_heart': 'assets/icons/line/heart.svg',
    'simple_star': 'assets/icons/simple/star.svg',
    'line_star': 'assets/icons/line/star.svg',
    'simple_sparkle': 'assets/icons/simple/sparkle.svg',
    'line_sparkle': 'assets/icons/line/sparkle.svg',
    'simple_ring': 'assets/icons/simple/ring.svg',
    'line_ring': 'assets/icons/line/ring.svg',
    'simple_ribbon': 'assets/icons/simple/ribbon.svg',
    'line_ribbon': 'assets/icons/line/ribbon.svg',
    'simple_letter': 'assets/icons/simple/letter.svg',
    'line_letter': 'assets/icons/line/letter.svg',
    'simple_smile': 'assets/icons/simple/smile.svg',
    'line_smile': 'assets/icons/line/smile.svg',
    'simple_crown': 'assets/icons/simple/crown.svg',
    'line_crown': 'assets/icons/line/crown.svg',
    'simple_infinity': 'assets/icons/simple/infinity.svg',
    'line_infinity': 'assets/icons/line/infinity.svg',
    'simple_music': 'assets/icons/simple/music.svg',
    'line_music': 'assets/icons/line/music.svg',

    // 2. 기념일/음식 (10종 × Simple/Line)
    'simple_cake': 'assets/icons/simple/cake.svg',
    'line_cake': 'assets/icons/line/cake.svg',
    'simple_gift': 'assets/icons/simple/gift.svg',
    'line_gift': 'assets/icons/line/gift.svg',
    'simple_party': 'assets/icons/simple/party.svg',
    'line_party': 'assets/icons/line/party.svg',
    'simple_balloon': 'assets/icons/simple/balloon.svg',
    'line_balloon': 'assets/icons/line/balloon.svg',
    'simple_coffee': 'assets/icons/simple/coffee.svg',
    'line_coffee': 'assets/icons/line/coffee.svg',
    'simple_baby_bottle': 'assets/icons/simple/baby_bottle.svg',
    'line_baby_bottle': 'assets/icons/line/baby_bottle.svg',
    'simple_beer': 'assets/icons/simple/beer.svg',
    'line_beer': 'assets/icons/line/beer.svg',
    'simple_pizza': 'assets/icons/simple/pizza.svg',
    'line_pizza': 'assets/icons/line/pizza.svg',
    'simple_strawberry': 'assets/icons/simple/strawberry.svg',
    'line_strawberry': 'assets/icons/line/strawberry.svg',
    'simple_wine': 'assets/icons/simple/wine.svg',
    'line_wine': 'assets/icons/line/wine.svg',

    // 3. 동물/자연 (26종 × Simple/Line)
    'simple_paw': 'assets/icons/simple/paw.svg',
    'line_paw': 'assets/icons/line/paw.svg',
    'simple_dog': 'assets/icons/simple/dog.svg',
    'line_dog': 'assets/icons/line/dog.svg',
    'simple_cat': 'assets/icons/simple/cat.svg',
    'line_cat': 'assets/icons/line/cat.svg',
    'simple_bear': 'assets/icons/simple/bear.svg',
    'line_bear': 'assets/icons/line/bear.svg',
    'simple_chick': 'assets/icons/simple/chick.svg',
    'line_chick': 'assets/icons/line/chick.svg',
    'simple_panda': 'assets/icons/simple/panda.svg',
    'line_panda': 'assets/icons/line/panda.svg',
    'simple_fox': 'assets/icons/simple/fox.svg',
    'line_fox': 'assets/icons/line/fox.svg',
    'simple_tiger': 'assets/icons/simple/tiger.svg',
    'line_tiger': 'assets/icons/line/tiger.svg',
    'simple_hamster': 'assets/icons/simple/hamster.svg',
    'line_hamster': 'assets/icons/line/hamster.svg',
    'simple_squirrel': 'assets/icons/simple/squirrel.svg',
    'line_squirrel': 'assets/icons/line/squirrel.svg',
    'simple_frog': 'assets/icons/simple/frog.svg',
    'line_frog': 'assets/icons/line/frog.svg',
    'simple_pig': 'assets/icons/simple/pig.svg',
    'line_pig': 'assets/icons/line/pig.svg',
    'simple_monkey': 'assets/icons/simple/monkey.svg',
    'line_monkey': 'assets/icons/line/monkey.svg',
    'simple_deer': 'assets/icons/simple/deer.svg',
    'line_deer': 'assets/icons/line/deer.svg',
    'simple_penguin': 'assets/icons/simple/penguin.svg',
    'line_penguin': 'assets/icons/line/penguin.svg',
    'simple_koala': 'assets/icons/simple/koala.svg',
    'line_koala': 'assets/icons/line/koala.svg',
    'simple_dolphin': 'assets/icons/simple/dolphin.svg',
    'line_dolphin': 'assets/icons/line/dolphin.svg',
    'simple_duck': 'assets/icons/simple/duck.svg',
    'line_duck': 'assets/icons/line/duck.svg',
    'simple_rabbit': 'assets/icons/simple/rabbit.svg',
    'line_rabbit': 'assets/icons/line/rabbit.svg',
    'simple_lion': 'assets/icons/simple/lion.svg',
    'line_lion': 'assets/icons/line/lion.svg',
    'simple_owl': 'assets/icons/simple/owl.svg',
    'line_owl': 'assets/icons/line/owl.svg',
    'simple_flower': 'assets/icons/simple/flower.svg',
    'line_flower': 'assets/icons/line/flower.svg',
    'simple_clover': 'assets/icons/simple/clover.svg',
    'line_clover': 'assets/icons/line/clover.svg',
    'simple_sprout': 'assets/icons/simple/sprout.svg',
    'line_sprout': 'assets/icons/line/sprout.svg',
    'simple_sun': 'assets/icons/simple/sun.svg',
    'line_sun': 'assets/icons/line/sun.svg',
    'simple_moon': 'assets/icons/simple/moon.svg',
    'line_moon': 'assets/icons/line/moon.svg',

    // 4. 목표/시험 (10종 × Simple/Line)
    'simple_book': 'assets/icons/simple/book.svg',
    'line_book': 'assets/icons/line/book.svg',
    'simple_pencil': 'assets/icons/simple/pencil.svg',
    'line_pencil': 'assets/icons/line/pencil.svg',
    'simple_graduation': 'assets/icons/simple/graduation.svg',
    'line_graduation': 'assets/icons/line/graduation.svg',
    'simple_target': 'assets/icons/simple/target.svg',
    'line_target': 'assets/icons/line/target.svg',
    'simple_calendar': 'assets/icons/simple/calendar.svg',
    'line_calendar': 'assets/icons/line/calendar.svg',
    'simple_airplane': 'assets/icons/simple/airplane.svg',
    'line_airplane': 'assets/icons/line/airplane.svg',
    'simple_suitcase': 'assets/icons/simple/suitcase.svg',
    'line_suitcase': 'assets/icons/line/suitcase.svg',
    'simple_laptop': 'assets/icons/simple/laptop.svg',
    'line_laptop': 'assets/icons/line/laptop.svg',
    'simple_palette': 'assets/icons/simple/palette.svg',
    'line_palette': 'assets/icons/line/palette.svg',
    'simple_medal': 'assets/icons/simple/medal.svg',
    'line_medal': 'assets/icons/line/medal.svg',
  };

  /// 그룹별 아이콘 메타데이터 시드 (원본 56종)
  static const List<({String slug, String labelKo, String group})> _catalogSeed = [
    // 하트/기호
    (slug: 'heart', labelKo: '하트', group: '하트/기호'),
    (slug: 'star', labelKo: '별', group: '하트/기호'),
    (slug: 'sparkle', labelKo: '반짝이', group: '하트/기호'),
    (slug: 'ring', labelKo: '반지', group: '하트/기호'),
    (slug: 'ribbon', labelKo: '리본', group: '하트/기호'),
    (slug: 'letter', labelKo: '편지', group: '하트/기호'),
    (slug: 'smile', labelKo: '스마일', group: '하트/기호'),
    (slug: 'crown', labelKo: '왕관', group: '하트/기호'),
    (slug: 'infinity', labelKo: '무한대', group: '하트/기호'),
    (slug: 'music', labelKo: '음악', group: '하트/기호'),

    // 기념일/음식
    (slug: 'cake', labelKo: '케이크', group: '기념일/음식'),
    (slug: 'gift', labelKo: '선물', group: '기념일/음식'),
    (slug: 'party', labelKo: '파티', group: '기념일/음식'),
    (slug: 'balloon', labelKo: '풍선', group: '기념일/음식'),
    (slug: 'coffee', labelKo: '커피', group: '기념일/음식'),
    (slug: 'baby_bottle', labelKo: '젖병', group: '기념일/음식'),
    (slug: 'beer', labelKo: '모임', group: '기념일/음식'),
    (slug: 'pizza', labelKo: '피자', group: '기념일/음식'),
    (slug: 'strawberry', labelKo: '딸기', group: '기념일/음식'),
    (slug: 'wine', labelKo: '와인', group: '기념일/음식'),

    // 동물/자연
    (slug: 'paw', labelKo: '발바닥', group: '동물/자연'),
    (slug: 'dog', labelKo: '강아지', group: '동물/자연'),
    (slug: 'cat', labelKo: '고양이', group: '동물/자연'),
    (slug: 'bear', labelKo: '곰돌이', group: '동물/자연'),
    (slug: 'chick', labelKo: '병아리', group: '동물/자연'),
    (slug: 'panda', labelKo: '판다', group: '동물/자연'),
    (slug: 'fox', labelKo: '여우', group: '동물/자연'),
    (slug: 'tiger', labelKo: '호랑이', group: '동물/자연'),
    (slug: 'hamster', labelKo: '햄스터', group: '동물/자연'),
    (slug: 'squirrel', labelKo: '다람쥐', group: '동물/자연'),
    (slug: 'frog', labelKo: '개구리', group: '동물/자연'),
    (slug: 'pig', labelKo: '돼지', group: '동물/자연'),
    (slug: 'monkey', labelKo: '원숭이', group: '동물/자연'),
    (slug: 'deer', labelKo: '사슴', group: '동물/자연'),
    (slug: 'penguin', labelKo: '펭귄', group: '동물/자연'),
    (slug: 'koala', labelKo: '코알라', group: '동물/자연'),
    (slug: 'dolphin', labelKo: '돌고래', group: '동물/자연'),
    (slug: 'duck', labelKo: '오리', group: '동물/자연'),
    (slug: 'rabbit', labelKo: '토끼', group: '동물/자연'),
    (slug: 'lion', labelKo: '사자', group: '동물/자연'),
    (slug: 'owl', labelKo: '부엉이', group: '동물/자연'),
    (slug: 'flower', labelKo: '꽃', group: '동물/자연'),
    (slug: 'clover', labelKo: '클로버', group: '동물/자연'),
    (slug: 'sprout', labelKo: '새싹', group: '동물/자연'),
    (slug: 'sun', labelKo: '태양', group: '동물/자연'),
    (slug: 'moon', labelKo: '달', group: '동물/자연'),

    // 목표/시험
    (slug: 'book', labelKo: '책', group: '목표/시험'),
    (slug: 'pencil', labelKo: '연필', group: '목표/시험'),
    (slug: 'graduation', labelKo: '학사모', group: '목표/시험'),
    (slug: 'target', labelKo: '목표', group: '목표/시험'),
    (slug: 'calendar', labelKo: '달력', group: '목표/시험'),
    (slug: 'airplane', labelKo: '비행기', group: '목표/시험'),
    (slug: 'suitcase', labelKo: '캐리어', group: '목표/시험'),
    (slug: 'laptop', labelKo: '노트북', group: '목표/시험'),
    (slug: 'palette', labelKo: '팔레트', group: '목표/시험'),
    (slug: 'medal', labelKo: '메달', group: '목표/시험'),
  ];

  /// 기본 카테고리별 원본 심플 파스텔 대표 아이콘 매핑 (100% 실존 번들 에셋)
  static String defaultIconForCategoryKey(String categoryKey) {
    return switch (categoryKey) {
      'couple' => 'simple_heart',
      'fandom' => 'simple_star',
      'baby' => 'simple_baby_bottle',
      'military' => 'simple_bear',
      'exam' => 'simple_book',
      'wedding' => 'simple_ring',
      'birthday' => 'simple_cake',
      'pet' => 'simple_paw',
      'plan' => 'simple_calendar',
      'goal' => 'simple_target',
      'routine' => 'simple_sprout',
      'hobby' => 'simple_palette',
      'travel' => 'simple_airplane',
      'custom' => 'simple_sparkle',
      _ => defaultIconKey,
    };
  }

  static const Set<String> _legacyDefaultEmojis = <String>{
    '❤️',
    '⭐',
    '👶',
    '🎖️',
    '📚',
    '💍',
    '🎂',
    '🐾',
    '📅',
    '🎯',
    '⏱️',
    '🎨',
    '✈️',
    '✨',
  };

  /// 기존 저장된 구형 이모지 또는 제거된 임시 아이콘 키를 실존 원본 심플 파스텔 키로 안전하게 매핑한다.
  /// (사용자가 직접 지정한 사진·유효한 커스텀 에셋 키는 그대로 보존)
  static String upgradeLegacyCategoryIcon(String categoryKey, String rawIcon) {
    final trimmed = rawIcon.trim();
    if (trimmed.isEmpty || _legacyDefaultEmojis.contains(trimmed)) {
      return defaultIconForCategoryKey(categoryKey);
    }
    if ((trimmed.startsWith('simple_') || trimmed.startsWith('line_')) &&
        !isSafeRegistryKey(trimmed)) {
      return defaultIconForCategoryKey(categoryKey);
    }
    return rawIcon;
  }

  /// 선택적 `asset:` 접두사를 제거하고 정규화된 키를 반환한다.
  static String normalizeKey(String rawKey) {
    final trimmed = rawKey.trim();
    if (trimmed.startsWith(assetPrefix)) {
      return trimmed.substring(assetPrefix.length).trim();
    }
    return trimmed;
  }

  /// 화이트리스트 및 정규식 검증을 모두 통과한 안전한 아이콘 키인지 확인한다.
  static bool isSafeRegistryKey(String rawKey) {
    final normalized = normalizeKey(rawKey);
    if (normalized.isEmpty || !_validKeyPattern.hasMatch(normalized)) {
      return false;
    }
    return _safeIconMap.containsKey(normalized);
  }

  /// 경로 조작(`../`, `/`, `\`) 또는 미등록 에셋 키 접근 시도인지 판별한다.
  ///
  /// 이 조건에 해당하지만 [isSafeRegistryKey]를 통과하지 못한 입력은
  /// 이모지 텍스트로 노출하지 않고 안전 Fallback([defaultFallbackAsset])으로 차단한다.
  static bool isAssetKeyAttempt(String rawKey) {
    final trimmed = rawKey.trim();
    if (trimmed.isEmpty) return false;
    if (trimmed.startsWith(assetPrefix) ||
        trimmed.startsWith('simple_') ||
        trimmed.startsWith('line_') ||
        trimmed.startsWith('assets/')) {
      return true;
    }
    if (trimmed.contains('..') ||
        trimmed.contains('/') ||
        trimmed.contains(r'\') ||
        trimmed.contains('\x00')) {
      return true;
    }
    return false;
  }

  /// 화이트리스트 기반 안전 에셋 경로 조회.
  ///
  /// 등록되지 않았거나 정규식을 통과하지 못한 키는 무조건 [defaultFallbackAsset]을 반환한다.
  static String getAssetPath(String key) {
    final normalized = normalizeKey(key);
    if (!_validKeyPattern.hasMatch(normalized) || !_safeIconMap.containsKey(normalized)) {
      return defaultFallbackAsset;
    }
    return _safeIconMap[normalized]!;
  }

  /// 등록된 전체 안전 키 목록 (테스트 및 검증용)
  static Set<String> get registeredKeys => Set<String>.unmodifiable(_safeIconMap.keys);

  /// 특정 스타일 및 그룹에 속한 아이콘 항목 목록 반환
  static List<HaruChipIconItem> iconsByGroup(
    String group, {
    HaruChipIconStyle style = HaruChipIconStyle.simple,
  }) {
    final prefix = style == HaruChipIconStyle.simple ? 'simple_' : 'line_';
    return _catalogSeed
        .where((e) => e.group == group)
        .map((e) {
          final key = '$prefix${e.slug}';
          return HaruChipIconItem(
            key: key,
            slug: e.slug,
            labelKo: e.labelKo,
            group: e.group,
            style: style,
            assetPath: getAssetPath(key),
          );
        })
        .toList(growable: false);
  }

  /// 피커용 전체 그룹 맵 반환 (`group -> List<HaruChipIconItem>`)
  static Map<String, List<HaruChipIconItem>> groupedCatalog({
    HaruChipIconStyle style = HaruChipIconStyle.simple,
  }) {
    return <String, List<HaruChipIconItem>>{
      for (final group in groups) group: iconsByGroup(group, style: style),
    };
  }

  /// 빠른 선택 프리셋 목록 (모달 내 컴팩트 미리보기용)
  static const List<String> quickPresetKeys = <String>[
    'simple_heart',
    'simple_star',
    'simple_cake',
    'simple_gift',
    'simple_ring',
    'simple_airplane',
    'simple_book',
    'simple_paw',
    'simple_coffee',
    'simple_baby_bottle',
    'simple_beer',
    'simple_palette',
  ];

  /// 모임/프로필 빠른 선택 프리셋 목록
  static const List<String> profileQuickPresetKeys = <String>[
    'simple_chick',
    'simple_dog',
    'simple_cat',
    'simple_bear',
    'simple_paw',
    'simple_smile',
    'simple_star',
    'simple_heart',
    'simple_flower',
    'simple_clover',
    'simple_coffee',
    'simple_crown',
  ];

  /// 모임 대표 아이콘 빠른 선택 프리셋 목록
  static const List<String> groupQuickPresetKeys = <String>[
    'simple_beer',
    'simple_coffee',
    'simple_pizza',
    'simple_wine',
    'simple_party',
    'simple_music',
    'simple_airplane',
    'simple_book',
    'simple_star',
    'simple_heart',
    'simple_clover',
    'simple_crown',
  ];

  /// 키가 사진 소스(`file:`, `data:image`, `http(s)://`, `/api/files/`)인지 판별한다.
  static bool isPhotoSource(String rawKey) {
    final trimmed = rawKey.trim();
    if (trimmed.isEmpty) return false;
    return trimmed.startsWith(filePrefix) ||
        trimmed.startsWith('data:image/') ||
        trimmed.startsWith('http://') ||
        trimmed.startsWith('https://') ||
        trimmed.startsWith('/api/files/');
  }

  /// 서버 DB `VARCHAR(64)` `icon`/`avatar_icon` 컬럼에 안전하게 저장할 수 있는 키로 정제한다.
  /// 사진 경로(`file:`/`data:image`/URL)나 64자 초과 문자열은 [fallback]으로 대체한다.
  static String sanitizeServerIconKey(
    String rawKey, {
    String fallback = 'simple_heart',
  }) {
    final trimmed = rawKey.trim();
    if (trimmed.isEmpty || isPhotoSource(trimmed) || trimmed.length > 64) {
      return fallback;
    }
    return trimmed;
  }

  /// 키에 해당하는 한국어 라벨 조회 (접근성/스낵바 안내용)
  static String labelForKey(String rawKey) {
    if (isPhotoSource(rawKey)) {
      return '내 사진';
    }
    final normalized = normalizeKey(rawKey);
    if (!isSafeRegistryKey(normalized)) {
      return rawKey.trim().isEmpty ? '기본 아이콘' : rawKey;
    }
    final slug = normalized.startsWith('simple_')
        ? normalized.substring('simple_'.length)
        : normalized.startsWith('line_')
            ? normalized.substring('line_'.length)
            : normalized;
    for (final item in _catalogSeed) {
      if (item.slug == slug) {
        return item.labelKo;
      }
    }
    return '하루칩 아이콘';
  }
}

/// 앱 내부 저장소(Sandbox) 격리 사진 저장 및 경로 무결성 검증 유틸리티
///
/// - 사용자가 [사진] 탭에서 고른 이미지는 앱 전용 내부 디렉토리(`haruchip_icons/`)로
///   안전하게 복사한 뒤 `file:<sandbox_path>` 키로만 저장한다.
/// - 렌더링 시에도 앱 샌드박스 루트 밖 경로(`../`, 임의 절대경로 등)는 엄격히 거부한다.
class HaruChipIconSandbox {
  HaruChipIconSandbox._();

  static const String _sandboxFolderName = 'haruchip_icons';
  static const Set<String> _allowedExtensions = <String>{
    '.jpg',
    '.jpeg',
    '.png',
    '.webp',
  };

  static String? _cachedSandboxRootPath;

  /// 테스트 또는 초기화 시 샌드박스 루트 경로를 미리 캐싱한다.
  static Future<Directory> getSandboxDirectory() async {
    final docsDir = await getApplicationDocumentsDirectory();
    final sandboxDir = Directory(p.join(docsDir.path, _sandboxFolderName));
    if (!await sandboxDir.exists()) {
      await sandboxDir.create(recursive: true);
    }
    _cachedSandboxRootPath = p.canonicalize(sandboxDir.path);
    return sandboxDir;
  }

  /// 현재 캐싱된 샌드박스 루트 경로 (동기 Fast-Path용)
  static String? get cachedSandboxRootPath => _cachedSandboxRootPath;

  /// 테스트 전용: 샌드박스 루트 경로 오버라이드
  @visibleForTesting
  static void debugOverrideSandboxRoot(String? path) {
    _cachedSandboxRootPath = path != null ? p.canonicalize(path) : null;
  }

  /// 갤러리에서 선택한 사진 파일을 앱 샌드박스 내부로 안전하게 격리 복사하고
  /// `file:<canonicalPath>` 형식의 키를 반환한다.
  static Future<String?> savePhotoToSandbox(File sourceFile) async {
    if (!await sourceFile.exists()) return null;

    final rawExt = p.extension(sourceFile.path).toLowerCase();
    final safeExt = _allowedExtensions.contains(rawExt) ? rawExt : '.jpg';
    final sandboxDir = await getSandboxDirectory();
    final fileName = 'icon_${DateTime.now().microsecondsSinceEpoch}$safeExt';
    final targetPath = p.canonicalize(p.join(sandboxDir.path, fileName));

    // 생성된 대상 경로가 반드시 샌드박스 디렉토리 내부인지 재검증
    if (!p.isWithin(p.canonicalize(sandboxDir.path), targetPath)) {
      return null;
    }

    final copied = await sourceFile.copy(targetPath);
    return '${HaruChipIconRegistry.filePrefix}${p.canonicalize(copied.path)}';
  }

  /// `file:` 키에서 경로를 추출하고, 경로 조작 및 샌드박스 이탈 여부를 검증한다.
  static File? resolveSafeSandboxFileSync(String iconKey) {
    final root = _cachedSandboxRootPath;
    if (root == null) return null;
    return _validateAgainstRoot(iconKey, root);
  }

  /// 비동기 경로 무결성 검증 (캐시가 비어있을 때 샌드박스 루트를 먼저 확보)
  static Future<File?> resolveSafeSandboxFile(String iconKey) async {
    if (!iconKey.startsWith(HaruChipIconRegistry.filePrefix)) {
      return null;
    }
    try {
      final root = _cachedSandboxRootPath ?? (await getSandboxDirectory()).path;
      return _validateAgainstRoot(iconKey, root);
    } catch (_) {
      return null;
    }
  }

  static File? _validateAgainstRoot(String iconKey, String sandboxRoot) {
    if (!iconKey.startsWith(HaruChipIconRegistry.filePrefix)) {
      return null;
    }
    final rawPath = iconKey.substring(HaruChipIconRegistry.filePrefix.length).trim();
    if (rawPath.isEmpty ||
        rawPath.contains('\x00') ||
        rawPath.contains('..')) {
      return null;
    }

    final canonicalRoot = p.canonicalize(sandboxRoot);
    final canonicalTarget = p.canonicalize(rawPath);

    // 반드시 샌드박스 디렉토리 내부의 파일이어야 함 (Path Traversal 차단)
    if (!p.isWithin(canonicalRoot, canonicalTarget)) {
      return null;
    }

    final ext = p.extension(canonicalTarget).toLowerCase();
    if (!_allowedExtensions.contains(ext)) {
      return null;
    }

    final file = File(canonicalTarget);
    if (!file.existsSync()) {
      return null;
    }
    return file;
  }
}
