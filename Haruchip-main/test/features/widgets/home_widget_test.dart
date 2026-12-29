import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:haruchip/core/icons/haruchip_icon_registry.dart';
import 'package:haruchip/core/models/widget_config_model.dart';
import 'package:haruchip/core/services/home_widget_sync_service.dart';
import 'package:haruchip/features/categories/models/category.dart';
import 'package:haruchip/features/categories/providers/category_provider.dart';
import 'package:haruchip/features/plan/models/plan_item.dart';
import 'package:haruchip/features/plan/providers/plan_provider.dart';
import 'package:haruchip/features/travel/providers/travel_provider.dart';
import 'package:haruchip/features/widgets/logic/home_widget_data.dart';
import 'package:haruchip/features/widgets/providers/home_widget_provider.dart';
import 'package:haruchip/features/widgets/screens/home_widget_settings_screen.dart';
import 'package:haruchip/features/widgets/widgets/widget_preview_cards.dart';
import 'package:haruchip/services/storage/local_store.dart';
import 'package:haruchip/services/storage/user_session.dart';

class _FakeBridge implements HomeWidgetBridge {
  final Map<String, String?> saved = {};
  final List<String> rendered = [];
  int updates = 0;

  @override
  Future<void> save(String key, String? value) async => saved[key] = value;

  @override
  Future<String?> renderSvgIcon(String key, String assetPath) async {
    rendered.add(assetPath);
    saved[key] = '/data/home_widget/icon.png';
    return saved[key];
  }

  @override
  Future<void> updateWidgets() async => updates++;
}

PlanItem _plan(
  String id,
  String title,
  DateTime date, {
  DdayDisplayMode mode = DdayDisplayMode.dday,
  String categoryKey = 'plan',
  List<String> roomLinks = const [],
}) =>
    PlanItem(
      id: id,
      title: title,
      date: date,
      categoryKey: categoryKey,
      displayMode: mode,
      roomLinks: roomLinks,
    );

void main() {
  final now = DateTime(2026, 12, 2, 15, 30);

  group('buildHomeWidgetSnapshot', () {
    final plans = [
      _plan('past', '지난 일정', DateTime(2026, 11, 1)),
      _plan('far', '졸업', DateTime(2027, 2, 14)),
      _plan('today', '오늘 마감', DateTime(2026, 12, 2, 9)),
      _plan('soon', '기말', DateTime(2026, 12, 15)),
      _plan('count', '사귄 날', DateTime(2026, 12, 20), mode: DdayDisplayMode.daysCount),
      _plan('x1', '여행', DateTime(2027, 1, 1)),
      _plan('x2', '생일', DateTime(2027, 3, 3)),
    ];

    test('자동: 오늘 포함 가장 가까운 D-Day, 지난 일정·N일째 항목 제외, 목록은 날짜순 최대 4개', () {
      final s = buildHomeWidgetSnapshot(
        plans: plans,
        settings: const HomeWidgetSettings(),
        now: now,
      );
      expect(s.main!.title, '오늘 마감');
      expect(s.main!.isoDate, '2026-12-02');
      expect(s.upcoming.map((e) => e.title), ['오늘 마감', '기말', '여행', '졸업']);
      expect(jsonDecode(s.upcomingJson), [
        {'t': '오늘 마감', 'd': '2026-12-02'},
        {'t': '기말', 'd': '2026-12-15'},
        {'t': '여행', 'd': '2027-01-01'},
        {'t': '졸업', 'd': '2027-02-14'},
      ]);
      expect(homeWidgetLabel(s.main, now: now), 'D-day');
    });

    test('고른 일정을 대표로, 지워진 일정을 골라 뒀으면 자동으로 돌아감', () {
      final chosen = buildHomeWidgetSnapshot(
        plans: plans,
        settings: const HomeWidgetSettings(planId: 'far'),
        now: now,
      );
      expect(chosen.main!.title, '졸업');
      final gone = buildHomeWidgetSnapshot(
        plans: plans,
        settings: const HomeWidgetSettings(planId: 'deleted'),
        now: now,
      );
      expect(gone.main!.title, '오늘 마감');
    });

    test('일정이 없으면 대표 없음 + 빈 목록', () {
      final s = buildHomeWidgetSnapshot(
        plans: const [],
        settings: const HomeWidgetSettings(),
        now: now,
      );
      expect(s.main, isNull);
      expect(s.upcoming, isEmpty);
      expect(s.upcomingJson, '[]');
    });

    test('아이콘: 레지스트리 키·사진(file:)만 허용, 경로 조작·미등록 키는 기본 칩', () {
      expect(safeWidgetIconKey('simple_heart'), 'simple_heart');
      expect(safeWidgetIconKey('file:/sandbox/a.jpg'), 'file:/sandbox/a.jpg');
      expect(safeWidgetIconKey('../../etc/passwd'), HaruChipIconRegistry.defaultIconKey);
      expect(safeWidgetIconKey('not_registered_icon'), HaruChipIconRegistry.defaultIconKey);
      expect(safeWidgetIconKey(null), HaruChipIconRegistry.defaultIconKey);
      final s = buildHomeWidgetSnapshot(
        plans: const [],
        settings: const HomeWidgetSettings(photoKey: 'http://evil/x.jpg'),
        now: now,
      );
      expect(s.photoKey, isNull, reason: '배경 사진은 샌드박스 file: 키만');
    });

    test('설정 저장 형식 왕복 + 깨진 값은 기본 설정', () {
      const s = HomeWidgetSettings(
        planId: 'p1',
        iconKey: 'line_cake',
        photoKey: 'file:/a.jpg',
        styleConfig: WidgetStyleConfig(
          themePreset: WidgetThemePresetKeys.glass,
          opacity: 0.65,
          textColorMode: WidgetTextColorModes.white,
          myEventsOnly: true,
          customTitle: '🐻♥🐰',
        ),
      );
      expect(HomeWidgetSettings.fromJsonString(jsonEncode(s.toJson())), s);
      expect(HomeWidgetSettings.fromJsonString('{깨짐'), const HomeWidgetSettings());
    });
  });

  group('WidgetStyleConfig · WidgetEntitlement · syncAll 통합 페이로드', () {
    test('WidgetStyleConfig JSON 왕복 직렬화 및 글자색/투명도 안전 클램핑', () {
      const style = WidgetStyleConfig(
        themePreset: WidgetThemePresetKeys.black,
        opacity: 0.55,
        textColorMode: WidgetTextColorModes.accent,
        customTextColorHex: '#E11D48',
        myEventsOnly: true,
        customTitle: '🐻♥🐰 기념일',
      );
      final restored = WidgetStyleConfig.fromJsonString(style.toJsonString());
      expect(restored, style);
      expect(restored.resolvedTextColorHex(), '#E11D48');
      expect(
        WidgetStyleConfig.fromJsonString('invalid-json'),
        WidgetStyleConfig.defaultConfig,
      );
    });

    test('WidgetEntitlement: 기본 무료 6종은 보유 상태, 스토어 항목은 클라이언트 자체 잠금 해제 불가',
        () async {
      const repo = LocalWidgetEntitlementRepository();
      final catalog = repo.getWidgetCatalogSync();
      expect(catalog.where((c) => c.isUnlocked).length, 6);
      expect(catalog.where((c) => !c.isUnlocked).length, greaterThanOrEqualTo(2));

      final verifyResult = await repo.verifyStorePurchase(
        const WidgetThemePurchaseVerificationRequest(
          themeId: 'store_widget_polaroid_dday',
          platform: 'ios',
          storeProductId: 'com.haruchip.widget.pack.polaroid_dday',
          receiptOrPurchaseToken: 'forged-client-token',
        ),
      );
      expect(verifyResult.verified, isFalse);
    });

    test('syncAll은 pinned/upcoming/allDdays/styleConfig/calendarEvents와 내 일정만 보기 필터를 동기화한다',
        () async {
      final bridge = _FakeBridge();
      final service = HomeWidgetSyncService(
        bridge: bridge,
        resolvePhoto: (key) async =>
            key == 'file:/sandbox/widget_bg.jpg' ? File('/sandbox/widget_bg.jpg') : null,
      );

      final allDdays = [
        const WidgetDdayItem(
          id: 'couple:together',
          categoryId: 'cat-couple',
          categoryKey: 'couple',
          categoryName: '커플',
          title: '우리 함께한 지',
          targetDateIso: '2023-03-20',
          ddayText: '1352일',
          isCountUp: true,
          accentColorHex: '#B52B50',
        ),
        const WidgetDdayItem(
          id: 'trip:1',
          categoryId: 'cat-travel',
          categoryKey: 'travel',
          categoryName: '여행',
          title: '부산 여행',
          targetDateIso: '2026-12-20',
          ddayText: 'D-18',
          isCountUp: false,
          accentColorHex: '#0F766E',
        ),
      ];

      final payload = buildHomeWidgetSyncPayload(
        allDdays: allDdays,
        plans: [
          _plan('p1', '내 필라테스', DateTime(2026, 12, 2)),
          _plan('p2', '우리 데이트', DateTime(2026, 12, 2), categoryKey: 'couple'),
          _plan('p3', '모임 회식', DateTime(2026, 12, 2), roomLinks: const ['room-1']),
        ],
        settings: const HomeWidgetSettings(
          planId: 'couple:together',
          photoKey: 'file:/sandbox/widget_bg.jpg',
          styleConfig: WidgetStyleConfig(
            themePreset: WidgetThemePresetKeys.photo,
            opacity: 0.5,
            textColorMode: WidgetTextColorModes.white,
            myEventsOnly: true,
            customTitle: '🐻♥🐰',
          ),
        ),
        now: now,
      );

      // 내 일정만 보기 필터 검증
      expect(payload.calendarPayload!.events.length, 3);
      expect(
        payload.calendarPayload!.filteredEvents().map((e) => e.title),
        ['내 필라테스'],
      );

      await service.syncAll(payload);

      final pinnedDecoded = jsonDecode(
        bridge.saved[HomeWidgetKeys.pinnedDdayPayload]!,
      ) as Map<String, dynamic>;
      expect(pinnedDecoded['customTitle'], '🐻♥🐰');
      expect((pinnedDecoded['theme'] as Map)['backgroundType'], 'photo');

      final styleDecoded = jsonDecode(
        bridge.saved[HomeWidgetKeys.widgetStyleConfig]!,
      ) as Map<String, dynamic>;
      expect(styleDecoded['themePreset'], 'photo');
      expect(styleDecoded['myEventsOnly'], isTrue);
      expect(styleDecoded['customTitle'], '🐻♥🐰');

      final calendarDecoded = jsonDecode(
        bridge.saved[HomeWidgetKeys.calendarEventsPayload]!,
      ) as Map<String, dynamic>;
      expect(calendarDecoded['myEventsOnly'], isTrue);
      expect((calendarDecoded['events'] as List).length, 3);
      expect(bridge.updates, 1);

      // 동일 페이로드는 중복 전송하지 않음
      await service.syncAll(payload);
      expect(bridge.updates, 1);
    });
  });

  group('HomeWidgetSettingsScreen (3단계 카테고리 우선 개편 + 1회 적용 동기화)', () {
    testWidgets(
      '동일 타입 카테고리 2개를 category_id로 독립 선택하고, 슬라이더 조작 중 syncAll 미호출 · [위젯에 적용] 시 1회만 동기화된다',
      (tester) async {
        final base = InMemoryLocalStore();
        final fakeBridge = _FakeBridge();
        final fakeSync = HomeWidgetSyncService(bridge: fakeBridge);

        final travelA = Category(
          id: 'cat-travel-a',
          categoryKey: 'travel',
          name: '제주 여행',
          icon: '✈️',
          colorHex: '#0F766E',
          createdAt: DateTime(2026, 1, 1),
        );
        final travelB = Category(
          id: 'cat-travel-b',
          categoryKey: 'travel',
          name: '유럽 여행',
          icon: '🗺️',
          colorHex: '#7C3AED',
          createdAt: DateTime(2026, 1, 2),
        );

        final container = ProviderContainer(
          overrides: [
            baseLocalStoreProvider.overrideWithValue(base),
            categoryListProvider.overrideWith(
              () => _FixedCategories([travelA, travelB]),
            ),
            travelTripsForCategoryProvider.overrideWith((ref, id) => const []),
            planListProvider.overrideWith(
              () => _FixedPlans([
                PlanItem(
                  id: 'plan-a',
                  title: '한라산 등반',
                  date: DateTime.now().add(const Duration(days: 5)),
                  categoryKey: 'travel',
                  categoryInstanceId: travelA.id,
                ),
                PlanItem(
                  id: 'plan-b',
                  title: '파리 에펠탑',
                  date: DateTime.now().add(const Duration(days: 20)),
                  categoryKey: 'travel',
                  categoryInstanceId: travelB.id,
                ),
              ]),
            ),
          ],
        );
        addTearDown(container.dispose);

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: MaterialApp(
              home: HomeWidgetSettingsScreen(syncService: fakeSync),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // 1) 초기 진입 시 syncAll은 아직 호출되지 않음 + 실데이터 표시 확인
        expect(fakeBridge.updates, 0);
        expect(
          find.descendant(
            of: find.byKey(const Key('widget-preview')),
            matching: find.text('한라산 등반'),
          ),
          findsOneWidget,
        );

        // 2) 1단계: [특정 카테고리] 선택 → 동일 타입 여행 2개가 각각 category_id 칩으로 표시됨
        await tester.tap(find.byKey(const Key('widget-mode-category')));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('widget-cat-chip-cat-travel-a')), findsOneWidget);
        expect(find.byKey(const Key('widget-cat-chip-cat-travel-b')), findsOneWidget);

        // 여행 B 선택 → 여행 B의 일정만 펼쳐지고 여행 A 일정은 섞이지 않음
        final travelBChip = find.byKey(const Key('widget-cat-chip-cat-travel-b'));
        await tester.scrollUntilVisible(
          travelBChip,
          150,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.ensureVisible(travelBChip);
        await tester.pumpAndSettle();
        await tester.tap(travelBChip);
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('widget-cat-item-plan-b')), findsOneWidget);
        expect(find.byKey(const Key('widget-cat-item-plan-a')), findsNothing);

        // 3) 2단계: 크기 4x1 선택
        final size4x1 = find.byKey(const Key('widget-size-4x1'));
        await tester.scrollUntilVisible(
          size4x1,
          200,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.tap(size4x1);
        await tester.pumpAndSettle();

        // 4) 3단계: 투명/글래스 선택 + 슬라이더 드래그 → 아직 syncAll 호출 0회 (ANR/렉 방지)
        final glassBg = find.byKey(const Key('widget-bg-glass'));
        await tester.scrollUntilVisible(
          glassBg,
          200,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.tap(glassBg);
        await tester.pumpAndSettle();

        final slider = find.byKey(const Key('widget-opacity-slider'));
        await tester.scrollUntilVisible(
          slider,
          150,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.drag(slider, const Offset(-60, 0));
        await tester.pumpAndSettle();

        // 사용자 단색(6x6 팔레트) 전환도 즉시 동기화하지 않음
        final customColorBg = find.byKey(const Key('widget-bg-custom_color'));
        await tester.scrollUntilVisible(
          customColorBg,
          -150,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.tap(customColorBg);
        await tester.pumpAndSettle();

        expect(fakeBridge.updates, 0, reason: '적용 전에는 네이티브 동기화가 호출되지 않아야 함');
        expect(base.readString(kHomeWidgetSettingsKey), isNull);

        // 5) 하단 [위젯에 적용] 버튼 탭 → 저장 + syncAll 정확히 1회 실행
        await tester.tap(find.byKey(const Key('widget-apply-button')));
        await tester.pumpAndSettle();

        expect(fakeBridge.updates, 1);
        final saved = HomeWidgetSettings.fromJsonString(
          base.readString(kHomeWidgetSettingsKey),
        );
        expect(saved.planId, 'plan-b');
        expect(saved.effectiveStyle.selectedCategoryId, 'cat-travel-b');
        expect(saved.effectiveStyle.widgetSizeKey, WidgetSizeKeys.size4x1);
        expect(
          saved.effectiveStyle.themePreset,
          WidgetThemePresetKeys.customColor,
        );
        expect(LocalStoreKeys.all, isNot(contains(kHomeWidgetSettingsKey)));
      },
    );

    test('삭제된 배경 사진 경로일 때도 크래시 없이 카테고리 틴트색/화이트로 안전 폴백된다', () async {
      final bridge = _FakeBridge();
      final service = HomeWidgetSyncService(
        bridge: bridge,
        resolvePhoto: (_) async => null, // 파일 삭제됨 시뮬레이션
      );

      const itemWithTint = WidgetDdayItem(
        id: 'p1',
        categoryId: 'cat-1',
        categoryKey: 'travel',
        categoryName: '여행',
        title: '제주 여행',
        targetDateIso: '2026-12-20',
        ddayText: 'D-18',
        categoryBgColorHex: '#E8F4F8',
      );
      final payload = buildHomeWidgetSyncPayload(
        allDdays: const [itemWithTint],
        plans: const [],
        settings: const HomeWidgetSettings(
          planId: 'p1',
          photoKey: 'file:/sandbox/deleted_photo.jpg',
          styleConfig: WidgetStyleConfig(
            themePreset: WidgetThemePresetKeys.photo,
            backgroundImagePath: 'file:/sandbox/deleted_photo.jpg',
          ),
        ),
        now: now,
      );

      await service.syncAll(payload, force: true);

      final styleDecoded = jsonDecode(
        bridge.saved[HomeWidgetKeys.widgetStyleConfig]!,
      ) as Map<String, dynamic>;
      expect(styleDecoded['themePreset'], WidgetThemePresetKeys.categoryColor);
      expect(styleDecoded['backgroundImagePath'], isNull);

      // 프리뷰 팔레트에서도 없는 파일은 크래시 없이 안전 폴백
      final palette = WidgetPreviewPalette.resolve(
        style: payload.effectiveStyle,
        photoKey: 'file:/sandbox/deleted_photo.jpg',
      );
      expect(palette.onPhoto, isFalse);
      expect(palette.photoProvider, isNull);
    });

    testWidgets('소형(320px) 및 큰 글씨(1.3x) 환경에서 오버플로 없이 렌더링된다', (tester) async {
      final overflows = <FlutterErrorDetails>[];
      final prevHandler = FlutterError.onError;
      FlutterError.onError = (details) {
        if (details.exceptionAsString().contains('overflowed')) {
          overflows.add(details);
        } else {
          prevHandler?.call(details);
        }
      };
      addTearDown(() => FlutterError.onError = prevHandler);

      for (final size in const [Size(320, 640), Size(390, 844)]) {
        for (final scale in const [1.0, 1.3]) {
          tester.view.physicalSize = size;
          tester.view.devicePixelRatio = 1.0;
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);

          final container = ProviderContainer(overrides: [
            baseLocalStoreProvider.overrideWithValue(InMemoryLocalStore()),
            planListProvider.overrideWith(() => _FixedPlans([
                  _plan('a', '정기 치과 스케일링 검진', DateTime.now()),
                ])),
          ]);

          await tester.pumpWidget(
            UncontrolledProviderScope(
              container: container,
              child: MediaQuery(
                data: MediaQueryData(
                  size: size,
                  textScaler: TextScaler.linear(scale),
                ),
                child: const MaterialApp(home: HomeWidgetSettingsScreen()),
              ),
            ),
          );
          await tester.pumpAndSettle();
          await tester.pumpWidget(const SizedBox.shrink());
          await tester.pumpAndSettle();
          container.dispose();
        }
      }

      FlutterError.onError = prevHandler;
      expect(overflows, isEmpty);
    });
  });

  group('홈 위젯 5대 개선 검증 (아이콘 매핑·조사·목표날짜·배경/투명도 일괄 적용)', () {
    test('한국어 받침 유무에 따른 조사(와/과)가 정확하게 적용된다', () {
      expect(attachKoreanWaGwa('민수'), '민수와');
      expect(attachKoreanWaGwa('지훈'), '지훈과');
      expect(attachKoreanWaGwa('서연'), '서연과');
      expect(attachKoreanWaGwa('유리'), '유리와');
      expect(attachKoreanWaGwa(''), '');
    });

    test('가로형 D-Day 위젯 목표 날짜 포맷이 요일을 포함해 정확히 생성된다', () {
      expect(formatWidgetTargetDateWithWeekday('2026-12-23'), '2026.12.23 (수)');
      const item = WidgetDdayItem(
        id: 'dentist',
        categoryId: 'plan',
        categoryKey: 'plan',
        categoryName: '일정',
        title: '정기 치과 스케일링 검진',
        targetDateIso: '2026-12-23',
        ddayText: 'D-5',
      );
      expect(item.formattedDateWithWeekday, '2026.12.23 (수)');
    });

    test('커플 위젯 아이콘은 기본 노란 별 대신 실제 카테고리 하트 아이콘으로 동기화되고 카테고리 색상·투명도가 일괄 반영된다',
        () async {
      final bridge = _FakeBridge();
      final service = HomeWidgetSyncService(bridge: bridge);

      const coupleItem = WidgetDdayItem(
        id: 'couple:together',
        categoryId: 'cat-couple',
        categoryKey: 'couple',
        categoryName: '커플',
        title: '민수와 함께한 날',
        targetDateIso: '2024-05-14',
        ddayText: '949일',
        isCountUp: true,
        accentColorHex: '#B52B50',
        iconKey: 'simple_heart',
        categoryBgColorHex: '#23252A',
      );

      final payload = buildHomeWidgetSyncPayload(
        allDdays: const [coupleItem],
        plans: const [],
        settings: const HomeWidgetSettings(
          planId: 'couple:together',
          styleConfig: WidgetStyleConfig(
            themePreset: WidgetThemePresetKeys.categoryColor,
            opacity: 0.8,
            textColorMode: WidgetTextColorModes.auto,
          ),
        ),
        now: now,
      );

      // 카테고리 하트 아이콘 반영 (노란 별 simple_star 아님)
      expect(payload.legacySnapshot.iconKey, 'simple_heart');
      // 어두운 카테고리 배경(#23252A) → 자동 글자색 화이트
      expect(payload.effectiveStyle.categoryBackgroundColorHex, '#23252A');
      expect(payload.effectiveStyle.resolvedTextColorHex(), '#FFFFFF');

      await service.syncAll(payload);

      expect(bridge.rendered, contains('assets/icons/simple/heart.svg'));
      final styleDecoded = jsonDecode(
        bridge.saved[HomeWidgetKeys.widgetStyleConfig]!,
      ) as Map<String, dynamic>;
      expect(styleDecoded['themePreset'], 'category_color');
      expect(styleDecoded['categoryBackgroundColorHex'], '#23252A');
      expect(styleDecoded['opacity'], 0.8);

      // 캘린더·다가오는 일정 페이로드에도 동일 스타일/투명도 전파 확인
      final calendarDecoded = jsonDecode(
        bridge.saved[HomeWidgetKeys.calendarEventsPayload]!,
      ) as Map<String, dynamic>;
      expect((calendarDecoded['style'] as Map)['themePreset'], 'category_color');
      expect((calendarDecoded['style'] as Map)['opacity'], 0.8);

      final upcomingDecoded = jsonDecode(
        bridge.saved[HomeWidgetKeys.upcomingListPayload]!,
      ) as Map<String, dynamic>;
      expect((upcomingDecoded['theme'] as Map)['backgroundType'], 'category_color');
      expect((upcomingDecoded['theme'] as Map)['opacity'], 0.8);
    });
  });
}

class _FixedPlans extends PlanListNotifier {
  _FixedPlans(this._items);
  final List<PlanItem> _items;

  @override
  List<PlanItem> build() => _items;
}

class _FixedCategories extends CategoryListNotifier {
  _FixedCategories(this._items);
  final List<Category> _items;

  @override
  List<Category> build() => _items;
}
