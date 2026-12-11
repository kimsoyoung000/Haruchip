import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:haruchip/core/icons/haruchip_icon_registry.dart';
import 'package:haruchip/core/models/widget_config_model.dart';
import 'package:haruchip/core/services/home_widget_sync_service.dart';
import 'package:haruchip/features/plan/models/plan_item.dart';
import 'package:haruchip/features/plan/providers/plan_provider.dart';
import 'package:haruchip/features/widgets/logic/home_widget_data.dart';
import 'package:haruchip/features/widgets/providers/home_widget_provider.dart';
import 'package:haruchip/features/widgets/screens/home_widget_settings_screen.dart';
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

PlanItem _plan(String id, String title, DateTime date, {DdayDisplayMode mode = DdayDisplayMode.dday}) =>
    PlanItem(id: id, title: title, date: date, categoryKey: 'plan', displayMode: mode);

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
      final s = buildHomeWidgetSnapshot(plans: plans, settings: const HomeWidgetSettings(), now: now);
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
      final chosen = buildHomeWidgetSnapshot(plans: plans, settings: const HomeWidgetSettings(planId: 'far'), now: now);
      expect(chosen.main!.title, '졸업');
      final gone = buildHomeWidgetSnapshot(plans: plans, settings: const HomeWidgetSettings(planId: 'deleted'), now: now);
      expect(gone.main!.title, '오늘 마감');
    });

    test('일정이 없으면 대표 없음 + 빈 목록', () {
      final s = buildHomeWidgetSnapshot(plans: const [], settings: const HomeWidgetSettings(), now: now);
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
          plans: const [], settings: const HomeWidgetSettings(photoKey: 'http://evil/x.jpg'), now: now);
      expect(s.photoKey, isNull, reason: '배경 사진은 샌드박스 file: 키만');
    });

    test('설정 저장 형식 왕복 + 깨진 값은 기본 설정', () {
      const s = HomeWidgetSettings(planId: 'p1', iconKey: 'line_cake', photoKey: 'file:/a.jpg');
      expect(HomeWidgetSettings.fromJsonString(jsonEncode(s.toJson())), s);
      expect(HomeWidgetSettings.fromJsonString('{깨짐'), const HomeWidgetSettings());
    });
  });

  group('HomeWidgetSyncService', () {
    test('하루칩 아이콘은 PNG 로 렌더링, 사진은 샌드박스 경로 그대로, 같은 내용은 다시 안 보냄', () async {
      final bridge = _FakeBridge();
      final service = HomeWidgetSyncService(
        bridge: bridge,
        resolvePhoto: (key) async => key == 'file:/sandbox/bg.jpg' ? File('/sandbox/bg.jpg') : null,
      );
      final snap = buildHomeWidgetSnapshot(
        plans: [_plan('p', '수능', DateTime(2026, 12, 10))],
        settings: const HomeWidgetSettings(iconKey: 'simple_heart', photoKey: 'file:/sandbox/bg.jpg'),
        now: now,
      );

      await service.push(snap);
      expect(bridge.saved[HomeWidgetKeys.title], '수능');
      expect(bridge.saved[HomeWidgetKeys.date], '2026-12-10');
      expect(bridge.saved[HomeWidgetKeys.photoPath], File('/sandbox/bg.jpg').path);
      expect(bridge.rendered, [HaruChipIconRegistry.getAssetPath('simple_heart')]);
      expect(bridge.updates, 1);

      await service.push(snap);
      expect(bridge.updates, 1, reason: '같은 내용이면 위젯을 다시 그리지 않음');

      final photoIcon = buildHomeWidgetSnapshot(
        plans: [_plan('p', '수능', DateTime(2026, 12, 10))],
        settings: const HomeWidgetSettings(iconKey: 'file:/sandbox/bg.jpg'),
        now: now,
      );
      await service.push(photoIcon);
      expect(bridge.saved[HomeWidgetKeys.iconPath], File('/sandbox/bg.jpg').path);
      expect(bridge.saved[HomeWidgetKeys.photoPath], isNull);
      expect(bridge.rendered, hasLength(1), reason: '사진 아이콘은 렌더링하지 않음');
      expect(bridge.updates, 2);
    });

    test('샌드박스 밖 사진(검증 실패)은 경로를 넘기지 않는다', () async {
      final bridge = _FakeBridge();
      final service = HomeWidgetSyncService(bridge: bridge, resolvePhoto: (_) async => null);
      await service.push(buildHomeWidgetSnapshot(
        plans: const [],
        settings: const HomeWidgetSettings(iconKey: 'file:/etc/hosts', photoKey: 'file:/etc/hosts'),
        now: now,
      ));
      expect(bridge.saved[HomeWidgetKeys.iconPath], isNull);
      expect(bridge.saved[HomeWidgetKeys.photoPath], isNull);
      expect(bridge.saved[HomeWidgetKeys.title], isNull);
    });

    test('플러그인이 없는 환경(데스크톱·테스트)에서도 예외 없이 넘어간다', () async {
      final service = HomeWidgetSyncService(); // 실제 플러그인 — 테스트 환경엔 채널 없음
      await service.push(buildHomeWidgetSnapshot(plans: const [], settings: const HomeWidgetSettings(), now: now));
    });
  });

  group('HomeWidgetSettingsScreen', () {
    testWidgets('D-Day 선택·아이콘 기본값 복원이 기기 저장소에 저장되고 미리보기에 반영된다', (tester) async {
      final base = InMemoryLocalStore();
      final container = ProviderContainer(overrides: [
        baseLocalStoreProvider.overrideWithValue(base),
        planListProvider.overrideWith(() => _FixedPlans([
              _plan('a', '기말고사', DateTime.now().add(const Duration(days: 3))),
              _plan('b', '여행', DateTime.now().add(const Duration(days: 30))),
            ])),
      ]);
      addTearDown(container.dispose);

      await tester.pumpWidget(UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(home: HomeWidgetSettingsScreen()),
      ));
      await tester.pumpAndSettle();

      // 자동 → 가장 가까운 '기말고사'
      expect(find.descendant(of: find.byKey(const Key('widget-preview')), matching: find.text('기말고사')), findsOneWidget);
      expect(find.descendant(of: find.byKey(const Key('widget-preview')), matching: find.text('D-3')), findsOneWidget);

      await tester.tap(find.byKey(const Key('widget-plan-b')));
      await tester.pumpAndSettle();
      expect(find.descendant(of: find.byKey(const Key('widget-preview')), matching: find.text('여행')), findsOneWidget);
      expect(HomeWidgetSettings.fromJsonString(base.readString(kHomeWidgetSettingsKey)).planId, 'b');

      // 계정 동기화 키 목록에 들어가지 않는다 (사진 경로는 기기 전용)
      expect(LocalStoreKeys.all, isNot(contains(kHomeWidgetSettingsKey)));

      await container.read(homeWidgetSettingsProvider.notifier).setIcon('line_cake');
      await tester.pumpAndSettle();
      expect(find.text('기본'), findsOneWidget);
      await tester.tap(find.text('기본'));
      await tester.pumpAndSettle();
      expect(container.read(homeWidgetSettingsProvider).iconKey, isNull);
    });

    testWidgets('무료 테마 적용·미리보기 탭 전환·유료 테마 클라이언트 잠금해제 차단이 정상 동작한다',
        (tester) async {
      final base = InMemoryLocalStore();
      final container = ProviderContainer(overrides: [
        baseLocalStoreProvider.overrideWithValue(base),
        planListProvider.overrideWith(() => _FixedPlans([
              _plan('a', '기말고사', DateTime.now().add(const Duration(days: 5))),
              _plan('b', '제주도 여행', DateTime.now().add(const Duration(days: 20))),
            ])),
      ]);
      addTearDown(container.dispose);

      await tester.pumpWidget(UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(home: HomeWidgetSettingsScreen()),
      ));
      await tester.pumpAndSettle();

      // 투명 유리 무료 테마 적용 (스크롤 후 화면 중앙으로 노출)
      final glassThemeFinder = find.byKey(const Key('widget-theme-haruchip_glass'));
      await tester.scrollUntilVisible(
        glassThemeFinder,
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.ensureVisible(glassThemeFinder);
      await tester.pumpAndSettle();
      await tester.tap(glassThemeFinder);
      await tester.pumpAndSettle();
      expect(
        container.read(homeWidgetSettingsProvider).themeConfig.themeId,
        'haruchip_glass',
      );
      expect(
        container.read(homeWidgetSettingsProvider).themeConfig.backgroundColorHex,
        '#4DFFFFFF',
      );

      // 상단 미리보기 탭 영역으로 스크롤 복귀 후 4x2 다가오는 일정 미리보기 탭 전환
      final listTabFinder = find.text('일정 4x2');
      await tester.scrollUntilVisible(
        listTabFinder,
        -200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.ensureVisible(listTabFinder);
      await tester.pumpAndSettle();
      await tester.tap(listTabFinder);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('widget-list-preview')), findsOneWidget);
      expect(
        find.descendant(
          of: find.byKey(const Key('widget-list-preview')),
          matching: find.text('기말고사'),
        ),
        findsOneWidget,
      );

      // 잠금화면 미니 미리보기 탭 전환
      await tester.tap(find.text('잠금화면'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('widget-lockscreen-preview')), findsOneWidget);

      // 유료 테마는 로컬 저장소 검증 시 클라이언트에서 임의 잠금 해제되지 않음
      const repo = LocalWidgetThemeRepository();
      final verifyResult = await repo.verifyAndUnlockPurchase(
        const WidgetThemePurchaseVerificationRequest(
          themeId: 'premium_polaroid_film',
          platform: 'ios',
          storeProductId: 'com.haruchip.widget.theme.polaroid_film',
          receiptOrPurchaseToken: 'fake-client-token',
        ),
      );
      expect(verifyResult.verified, isFalse);
    });
  });

  group('WidgetThemeConfig & syncAll 통합 페이로드', () {
    test('WidgetThemeConfig JSON 왕복 직렬화 및 잘못된 값 방어', () {
      const cfg = WidgetThemeConfig(
        widgetType: WidgetTypes.pinnedDday,
        pinnedItemId: 'couple:together',
        pinnedCategoryId: 'cat-couple',
        themeId: 'haruchip_warm_cream',
        isPremiumTheme: false,
        backgroundType: WidgetBackgroundTypes.solid,
        backgroundColorHex: '#FBF9F5',
        textColorHex: '#292524',
        accentColorHex: '#92400E',
        fontStyleKey: 'serif',
        showDate: false,
      );
      final restored = WidgetThemeConfig.fromJsonString(cfg.toJsonString());
      expect(restored, cfg);
      expect(WidgetThemeConfig.fromJsonString('invalid-json'), WidgetThemeConfig.defaultConfig);
    });

    test('syncAll은 pinned_dday_payload·upcoming_list_payload·all_ddays_payload를 모두 동기화한다',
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
        plans: [_plan('p1', '기말고사', DateTime(2026, 12, 10))],
        settings: const HomeWidgetSettings(
          planId: 'couple:together',
          photoKey: 'file:/sandbox/widget_bg.jpg',
        ),
        now: now,
      );

      await service.syncAll(payload);

      final pinnedDecoded =
          jsonDecode(bridge.saved[HomeWidgetKeys.pinnedDdayPayload]!) as Map<String, dynamic>;
      expect((pinnedDecoded['item'] as Map)['title'], '우리 함께한 지');
      expect((pinnedDecoded['item'] as Map)['ddayText'], '1352일');
      expect((pinnedDecoded['theme'] as Map)['backgroundType'], 'photo');

      final upcomingDecoded =
          jsonDecode(bridge.saved[HomeWidgetKeys.upcomingListPayload]!) as Map<String, dynamic>;
      expect((upcomingDecoded['items'] as List).length, 1);
      expect(((upcomingDecoded['items'] as List).first as Map)['title'], '부산 여행');

      final allDecoded =
          jsonDecode(bridge.saved[HomeWidgetKeys.allDdaysPayload]!) as List<dynamic>;
      expect(allDecoded.length, 2);
      expect(bridge.updates, 1);

      // 동일 페이로드는 중복 전송하지 않음
      await service.syncAll(payload);
      expect(bridge.updates, 1);
    });
  });
}

class _FixedPlans extends PlanListNotifier {
  _FixedPlans(this._items);
  final List<PlanItem> _items;

  @override
  List<PlanItem> build() => _items;
}
