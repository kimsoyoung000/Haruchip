import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:haruchip/features/categories/data/fandom_catalog_repository.dart';
import 'package:haruchip/features/categories/data/kpop_artist_presets.dart';
import 'package:haruchip/features/categories/logic/fandom_schedule_builder.dart';
import 'package:haruchip/features/categories/logic/repeat_rule.dart';
import 'package:haruchip/features/categories/models/category.dart';
import 'package:haruchip/features/categories/models/fandom_catalog_spec.dart';
import 'package:haruchip/features/categories/models/fandom_profile.dart';
import 'package:haruchip/features/categories/widgets/category_onboarding_sheets.dart';
import 'package:haruchip/features/categories/widgets/fandom_member_list_widget.dart';
import 'package:haruchip/features/plan/models/plan_item.dart';

void main() {
  setUp(() {
    FandomCatalogRegistry.instance.resetToFallback();
  });

  group('KpopArtistDatabase Legacy Facade Tests', () {
    test('contains major K-POP artist presets via FandomCatalogRepository', () {
      expect(KpopArtistDatabase.presets.isNotEmpty, isTrue);

      final bts = KpopArtistDatabase.findById('bts');
      expect(bts, isNotNull);
      expect(bts!.groupName, contains('BTS'));
      expect(bts.fandomName, contains('ARMY'));
      expect(bts.members.length, 7);

      final newjeans = KpopArtistDatabase.findById('newjeans');
      expect(newjeans, isNotNull);
      expect(newjeans!.members.length, 5);

      final seventeen = KpopArtistDatabase.findById('seventeen');
      expect(seventeen, isNotNull);
      expect(seventeen!.members.length, 13);
    });

    test('searches presets by group name, fandom name, or member name', () {
      final results1 = KpopArtistDatabase.search('뉴진스');
      expect(results1.any((p) => p.id == 'newjeans'), isTrue);

      final results2 = KpopArtistDatabase.search('카리나');
      expect(results2.any((p) => p.id == 'aespa'), isTrue);

      final results3 = KpopArtistDatabase.search('캐럿');
      expect(results3.any((p) => p.id == 'seventeen'), isTrue);
    });
  });

  group('FandomCatalogRepository & Expanded K-POP Catalog Tests', () {
    test('loads all 67 unique groups including newly requested groups', () {
      final repo = LocalFandomCatalogRepository();
      final groups = repo.getSyncGroups();

      expect(groups.length, 67);
      expect(groups.map((g) => g.id).toSet().length, 67);

      const expectedIds = <String>[
        'close_your_eyes',
        'ateez',
        'bigbang',
        'ikon',
        'cortis',
        'tvxq',
        'shinee',
        'infinite',
        'nct',
        'nct_dream',
        'nct_wish',
        'exo',
        'winner',
        'wanna_one',
        'got7',
        'monsta_x',
        'super_junior',
        'enhypen',
        'astro',
        'treasure',
        'the_boyz',
        'btob',
        'sf9',
        'vixx',
        'onf',
        'golden_child',
        'b1a4',
        'highlight',
        'block_b',
        'allday_project',
        'fromis_9',
        'rescene',
        'hearts2hearts',
        'ive',
        'izna',
        'kiiikiii',
        'meovv',
        'triples',
        'illit',
        'fifty_fifty',
        'aespa',
        'nmixx',
        'red_velvet',
        'gidle',
        'itzy',
        'lesserafim',
        'stayc',
        'izone',
        'loona',
        'viviz',
        'kiss_of_life',
        'billlie',
        'everglow',
        'h1_key',
        'babymonster',
        'a2o_lite',
      ];
      for (final id in expectedIds) {
        expect(repo.findGroupById(id), isNotNull, reason: 'Missing group: $id');
      }
    });

    test('supports Korean, English, alias, and space/case-insensitive search', () {
      final repo = LocalFandomCatalogRepository();

      expect(repo.searchGroups('투바투').any((g) => g.id == 'txt'), isTrue);
      expect(repo.searchGroups('txt').any((g) => g.id == 'txt'), isTrue);
      expect(repo.searchGroups('아이들').any((g) => g.id == 'gidle'), isTrue);
      expect(repo.searchGroups('GIDLE').any((g) => g.id == 'gidle'), isTrue);
      expect(repo.searchGroups('스키즈').any((g) => g.id == 'straykids'), isTrue);
      expect(repo.searchGroups('드림').any((g) => g.id == 'nct_dream'), isTrue);
      expect(repo.searchGroups('nctdream').any((g) => g.id == 'nct_dream'), isTrue);
      expect(repo.searchGroups('하투하').any((g) => g.id == 'hearts2hearts'), isTrue);
      expect(repo.searchGroups('ADP').any((g) => g.id == 'allday_project'), isTrue);
      expect(repo.searchGroups('a2olite').any((g) => g.id == 'a2o_lite'), isTrue);
    });

    test('FandomGroupSpec and FandomMemberSpec support JSON round-trip with null dates', () {
      const group = FandomGroupSpec(
        id: 'sample_group',
        nameKo: '샘플그룹',
        nameEn: 'SAMPLE',
        groupType: 'girl',
        fandomName: '',
        debutDate: null,
        searchAliases: ['샘플', 'SMP'],
        members: [
          FandomMemberSpec(
            id: 'm1',
            nameKo: '멤버1',
            nameEn: 'Member1',
            birthDate: null,
            emoji: '⭐',
          ),
        ],
      );

      final rawJson = jsonEncode(<String, dynamic>{
        'version': '1.0',
        'groups': [group.toJson()],
      });
      final repo = LocalFandomCatalogRepository.fromJsonString(rawJson);
      final restored = repo.findGroupById('sample_group');

      expect(restored, isNotNull);
      expect(restored!.displayName, '샘플그룹 (SAMPLE)');
      expect(restored.debutDate, isNull);
      expect(restored.members.single.birthDate, isNull);
    });
  });

  group('Fandom Schedule Auto-Sync Tests', () {
    test('includes ALL member birthdays + debut Nth anniversary + custom schedules sorted by D-Day', () {
      final txt = FandomCatalogRegistry.instance.findGroupById('txt')!;
      final members = txt.members
          .map((m) => m.toFandomMember())
          .toList(growable: false);

      final now = DateTime(2026, 12, 28);
      final rawItems = <PlanItem>[
        // 레거시 온보딩 자동 생성 항목은 중복 제거되어야 함
        PlanItem(
          id: 'plan-fandom-bday-txt_taehyun-123',
          title: '태현 (강태현) 생일',
          date: DateTime(2002, 2, 5),
          categoryKey: 'fandom',
          repeatConfig: RepeatConfig.yearlyDefault,
        ),
        PlanItem(
          id: 'plan-fandom-debut-123',
          title: '투모로우바이투게더 (TXT) 데뷔 기념일',
          date: DateTime(2019, 3, 4),
          categoryKey: 'fandom',
          repeatConfig: RepeatConfig.yearlyDefault,
        ),
        // 사용자가 직접 추가한 커스텀 일정
        PlanItem(
          id: 'custom-concert-1',
          title: '서울 앙코르 콘서트',
          date: DateTime(2027, 1, 10),
          categoryKey: 'fandom',
        ),
      ];

      final schedules = buildFandomUpcomingSchedules(
        members: members,
        debutDate: txt.debutDate, // 2019-03-04
        rawItems: rawItems,
        now: now,
      );

      // 5명 전원 생일 + 데뷔 8주년 1건 + 직접 추가 일정 1건 = 총 7건
      expect(schedules.length, 7);
      expect(
        schedules.where((s) => s.type == FandomScheduleType.birthday).length,
        5,
      );
      expect(
        schedules.where((s) => s.type == FandomScheduleType.anniversary).single.title,
        '데뷔 8주년',
      );
      expect(
        schedules.where((s) => s.type == FandomScheduleType.schedule).single.title,
        '서울 앙코르 콘서트',
      );

      // 가까운 D-Day 오름차순 검증
      for (var i = 1; i < schedules.length; i++) {
        expect(
          schedules[i].daysLeft >= schedules[i - 1].daysLeft,
          isTrue,
        );
      }
      expect(schedules.first.title, '서울 앙코르 콘서트'); // D-13
      expect(schedules[1].title, '태현 (강태현) 생일'); // D-39
      expect(schedules[2].title, '데뷔 8주년'); // D-66
    });

    test('reflects member addition, edit, and deletion immediately', () {
      final now = DateTime(2026, 12, 28);
      final m1 = FandomMember(
        id: 'm1',
        name: '수빈',
        birthDate: DateTime(2000, 12, 5),
      );
      final m2 = FandomMember(
        id: 'm2',
        name: '연준',
        birthDate: DateTime(1999, 9, 13),
      );

      final initial = buildFandomUpcomingSchedules(
        members: [m1],
        debutDate: null,
        rawItems: const [],
        now: now,
      );
      expect(initial.map((e) => e.title), ['수빈 생일']);

      final added = buildFandomUpcomingSchedules(
        members: [m1, m2],
        debutDate: null,
        rawItems: const [],
        now: now,
      );
      expect(added.map((e) => e.title), ['연준 생일', '수빈 생일']);

      final edited = buildFandomUpcomingSchedules(
        members: [m1.copyWith(name: '최수빈', birthDate: DateTime(2000, 1, 2)), m2],
        debutDate: null,
        rawItems: const [],
        now: now,
      );
      expect(edited.first.title, '최수빈 생일');

      final deleted = buildFandomUpcomingSchedules(
        members: [m2],
        debutDate: null,
        rawItems: const [],
        now: now,
      );
      expect(deleted.map((e) => e.title), ['연준 생일']);
    });
  });

  group('Direct-Add Empty Search UX Widget Tests', () {
    testWidgets('member search empty state opens member sheet pre-filled and saves', (tester) async {
      List<FandomMember> savedMembers = const [];

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: FandomMemberListWidget(
              members: [
                FandomMember(
                  id: 'm1',
                  name: '수빈',
                  birthDate: DateTime(2000, 12, 5),
                ),
              ],
              onMembersChanged: (list) => savedMembers = list,
            ),
          ),
        ),
      );

      await tester.enterText(
        find.byKey(const Key('fandom_member_search_input')),
        '없는멤버테스트',
      );
      await tester.pumpAndSettle();

      expect(find.text('찾는 그룹/멤버가 없나요?'), findsOneWidget);
      expect(find.text("+ '없는멤버테스트' 직접 추가"), findsOneWidget);

      await tester.tap(find.byKey(const Key('fandom_member_direct_add_btn')));
      await tester.pumpAndSettle();

      final nameField = tester.widget<TextField>(
        find.byKey(const Key('fandom_member_name_input')),
      );
      expect(nameField.controller?.text, '없는멤버테스트');

      await tester.tap(find.byKey(const Key('fandom_member_save_btn')));
      await tester.pumpAndSettle();

      expect(savedMembers.length, 2);
      expect(savedMembers.any((m) => m.name == '없는멤버테스트'), isTrue);
    });

    testWidgets('group search empty state opens direct group add sheet pre-filled and saves', (tester) async {
      final category = CategoryModel(
        id: 'cat_fandom_1',
        categoryKey: 'fandom',
        name: '덕질',
        createdAt: DateTime(2026, 1, 1),
      );

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            home: Consumer(
              builder: (context, ref, _) => Scaffold(
                body: Center(
                  child: ElevatedButton(
                    onPressed: () => showFandomOnboardingSheet(
                      context,
                      category: category,
                      ref: ref,
                    ),
                    child: const Text('열기'),
                  ),
                ),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('열기'));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const Key('fandom_group_search_input')),
        '마이뉴그룹',
      );
      await tester.pumpAndSettle();

      expect(find.text('찾는 그룹/멤버가 없나요?'), findsOneWidget);
      expect(find.text("+ '마이뉴그룹' 직접 추가"), findsOneWidget);

      await tester.tap(find.byKey(const Key('fandom_group_direct_add_btn')));
      await tester.pumpAndSettle();

      final koField = tester.widget<TextField>(
        find.byKey(const Key('fandom_direct_group_ko_input')),
      );
      expect(koField.controller?.text, '마이뉴그룹');

      await tester.tap(find.byKey(const Key('fandom_direct_group_save_btn')));
      await tester.pumpAndSettle();

      // 저장 후 카탈로그 및 온보딩 시트에 즉시 반영됨
      expect(
        FandomCatalogRegistry.instance.searchGroups('마이뉴그룹').isNotEmpty,
        isTrue,
      );
      expect(find.text('마이뉴그룹'), findsWidgets);
    });
  });

  group('FandomProfile & BiasRank Tests', () {
    test('BiasRank priority sorting order', () {
      final members = [
        FandomMember(
          id: '1',
          name: '멤버 C',
          birthDate: DateTime(2000, 5, 1),
          biasRank: BiasRank.member,
        ),
        FandomMember(
          id: '2',
          name: '멤버 A',
          birthDate: DateTime(2000, 1, 1),
          biasRank: BiasRank.first,
        ),
        FandomMember(
          id: '3',
          name: '멤버 B',
          birthDate: DateTime(2000, 3, 1),
          biasRank: BiasRank.second,
        ),
        FandomMember(
          id: '4',
          name: '멤버 D',
          birthDate: DateTime(2000, 2, 1),
          biasRank: BiasRank.third,
        ),
      ];

      members.sort((a, b) {
        final rankComp = a.biasRank.priority.compareTo(b.biasRank.priority);
        if (rankComp != 0) return rankComp;
        return a.birthDate.compareTo(b.birthDate);
      });

      expect(members[0].biasRank, BiasRank.first);
      expect(members[1].biasRank, BiasRank.second);
      expect(members[2].biasRank, BiasRank.third);
      expect(members[3].biasRank, BiasRank.member);
    });

    test('FandomMember serialization and deserialization', () {
      final member = FandomMember(
        id: 'mem_1',
        name: '장원영',
        birthDate: DateTime(2004, 8, 31),
        position: '센터 / 보컬',
        emoji: '🐰',
        biasRank: BiasRank.first,
      );

      final json = member.toJson();
      final reconstructed = FandomMember.fromJson(json);

      expect(reconstructed.id, 'mem_1');
      expect(reconstructed.name, '장원영');
      expect(reconstructed.birthDate.year, 2004);
      expect(reconstructed.biasRank, BiasRank.first);
      expect(reconstructed.emoji, '🐰');
    });

    test('FandomTopkkuCard serialization and deserialization', () {
      final topkku = FandomTopkkuCard(
        customOverlayText: 'IVE 입덕 100일째 💖',
        musicTrack: const FandomMusicTrack(
          title: 'I AM',
          artist: 'IVE',
        ),
        decorations: const [
          StickerConfig(
            id: 'st_1',
            stickerType: '🎀',
            x: 50,
            y: 50,
          ),
        ],
      );

      final json = topkku.toJson();
      final reconstructed = FandomTopkkuCard.fromJson(json);

      expect(reconstructed.customOverlayText, 'IVE 입덕 100일째 💖');
      expect(reconstructed.musicTrack?.title, 'I AM');
      expect(reconstructed.decorations.length, 1);
      expect(reconstructed.decorations.first.stickerType, '🎀');
    });
  });

  group('CategoryModel showVisualCard Tests', () {
    test('defaults to true when showVisualCard metadata is omitted', () {
      final category = CategoryModel(
        id: 'cat_custom',
        categoryKey: 'custom',
        name: '나만의 기념일',
        createdAt: DateTime.now(),
      );

      expect(category.showVisualCard, isTrue);
    });

    test('reads showVisualCard false correctly from metadata', () {
      final category = CategoryModel(
        id: 'cat_custom',
        categoryKey: 'custom',
        name: '노션 스타일 D-Day',
        createdAt: DateTime.now(),
        metadata: const {
          'showVisualCard': false,
        },
      );

      expect(category.showVisualCard, isFalse);
    });
  });
}
