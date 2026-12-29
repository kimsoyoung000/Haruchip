// 앱의 팔레트·덕질 카탈로그 데이터를 그대로 읽어 Flyway 시드 SQL 을 만든다.
// 실행: flutter test tool/generate_db_seed_test.dart
// 이미 배포된 버전의 SQL 은 덮어쓰지 말고, 출력 파일 번호를 올려서 새로 만든다.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:haruchip/core/theme/category_theme_config.dart';
import 'package:haruchip/features/categories/data/fandom_catalog_seed.dart';
import 'package:haruchip/features/categories/models/fandom_catalog_spec.dart';

const _out = 'haruchip-backend/src/main/resources/db/migration/V6__seed_palette_and_fandom.sql';

String q(String? v) =>
    v == null ? 'NULL' : "'${v.replaceAll(r'\', r'\\').replaceAll("'", "''")}'";
String date(DateTime? d) => d == null ? 'NULL' : q(d.toIso8601String().substring(0, 10));

String upsert(String table, List<String> cols, List<List<String>> rows, List<String> update) =>
    'INSERT INTO $table (${cols.join(', ')}) VALUES\n'
    '${rows.map((r) => '  (${r.join(', ')})').join(',\n')}\n'
    'ON DUPLICATE KEY UPDATE ${update.map((c) => '$c = VALUES($c)').join(', ')};\n';

void main() {
  test('generate seed sql', () {
    final theme = CategoryThemeConfig.fromJson(kFallbackCategoryThemeConfigJson);
    final groups = (kFallbackFandomCatalogJson['groups'] as List)
        .map((g) => FandomGroupSpec.fromJson(Map<String, dynamic>.from(g as Map)))
        .toList();
    final swatches = theme.allSwatches;
    final members = [for (final g in groups) ...g.members];

    // upsert 가 중복 키를 조용히 덮지 않도록 먼저 확인한다.
    expect(swatches.map((s) => s.paletteKey).toSet().length, swatches.length);
    expect(groups.map((g) => g.id).toSet().length, groups.length);
    expect(members.map((m) => m.id).toSet().length, members.length);

    final sql = StringBuffer('-- 자동 생성: tool/generate_db_seed_test.dart (직접 수정 금지)\n\n')
      ..writeln(upsert(
        'category_palette_swatches',
        ['palette_key', 'group_key', 'row_index', 'col_index', 'color_hex', 'label_ko'],
        [for (final s in swatches) [q(s.paletteKey), q(s.groupKey), '${s.row}', '${s.col}', q(s.hex), q(s.labelKo)]],
        ['color_hex', 'label_ko'],
      ))
      ..writeln(upsert(
        'category_default_themes',
        ['category_key', 'palette_key', 'override_color_hex'],
        [for (final d in theme.categoryDefaults) [q(d.categoryKey), q(d.paletteKey), q(d.hex)]],
        ['palette_key', 'override_color_hex'],
      ))
      ..writeln(upsert(
        'fandom_catalog_groups',
        ['id', 'name_ko', 'name_en', 'group_type', 'fandom_name', 'debut_date', 'official_color_hex', 'emoji', 'search_aliases'],
        [for (final g in groups) [q(g.id), q(g.nameKo), q(g.nameEn), q(g.groupType), q(g.fandomName), date(g.debutDate), q(g.officialColorHex), q(g.emoji), q(jsonEncode(g.searchAliases))]],
        ['name_ko', 'name_en', 'group_type', 'fandom_name', 'debut_date', 'official_color_hex', 'emoji', 'search_aliases'],
      ))
      ..writeln(upsert(
        'fandom_catalog_members',
        ['id', 'group_id', 'name_ko', 'name_en', 'birth_date', 'position', 'emoji', 'search_aliases', 'sort_order'],
        [for (final g in groups) for (var i = 0; i < g.members.length; i++) [q(g.members[i].id), q(g.id), q(g.members[i].nameKo), q(g.members[i].nameEn), date(g.members[i].birthDate), q(g.members[i].position), q(g.members[i].emoji), q(jsonEncode(g.members[i].searchAliases)), '${i + 1}']],
        ['group_id', 'name_ko', 'name_en', 'birth_date', 'position', 'emoji', 'search_aliases', 'sort_order'],
      ));
    File(_out).writeAsStringSync(sql.toString());
    // ignore: avoid_print
    print('swatches=${swatches.length} defaults=${theme.categoryDefaults.length} groups=${groups.length} members=${members.length}');
  });
}
