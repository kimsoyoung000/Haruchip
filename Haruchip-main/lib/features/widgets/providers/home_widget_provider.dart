import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/models/widget_config_model.dart';
import '../../../core/services/home_widget_sync_service.dart';
import '../../../services/storage/user_session.dart';
import '../../categories/models/baby_profile.dart';
import '../../categories/models/birthday_profile.dart';
import '../../categories/models/category.dart';
import '../../categories/models/pet_profile.dart';
import '../../categories/providers/category_provider.dart';
import '../../couple/providers/couple_provider.dart';
import '../../hobby/providers/hobby_provider.dart';
import '../../home/widgets/category_summary_dashboard_card.dart';
import '../../military/providers/military_provider.dart';
import '../../plan/models/plan_item.dart';
import '../../plan/providers/plan_provider.dart';
import '../../professional/models/goal_model.dart';
import '../../travel/providers/travel_provider.dart';
import '../../wedding/providers/wedding_provider.dart';
import '../logic/home_widget_data.dart';

/// 기기 전용 저장 키 — `LocalStoreKeys.all` 에 넣지 않고 계정 범위 저장소도 쓰지 않는다
/// (사진 파일 경로는 이 기기에서만 의미가 있으므로 서버에 올리지 않는다).
const kHomeWidgetSettingsKey = 'haruchip.device.homeWidget.v1';

/// 위젯 테마 카탈로그 및 유료 테마 권한 저장소 프로바이더.
/// 추후 서버 카탈로그/인앱결제 영수증 검증 구현체로 DI 교체 가능.
final widgetThemeRepositoryProvider = Provider<WidgetThemeRepository>(
  (ref) => const LocalWidgetThemeRepository(),
);

/// 위젯 테마 프리셋 카탈로그
final widgetThemePresetsProvider = Provider<List<WidgetThemePreset>>(
  (ref) => ref.watch(widgetThemeRepositoryProvider).getPresetCatalogSync(),
);

final homeWidgetSettingsProvider =
    NotifierProvider<HomeWidgetSettingsNotifier, HomeWidgetSettings>(
  HomeWidgetSettingsNotifier.new,
);

class HomeWidgetSettingsNotifier extends Notifier<HomeWidgetSettings> {
  @override
  HomeWidgetSettings build() => HomeWidgetSettings.fromJsonString(
        ref.watch(baseLocalStoreProvider).readString(kHomeWidgetSettingsKey),
      );

  Future<void> _save(HomeWidgetSettings next) async {
    state = next;
    final store = ref.read(baseLocalStoreProvider);
    final json = next.toJson();
    if (json.isEmpty) {
      await store.remove(kHomeWidgetSettingsKey);
    } else {
      await store.writeString(kHomeWidgetSettingsKey, jsonEncode(json));
    }
  }

  /// null = 가장 가까운 D-Day 자동
  Future<void> selectPlan(String? planId) => _save(
        planId == null
            ? state.copyWith(
                clearPlan: true,
                themeConfig: state.themeConfig.copyWith(
                  clearPinnedItemId: true,
                  clearPinnedCategoryId: true,
                ),
              )
            : state.copyWith(
                planId: planId,
                themeConfig: state.themeConfig.copyWith(pinnedItemId: planId),
              ),
      );

  /// 고정할 D-Day 항목 + 카테고리 ID를 함께 선택
  Future<void> selectPinnedItem({
    String? itemId,
    String? categoryId,
  }) =>
      _save(
        itemId == null
            ? state.copyWith(
                clearPlan: true,
                themeConfig: state.themeConfig.copyWith(
                  clearPinnedItemId: true,
                  clearPinnedCategoryId: true,
                ),
              )
            : state.copyWith(
                planId: itemId,
                themeConfig: state.themeConfig.copyWith(
                  pinnedItemId: itemId,
                  pinnedCategoryId: categoryId,
                  clearPinnedCategoryId: categoryId == null,
                ),
              ),
      );

  Future<void> setIcon(String? iconKey) => _save(
        iconKey == null
            ? state.copyWith(clearIcon: true)
            : state.copyWith(iconKey: iconKey),
      );

  Future<void> setPhoto(String? photoKey) => _save(
        photoKey == null
            ? state.copyWith(
                clearPhoto: true,
                themeConfig: state.themeConfig.copyWith(
                  clearBackgroundImagePath: true,
                  backgroundType: WidgetBackgroundTypes.solid,
                ),
              )
            : state.copyWith(
                photoKey: photoKey,
                themeConfig: state.themeConfig.copyWith(
                  backgroundType: WidgetBackgroundTypes.photo,
                  backgroundImagePath: photoKey,
                ),
              ),
      );

  /// 무료/잠금해제된 테마 프리셋 적용 (배경 사진이 켜져 있었다면 단색 테마로 전환)
  Future<void> applyThemePreset(WidgetThemePreset preset) async {
    final nextTheme = preset.config.copyWith(
      widgetType: state.themeConfig.widgetType,
      pinnedItemId: state.planId ?? state.themeConfig.pinnedItemId,
      pinnedCategoryId: state.themeConfig.pinnedCategoryId,
      showDate: state.themeConfig.showDate,
      clearBackgroundImagePath: true,
    );
    await _save(
      state.copyWith(
        clearPhoto: true,
        themeConfig: nextTheme,
      ),
    );
  }

  Future<void> setShowDate(bool showDate) => _save(
        state.copyWith(
          themeConfig: state.themeConfig.copyWith(showDate: showDate),
        ),
      );

  Future<void> updateThemeConfig(WidgetThemeConfig config) =>
      _save(state.copyWith(themeConfig: config));
}

/// 지금 위젯에 보여야 할 내용(기존 호환 스냅샷) — 일정·설정이 바뀌면 다시 계산된다.
final homeWidgetSnapshotProvider = Provider<HomeWidgetSnapshot>((ref) {
  return buildHomeWidgetSnapshot(
    plans: ref.watch(planListProvider),
    settings: ref.watch(homeWidgetSettingsProvider),
    now: DateTime.now(),
  );
});

/// 앱 내 모든 활성 카테고리(커플·아기·군대·여행·목표·취미·웨딩·일반 일정 등)의
/// D-Day 항목을 단일 [WidgetDdayItem] 배열로 집계하는 프로바이더.
final allActiveWidgetDdaysProvider = Provider<List<WidgetDdayItem>>((ref) {
  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  final categories =
      ref.watch(categoryListProvider).where((c) => !c.isDeleted).toList();
  final plans = ref.watch(planListProvider);
  final couple = ref.watch(coupleProvider);
  final totalCoupleDays = ref.watch(totalDaysTogetherProvider);
  final military = ref.watch(militaryServiceProvider);
  final trips = ref.watch(travelTripListProvider);
  final hobbies = ref.watch(hobbyListProvider);
  final hobbySchedules = ref.watch(hobbyScheduleListProvider);
  final weddingItems = ref.watch(weddingListProvider);

  Category? findCategory(String key) {
    for (final c in categories) {
      if (c.categoryKey == key || c.id == key) return c;
    }
    return null;
  }

  String accentHexFor(String key, Category? cat) {
    if (cat != null && cat.colorHex.isNotEmpty) {
      try {
        final palette =
            CategoryThemePalette.fromSeedColor(colorFromHex(cat.colorHex));
        return colorToHex(palette.primary);
      } catch (_) {}
    }
    final palette = CategoryThemePalette.forCategoryKey(key);
    return colorToHex(palette.primary);
  }

  String categoryLabelFor(String key, Category? cat) {
    if (cat != null && cat.name.trim().isNotEmpty) return cat.name.trim();
    switch (key) {
      case 'couple':
        return '커플';
      case 'baby':
        return '아기';
      case 'military':
        return '군대';
      case 'travel':
        return '여행';
      case 'goal':
        return '목표';
      case 'hobby':
        return '취미';
      case 'wedding':
        return '웨딩';
      case 'exam':
      case 'study':
        return '시험';
      case 'birthday':
        return '생일';
      case 'pet':
        return '반려동물';
      case 'fandom':
        return '덕질';
      default:
        return '일정';
    }
  }

  final items = <WidgetDdayItem>[];
  final seenIds = <String>{};

  void addIfNew(WidgetDdayItem item) {
    if (seenIds.add(item.id)) {
      items.add(item);
    }
  }

  // 1. 일반/카테고리 PlanItem 목록 (다가오는 D-Day 및 카운트업)
  for (final plan in plans) {
    final isCountUp = plan.displayMode == DdayDisplayMode.daysCount;
    final day = DateTime(plan.date.year, plan.date.month, plan.date.day);
    if (!isCountUp && day.isBefore(today)) continue;

    final cat = findCategory(plan.categoryKey);
    final title = plan.title.trim().isEmpty ? '이름 없는 일정' : plan.title.trim();
    addIfNew(
      WidgetDdayItem(
        id: plan.id,
        categoryId: cat?.id ?? plan.categoryKey,
        categoryKey: plan.categoryKey,
        categoryName: categoryLabelFor(plan.categoryKey, cat),
        title: title,
        targetDateIso: formatIsoDate(day),
        ddayText: computeWidgetDdayText(
          targetDate: day,
          now: now,
          isCountUp: isCountUp,
        ),
        isCountUp: isCountUp,
        accentColorHex: accentHexFor(plan.categoryKey, cat),
        iconKey: cat?.emoji,
      ),
    );
  }

  // 2. 커플 (함께한 지 N일째) — 커플 카테고리가 활성화된 경우
  final coupleCat = findCategory('couple');
  if (coupleCat != null) {
    final safeDays = (totalCoupleDays < 0 ? 0 : totalCoupleDays) + 1;
    addIfNew(
      WidgetDdayItem(
        id: 'couple:together',
        categoryId: coupleCat.id,
        categoryKey: 'couple',
        categoryName: categoryLabelFor('couple', coupleCat),
        title: couple.partnerName.trim().isEmpty
            ? '우리 함께한 지'
            : '${couple.partnerName}과 함께한 지',
        targetDateIso: formatIsoDate(couple.startDate),
        ddayText: '$safeDays일',
        isCountUp: true,
        accentColorHex: accentHexFor('couple', coupleCat),
        iconKey: coupleCat.emoji,
      ),
    );
  }

  // 3. 군대 (전역일 D-Day) — 군대 카테고리가 활성화된 경우
  final militaryCat = findCategory('military');
  if (militaryCat != null) {
    final discharge = military.effectiveDischargeDate;
    final d = DateTime(discharge.year, discharge.month, discharge.day);
    addIfNew(
      WidgetDdayItem(
        id: 'military:discharge',
        categoryId: militaryCat.id,
        categoryKey: 'military',
        categoryName: categoryLabelFor('military', militaryCat),
        title: military.soldierName.trim().isEmpty
            ? '전역일'
            : '${military.soldierName} 전역일',
        targetDateIso: formatIsoDate(d),
        ddayText: computeWidgetDdayText(
          targetDate: d,
          now: now,
          isCountUp: false,
        ),
        isCountUp: false,
        accentColorHex: accentHexFor('military', militaryCat),
        iconKey: militaryCat.emoji,
      ),
    );
  }

  // 4. 아기 / 목표 / 생일 / 반려동물 (카테고리 metadata 기반)
  for (final cat in categories) {
    if (cat.categoryKey == 'baby' && cat.metadata?['babyProfile'] is Map) {
      try {
        final baby = BabyProfile.fromJson(
          Map<String, dynamic>.from(cat.metadata!['babyProfile'] as Map),
        );
        final birth = DateTime(
          baby.birthDate.year,
          baby.birthDate.month,
          baby.birthDate.day,
        );
        final isUpcoming = birth.isAfter(today);
        addIfNew(
          WidgetDdayItem(
            id: 'baby:${cat.id}',
            categoryId: cat.id,
            categoryKey: 'baby',
            categoryName: cat.name,
            title: isUpcoming ? '${baby.name} 출생 예정일' : '${baby.name} 태어난 지',
            targetDateIso: formatIsoDate(birth),
            ddayText: computeWidgetDdayText(
              targetDate: birth,
              now: now,
              isCountUp: !isUpcoming,
            ),
            isCountUp: !isUpcoming,
            accentColorHex: accentHexFor('baby', cat),
            iconKey: cat.emoji,
          ),
        );
      } catch (_) {}
    } else if (cat.categoryKey == 'goal' && cat.metadata?['goals'] is List) {
      for (final raw in cat.metadata!['goals'] as List) {
        try {
          final goal = GoalItem.fromJson(Map<String, dynamic>.from(raw as Map));
          if (goal.isCompleted || goal.isArchived || goal.deadline == null) {
            continue;
          }
          final d = DateTime(
            goal.deadline!.year,
            goal.deadline!.month,
            goal.deadline!.day,
          );
          if (d.isBefore(today)) continue;
          addIfNew(
            WidgetDdayItem(
              id: 'goal:${goal.id}',
              categoryId: cat.id,
              categoryKey: 'goal',
              categoryName: cat.name,
              title: goal.title,
              targetDateIso: formatIsoDate(d),
              ddayText: computeWidgetDdayText(
                targetDate: d,
                now: now,
                isCountUp: false,
              ),
              isCountUp: false,
              accentColorHex: accentHexFor('goal', cat),
              iconKey: cat.emoji,
            ),
          );
        } catch (_) {}
      }
    } else if (cat.categoryKey == 'birthday' &&
        cat.metadata?['friends'] is List) {
      for (final raw in cat.metadata!['friends'] as List) {
        try {
          final friend = BirthdayProfile.fromJson(
            Map<String, dynamic>.from(raw as Map),
          );
          final nextBday = friend.nextBirthdayDate(today);
          addIfNew(
            WidgetDdayItem(
              id: 'birthday:${friend.id}',
              categoryId: cat.id,
              categoryKey: 'birthday',
              categoryName: cat.name,
              title: '${friend.name} 생일',
              targetDateIso: formatIsoDate(nextBday),
              ddayText: computeWidgetDdayText(
                targetDate: nextBday,
                now: now,
                isCountUp: false,
              ),
              isCountUp: false,
              accentColorHex: accentHexFor('birthday', cat),
              iconKey: cat.emoji,
            ),
          );
        } catch (_) {}
      }
    } else if (cat.categoryKey == 'pet' && cat.metadata?['pets'] is List) {
      for (final raw in cat.metadata!['pets'] as List) {
        try {
          final pet = PetProfile.fromJson(
            Map<String, dynamic>.from(raw as Map),
          );
          final baseDate = pet.adoptionDate;
          addIfNew(
            WidgetDdayItem(
              id: 'pet:${pet.id}',
              categoryId: cat.id,
              categoryKey: 'pet',
              categoryName: cat.name,
              title: '${pet.name} 함께한 지',
              targetDateIso: formatIsoDate(baseDate),
              ddayText: '${pet.daysTogether}일',
              isCountUp: true,
              accentColorHex: accentHexFor('pet', cat),
              iconKey: cat.emoji,
            ),
          );
        } catch (_) {}
      }
    }
  }

  // 5. 여행 (다가오는 여행 D-Day)
  final travelCat = findCategory('travel');
  if (travelCat != null) {
    for (final trip in trips) {
      final d = DateTime(
        trip.startDate.year,
        trip.startDate.month,
        trip.startDate.day,
      );
      if (d.isBefore(today)) continue;
      addIfNew(
        WidgetDdayItem(
          id: 'trip:${trip.id}',
          categoryId: travelCat.id,
          categoryKey: 'travel',
          categoryName: categoryLabelFor('travel', travelCat),
          title: trip.destination,
          targetDateIso: formatIsoDate(d),
          ddayText: computeWidgetDdayText(
            targetDate: d,
            now: now,
            isCountUp: false,
          ),
          isCountUp: false,
          accentColorHex: accentHexFor('travel', travelCat),
          iconKey: travelCat.emoji,
        ),
      );
    }
  }

  // 6. 취미 (다가오는 미완료 취미 일정)
  final hobbyCat = findCategory('hobby');
  if (hobbyCat != null) {
    final hobbyMap = {for (final h in hobbies) h.id: h};
    for (final sched in hobbySchedules) {
      if (sched.isCompleted) continue;
      final d = DateTime(sched.date.year, sched.date.month, sched.date.day);
      if (d.isBefore(today)) continue;
      final hobbyName = hobbyMap[sched.hobbyId]?.name;
      final label = (hobbyName != null && hobbyName.isNotEmpty)
          ? '$hobbyName · ${sched.title}'
          : sched.title;
      addIfNew(
        WidgetDdayItem(
          id: 'hobby:${sched.id}',
          categoryId: hobbyCat.id,
          categoryKey: 'hobby',
          categoryName: categoryLabelFor('hobby', hobbyCat),
          title: label,
          targetDateIso: formatIsoDate(d),
          ddayText: computeWidgetDdayText(
            targetDate: d,
            now: now,
            isCountUp: false,
          ),
          isCountUp: false,
          accentColorHex: accentHexFor('hobby', hobbyCat),
          iconKey: hobbyCat.emoji,
        ),
      );
    }
  }

  // 7. 웨딩 (날짜가 정해진 미완료 웨딩 마일스톤)
  final weddingCat = findCategory('wedding');
  if (weddingCat != null) {
    for (final item in weddingItems) {
      if (item.isCompleted || item.targetDate == null) continue;
      final d = DateTime(
        item.targetDate!.year,
        item.targetDate!.month,
        item.targetDate!.day,
      );
      if (d.isBefore(today)) continue;
      addIfNew(
        WidgetDdayItem(
          id: 'wedding:${item.id}',
          categoryId: weddingCat.id,
          categoryKey: 'wedding',
          categoryName: categoryLabelFor('wedding', weddingCat),
          title: item.title,
          targetDateIso: formatIsoDate(d),
          ddayText: computeWidgetDdayText(
            targetDate: d,
            now: now,
            isCountUp: false,
          ),
          isCountUp: false,
          accentColorHex: accentHexFor('wedding', weddingCat),
          iconKey: weddingCat.emoji,
        ),
      );
    }
  }

  return items;
});

/// 네이티브 위젯 동기화용 통합 페이로드 프로바이더.
/// 일정·카테고리·사진·위젯 테마 설정이 바뀔 때마다 자동 재계산되어
/// [HomeWidgetSyncService.syncAll]로 안전하게 전달된다.
final homeWidgetSyncPayloadProvider = Provider<HomeWidgetSyncPayload>((ref) {
  return buildHomeWidgetSyncPayload(
    allDdays: ref.watch(allActiveWidgetDdaysProvider),
    plans: ref.watch(planListProvider),
    settings: ref.watch(homeWidgetSettingsProvider),
    now: DateTime.now(),
  );
});
