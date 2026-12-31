import 'dart:convert';
import 'dart:io' show Platform;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/icons/haruchip_icon_registry.dart';
import '../../../core/models/widget_config_model.dart';
import '../../../core/services/home_widget_sync_service.dart';
import '../../../core/theme/category_theme_tokens.dart';
import '../../../services/storage/user_session.dart';
import '../../calendar/providers/calendar_provider.dart';
import '../../calendar/providers/schedule_room_provider.dart';
import '../../categories/logic/fandom_schedule_builder.dart';
import '../../categories/models/baby_profile.dart';
import '../../categories/models/birthday_profile.dart';
import '../../categories/models/category.dart';
import '../../categories/models/fandom_profile.dart';
import '../../categories/models/pet_profile.dart';
import '../../categories/providers/category_provider.dart';
import '../../couple/providers/couple_provider.dart';
import '../../hobby/providers/hobby_provider.dart';
import '../../military/providers/military_provider.dart';
import '../../plan/models/plan_item.dart';
import '../../plan/providers/plan_provider.dart';
import '../../professional/models/goal_model.dart';
import '../../travel/providers/travel_provider.dart';
import '../../wedding/providers/wedding_extras_provider.dart';
import '../../wedding/providers/wedding_provider.dart';
import '../logic/home_widget_data.dart';

/// 기기 전용 저장 키 — `LocalStoreKeys.all` 에 넣지 않고 계정 범위 저장소도 쓰지 않는다
/// (사진 파일 경로는 이 기기에서만 의미가 있으므로 서버에 올리지 않는다).
const kHomeWidgetSettingsKey = 'haruchip.device.homeWidget.v1';

/// 위젯 테마 카탈로그 및 유료 테마 권한 저장소 프로바이더.
final widgetThemeRepositoryProvider = Provider<WidgetThemeRepository>(
  (ref) => const LocalWidgetThemeRepository(),
);

/// 위젯 테마 프리셋 카탈로그
final widgetThemePresetsProvider = Provider<List<WidgetThemePreset>>(
  (ref) => ref.watch(widgetThemeRepositoryProvider).getPresetCatalogSync(),
);

/// 위젯 보유/잠금 권한 및 갤러리 카탈로그 저장소 프로바이더
final widgetEntitlementRepositoryProvider =
    Provider<WidgetEntitlementRepository>(
  (ref) => const LocalWidgetEntitlementRepository(),
);

/// 위젯 갤러리 카탈로그 목록 (보유 무료 6종 + 추후 스토어 위젯)
final widgetCatalogProvider = Provider<List<WidgetCatalogItem>>(
  (ref) => ref.watch(widgetEntitlementRepositoryProvider).getWidgetCatalogSync(),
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

  HomeWidgetSettings _syncStyleAndTheme(
    WidgetStyleConfig nextStyle, {
    String? photoKey,
    bool clearPhoto = false,
  }) {
    final nextTheme = nextStyle.toThemeConfig(
      widgetType: state.themeConfig.widgetType,
      pinnedItemId: state.planId ?? state.themeConfig.pinnedItemId,
      pinnedCategoryId: state.themeConfig.pinnedCategoryId,
    );
    return state.copyWith(
      photoKey: photoKey,
      clearPhoto: clearPhoto,
      styleConfig: nextStyle,
      themeConfig: nextTheme,
    );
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

  Future<void> setPhoto(String? photoKey) async {
    if (photoKey == null) {
      final prevPreset =
          state.effectiveStyle.themePreset == WidgetThemePresetKeys.photo
              ? WidgetThemePresetKeys.white
              : state.effectiveStyle.themePreset;
      final nextStyle = state.effectiveStyle.copyWith(
        themePreset: prevPreset,
        clearBackgroundImagePath: true,
      );
      await _save(_syncStyleAndTheme(nextStyle, clearPhoto: true));
    } else {
      final nextStyle = state.effectiveStyle.copyWith(
        themePreset: WidgetThemePresetKeys.photo,
        backgroundImagePath: photoKey,
        opacity: state.effectiveStyle.themePreset == WidgetThemePresetKeys.photo
            ? state.effectiveStyle.opacity
            : 0.45,
      );
      await _save(_syncStyleAndTheme(nextStyle, photoKey: photoKey));
    }
  }

  /// 무료/잠금해제된 테마 프리셋 적용
  Future<void> applyThemePreset(WidgetThemePreset preset) async {
    final double nextOpacity;
    if (preset.themePresetKey == state.effectiveStyle.themePreset) {
      nextOpacity = state.effectiveStyle.opacity;
    } else if (preset.themePresetKey == WidgetThemePresetKeys.glass) {
      nextOpacity = 0.55;
    } else if (preset.themePresetKey == WidgetThemePresetKeys.categoryPhoto ||
        preset.themePresetKey == WidgetThemePresetKeys.photo) {
      nextOpacity = 0.45;
    } else {
      nextOpacity = 1.0;
    }

    final nextStyle = state.effectiveStyle.copyWith(
      themePreset: preset.themePresetKey,
      accentColorHex: preset.config.accentColorHex,
      opacity: nextOpacity,
      clearBackgroundImagePath: true,
    );
    final nextTheme = preset.config.copyWith(
      widgetType: state.themeConfig.widgetType,
      pinnedItemId: state.planId ?? state.themeConfig.pinnedItemId,
      pinnedCategoryId: state.themeConfig.pinnedCategoryId,
      showDate: nextStyle.showDate,
      opacity: nextStyle.opacity,
      textColorMode: nextStyle.textColorMode,
      customTextColorHex: nextStyle.customTextColorHex,
      myEventsOnly: nextStyle.myEventsOnly,
      customTitle: nextStyle.customTitle,
      clearCustomTitle: nextStyle.customTitle == null,
      clearBackgroundImagePath: true,
    );
    await _save(
      state.copyWith(
        clearPhoto: true,
        styleConfig: nextStyle,
        themeConfig: nextTheme,
      ),
    );
  }

  /// 스타일 프리셋 키 직접 전환 (`white` | `black` | `glass` | `photo`)
  Future<void> setThemePresetKey(String presetKey) async {
    final normalized = WidgetThemePresetKeys.normalize(presetKey);
    if (normalized == WidgetThemePresetKeys.photo) {
      if (state.photoKey != null) {
        final nextStyle = state.effectiveStyle.copyWith(
          themePreset: WidgetThemePresetKeys.photo,
          backgroundImagePath: state.photoKey,
        );
        await _save(_syncStyleAndTheme(nextStyle));
      }
      return;
    }
    final nextStyle = state.effectiveStyle.copyWith(
      themePreset: normalized,
      clearBackgroundImagePath: true,
    );
    await _save(_syncStyleAndTheme(nextStyle, clearPhoto: true));
  }

  /// 투명도(글래스) 또는 어둡기(사진 배경) 슬라이더 저장
  Future<void> setOpacity(double opacity) async {
    final nextStyle = state.effectiveStyle.copyWith(opacity: opacity);
    await _save(_syncStyleAndTheme(nextStyle));
  }

  /// 글자색 모드(`auto` | `white` | `black` | `accent`) 및 포인트 컬러 저장
  Future<void> setTextColorMode(
    String mode, {
    String? customTextColorHex,
  }) async {
    final nextStyle = state.effectiveStyle.copyWith(
      textColorMode: WidgetTextColorModes.normalize(mode),
      customTextColorHex: customTextColorHex,
    );
    await _save(_syncStyleAndTheme(nextStyle));
  }

  /// 위젯 표시 커스텀 제목 저장 (이모지 지원, 빈 문자열이면 해제)
  Future<void> setCustomTitle(String? rawTitle) async {
    final trimmed = rawTitle?.trim() ?? '';
    final nextStyle = trimmed.isEmpty
        ? state.effectiveStyle.copyWith(clearCustomTitle: true)
        : state.effectiveStyle.copyWith(customTitle: trimmed);
    await _save(_syncStyleAndTheme(nextStyle));
  }

  /// 공통 필터: 내 일정만 보기 토글 저장
  Future<void> setMyEventsOnly(bool myEventsOnly) async {
    final nextStyle = state.effectiveStyle.copyWith(myEventsOnly: myEventsOnly);
    await _save(_syncStyleAndTheme(nextStyle));
  }

  Future<void> setShowDate(bool showDate) async {
    final nextStyle = state.effectiveStyle.copyWith(showDate: showDate);
    await _save(_syncStyleAndTheme(nextStyle));
  }

  Future<void> updateThemeConfig(WidgetThemeConfig config) => _save(
        state.copyWith(
          themeConfig: config,
          styleConfig: WidgetStyleConfig.fromThemeConfig(config),
        ),
      );

  /// 초안(Draft) 위젯 설정 전체를 단일 원자 저장으로 반영 (`위젯에 적용` 버튼 전용).
  Future<void> applySettings(HomeWidgetSettings next) => _save(next);

  /// 로그아웃/탈퇴 시 기기 내 위젯 설정을 완전 초기화한다.
  Future<void> resetAll() => _save(const HomeWidgetSettings());

  /// 영구 삭제된 카테고리(또는 소속 일정)를 위젯이 가리키고 있다면 기본 모드(`allDday` / `null`)로 안전 초기화한다.
  Future<void> clearCategoryReferenceIfMatches(
    String categoryId, {
    Set<String> purgedPlanIds = const {},
  }) async {
    if (categoryId.isEmpty && purgedPlanIds.isEmpty) return;
    final style = state.effectiveStyle;
    final matchesStyle =
        categoryId.isNotEmpty && style.selectedCategoryId == categoryId;
    final matchesTheme = categoryId.isNotEmpty &&
        state.themeConfig.pinnedCategoryId == categoryId;
    final matchesPlan = purgedPlanIds.isNotEmpty &&
        ((state.planId != null && purgedPlanIds.contains(state.planId)) ||
            (state.themeConfig.pinnedItemId != null &&
                purgedPlanIds.contains(state.themeConfig.pinnedItemId)));

    WidgetSlotConfig? cleanSlot(WidgetSlotConfig slot) {
      final s = slot.styleConfig;
      final hitCat = categoryId.isNotEmpty && s.selectedCategoryId == categoryId;
      final hitPlan = purgedPlanIds.isNotEmpty &&
          slot.planId != null &&
          purgedPlanIds.contains(slot.planId);
      if (!hitCat && !hitPlan) return null;
      final nextPreset = hitCat &&
              (s.themePreset == WidgetThemePresetKeys.categoryColor ||
                  s.themePreset == WidgetThemePresetKeys.categoryPhoto)
          ? WidgetThemePresetKeys.white
          : s.themePreset;
      final nextMode =
          hitCat && s.displayMode == WidgetDisplayModes.category
              ? WidgetDisplayModes.allDday
              : s.displayMode;
      final nextSlotStyle = hitCat
          ? s.copyWith(
              clearSelectedCategoryId: true,
              clearCategoryBackgroundColorHex: true,
              clearCategoryBorderColorHex: true,
              clearCategoryAccentTextColorHex: true,
              clearCategoryBackgroundPhotoPath: true,
              displayMode: nextMode,
              themePreset: nextPreset,
              opacity: nextPreset == WidgetThemePresetKeys.white
                  ? 1.0
                  : s.opacity,
            )
          : s;
      return slot.copyWith(
        clearPlan: true,
        styleConfig: nextSlotStyle,
      );
    }

    var slotsChanged = false;
    final nextSizeConfigs = <String, WidgetSlotConfig>{};
    for (final e in state.sizeConfigs.entries) {
      final cleaned = cleanSlot(e.value);
      if (cleaned != null) {
        slotsChanged = true;
        nextSizeConfigs[e.key] = cleaned;
      } else {
        nextSizeConfigs[e.key] = e.value;
      }
    }
    final nextInstanceConfigs = <String, WidgetSlotConfig>{};
    for (final e in state.instanceConfigs.entries) {
      final cleaned = cleanSlot(e.value);
      if (cleaned != null) {
        slotsChanged = true;
        nextInstanceConfigs[e.key] = cleaned;
      } else {
        nextInstanceConfigs[e.key] = e.value;
      }
    }

    if (!matchesStyle && !matchesTheme && !matchesPlan && !slotsChanged) return;

    final matchesCategory = matchesStyle || matchesTheme;
    final resetPreset = matchesCategory &&
            (style.themePreset == WidgetThemePresetKeys.categoryColor ||
                style.themePreset == WidgetThemePresetKeys.categoryPhoto)
        ? WidgetThemePresetKeys.white
        : style.themePreset;
    final nextDisplayMode = matchesCategory &&
            style.displayMode == WidgetDisplayModes.category
        ? WidgetDisplayModes.allDday
        : style.displayMode;

    final nextStyle = matchesCategory
        ? style.copyWith(
            clearSelectedCategoryId: true,
            clearCategoryBackgroundColorHex: true,
            clearCategoryBorderColorHex: true,
            clearCategoryAccentTextColorHex: true,
            clearCategoryBackgroundPhotoPath: true,
            displayMode: nextDisplayMode,
            themePreset: resetPreset,
            opacity: resetPreset == WidgetThemePresetKeys.white
                ? 1.0
                : style.opacity,
          )
        : style;
    final nextTheme = nextStyle
        .toThemeConfig(
          widgetType: state.themeConfig.widgetType,
          pinnedItemId: matchesPlan || matchesCategory
              ? null
              : state.themeConfig.pinnedItemId,
          pinnedCategoryId:
              matchesCategory ? null : state.themeConfig.pinnedCategoryId,
        )
        .copyWith(
          clearPinnedItemId: matchesPlan || matchesCategory,
          clearPinnedCategoryId: matchesCategory,
        );
    await _save(
      state.copyWith(
        clearPlan: matchesPlan || matchesCategory,
        styleConfig: nextStyle,
        themeConfig: nextTheme,
        sizeConfigs: slotsChanged
            ? Map<String, WidgetSlotConfig>.unmodifiable(nextSizeConfigs)
            : state.sizeConfigs,
        instanceConfigs: slotsChanged
            ? Map<String, WidgetSlotConfig>.unmodifiable(nextInstanceConfigs)
            : state.instanceConfigs,
      ),
    );
  }
}

/// 지금 위젯에 보여야 할 내용(기존 호환 스냅샷) — 일정·설정이 바뀌면 다시 계산된다.
final homeWidgetSnapshotProvider = Provider<HomeWidgetSnapshot>((ref) {
  return buildHomeWidgetSnapshot(
    plans: ref.watch(planListProvider),
    settings: ref.watch(homeWidgetSettingsProvider),
    now: DateTime.now(),
  );
});

/// 카테고리 3단계 테마 토큰 기반 색상 추출 공용 헬퍼 (위젯 미리보기·배경 연동 공용)
({String cardTintHex, String borderHex, String accentTextHex})
    resolveCategoryWidgetThemeHexes(Category? cat, String fallbackKey) {
  final tokens = cat != null
      ? CategoryThemeTokens.fromCategory(cat)
      : CategoryThemeTokens.forCategoryKey(fallbackKey);
  final explicitBg = cat?.skinTheme?.backgroundColor.trim();
  final cardTintHex = (explicitBg != null && explicitBg.isNotEmpty)
      ? explicitBg
      : colorToHex(tokens.cardTintColor);
  return (
    cardTintHex: cardTintHex,
    borderHex: colorToHex(tokens.borderColor),
    accentTextHex: colorToHex(tokens.accentTextColor),
  );
}

/// 카테고리에 설정된 배경 사진 경로(로컬/URL/DataURI) 추출
String? resolveCategoryBackgroundPhotoKey(Category? cat) {
  if (cat == null) return null;
  if (cat.background.type == BackgroundType.image &&
      cat.background.imageUrl != null &&
      cat.background.imageUrl!.trim().isNotEmpty) {
    return cat.background.imageUrl!.trim();
  }
  final meta = cat.metadata;
  if (meta != null) {
    for (final key in const ['backgroundImageUrl', 'coverImagePath', 'heroImageUrl']) {
      final raw = meta[key];
      if (raw is String && raw.trim().isNotEmpty) return raw.trim();
    }
  }
  return null;
}

/// 앱 내 모든 활성 카테고리(커플·아기·군대·덕질·여행·목표·취미·웨딩·일반 일정 등)의
/// D-Day 항목을 고유 `category_id` 기준으로 완전히 독립 집계하는 프로바이더.
final allActiveWidgetDdaysProvider = Provider<List<WidgetDdayItem>>((ref) {
  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  final allCategories = ref.watch(categoryListProvider);
  final categories = allCategories.where((c) => !c.isDeleted).toList();
  final deletedCategoryIds = {
    for (final c in allCategories)
      if (c.isDeleted) c.id,
  };
  final deletedCategoryKeysOnly = {
    for (final c in allCategories)
      if (c.isDeleted && !categories.any((a) => a.categoryKey == c.categoryKey))
        c.categoryKey,
  };
  final plans = ref.watch(planListProvider);

  final categoryById = <String, Category>{
    for (final c in categories) c.id: c,
  };

  Category? findPrimaryCategoryByKey(String key) {
    for (final c in categories) {
      if (c.categoryKey == key) return c;
    }
    return null;
  }

  Category? findCategoryForPlan(PlanItem plan) {
    final instanceId = plan.categoryInstanceId?.trim();
    if (instanceId != null && instanceId.isNotEmpty) {
      final matched = categoryById[instanceId];
      if (matched != null) return matched;
    }
    return findPrimaryCategoryByKey(plan.categoryKey);
  }

  String iconKeyFor(String key, Category? cat) {
    final skinIcon = cat?.skinTheme?.accentEmoji.trim();
    final raw = (skinIcon != null && skinIcon.isNotEmpty)
        ? skinIcon
        : (cat?.icon.trim() ?? '');
    if (raw.isEmpty) {
      return HaruChipIconRegistry.defaultIconForCategoryKey(key);
    }
    return HaruChipIconRegistry.upgradeLegacyCategoryIcon(key, raw);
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
      case 'routine':
        return '루틴';
      default:
        return '일정';
    }
  }

  final items = <WidgetDdayItem>[];
  final seenIds = <String>{};
  final seenContentKeys = <String>{};

  String normalizeDdayTitle(String raw) =>
      raw.trim().replaceAll(RegExp(r'\s+'), ' ').toLowerCase();

  void addIfNew(WidgetDdayItem item) {
    final contentKey =
        '${item.categoryId}|${normalizeDdayTitle(item.title)}|${item.targetDateIso}|${item.isCountUp}';
    if (seenIds.contains(item.id) || seenContentKeys.contains(contentKey)) {
      return;
    }
    seenIds.add(item.id);
    seenContentKeys.add(contentKey);
    items.add(item);
  }

  // 1. 일반/카테고리 PlanItem 목록 (categoryInstanceId 우선 매칭으로 동일 타입 복수 카테고리 분리)
  for (final plan in plans) {
    final instanceId = plan.categoryInstanceId?.trim();
    if (instanceId != null &&
        instanceId.isNotEmpty &&
        deletedCategoryIds.contains(instanceId)) {
      continue; // 휴지통(Soft Delete)에 보관 중인 카테고리 소속 일정은 위젯에서 제외
    }
    if ((instanceId == null || instanceId.isEmpty) &&
        deletedCategoryKeysOnly.contains(plan.categoryKey)) {
      continue;
    }
    final isCountUp = plan.displayMode == DdayDisplayMode.daysCount;
    final day = DateTime(plan.date.year, plan.date.month, plan.date.day);
    if (!isCountUp && day.isBefore(today)) continue;

    final cat = findCategoryForPlan(plan);
    final themeHexes = resolveCategoryWidgetThemeHexes(cat, plan.categoryKey);
    final title = plan.title.trim().isEmpty ? '이름 없는 일정' : plan.title.trim();
    addIfNew(
      WidgetDdayItem(
        id: plan.id,
        categoryId: cat?.id ?? plan.categoryInstanceId ?? plan.categoryKey,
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
        accentColorHex: themeHexes.accentTextHex,
        iconKey: iconKeyFor(plan.categoryKey, cat),
        categoryBgColorHex: themeHexes.cardTintHex,
        categoryBorderColorHex: themeHexes.borderHex,
        categoryAccentTextColorHex: themeHexes.accentTextHex,
        categoryBgPhotoKey: resolveCategoryBackgroundPhotoKey(cat),
      ),
    );
  }

  // 2. 모든 활성 카테고리를 고유 `cat.id` 기준으로 순회하며 독립 집계
  for (final cat in categories) {
    final themeHexes = resolveCategoryWidgetThemeHexes(cat, cat.categoryKey);
    final iconKey = iconKeyFor(cat.categoryKey, cat);
    final bgPhotoKey = resolveCategoryBackgroundPhotoKey(cat);
    final catName = categoryLabelFor(cat.categoryKey, cat);

    if (cat.categoryKey == 'couple') {
      final couple = ref.watch(coupleByCategoryProvider(cat.id));
      final startDay = DateTime(
        couple.startDate.year,
        couple.startDate.month,
        couple.startDate.day,
      );
      final elapsed = today.difference(startDay).inDays;
      final safeDays = (elapsed < 0 ? 0 : elapsed) + 1;
      final nextMilestone = ((safeDays ~/ 100) + 1) * 100;
      final daysToMilestone = (nextMilestone - safeDays).clamp(0, 100);
      final milestoneProgress = ((safeDays % 100) / 100.0).clamp(0.0, 1.0);
      final partnerName = couple.partnerName.trim();
      addIfNew(
        WidgetDdayItem(
          id: 'couple:${cat.id}:together',
          categoryId: cat.id,
          categoryKey: 'couple',
          categoryName: catName,
          title: partnerName.isEmpty
              ? '함께한 날'
              : '${attachKoreanWaGwa(partnerName)} 함께한 날',
          targetDateIso: formatIsoDate(startDay),
          ddayText: '$safeDays일',
          isCountUp: true,
          accentColorHex: themeHexes.accentTextHex,
          iconKey: iconKey,
          categoryBgColorHex: themeHexes.cardTintHex,
          categoryBorderColorHex: themeHexes.borderHex,
          categoryAccentTextColorHex: themeHexes.accentTextHex,
          categoryBgPhotoKey: bgPhotoKey,
          subtitle: '다음 $nextMilestone일까지 D-$daysToMilestone',
          progressRatio: milestoneProgress,
        ),
      );
    } else if (cat.categoryKey == 'military') {
      final military = ref.watch(militaryServiceByCategoryProvider(cat.id));
      final discharge = military.effectiveDischargeDate;
      final d = DateTime(discharge.year, discharge.month, discharge.day);
      final enlist = DateTime(
        military.enlistDate.year,
        military.enlistDate.month,
        military.enlistDate.day,
      );
      final totalSpan = d.difference(enlist).inDays;
      final doneSpan = today.difference(enlist).inDays;
      final ratio = totalSpan > 0
          ? (doneSpan / totalSpan).clamp(0.0, 1.0)
          : 0.0;
      final pct = (ratio * 100).toStringAsFixed(1);
      addIfNew(
        WidgetDdayItem(
          id: 'military:${cat.id}:discharge',
          categoryId: cat.id,
          categoryKey: 'military',
          categoryName: catName,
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
          accentColorHex: themeHexes.accentTextHex,
          iconKey: iconKey,
          categoryBgColorHex: themeHexes.cardTintHex,
          categoryBorderColorHex: themeHexes.borderHex,
          categoryAccentTextColorHex: themeHexes.accentTextHex,
          categoryBgPhotoKey: bgPhotoKey,
          subtitle: '복무율 $pct%',
          progressRatio: ratio,
        ),
      );

      // 군대 다음 휴가 / 출타 D-Day 후보도 함께 집계
      final coveredLeaveDates = <String>{};
      for (final leave in military.leaves) {
        final ld = DateTime(
          leave.startDate.year,
          leave.startDate.month,
          leave.startDate.day,
        );
        if (ld.isBefore(today)) continue;
        final iso = formatIsoDate(ld);
        coveredLeaveDates.add(iso);
        if (seenIds.contains('mil-leave-${leave.id}')) continue;
        final label = leave.title.trim().isNotEmpty
            ? leave.title.trim()
            : leave.type.labelKo;
        addIfNew(
          WidgetDdayItem(
            id: 'military:${cat.id}:leave:${leave.id}',
            categoryId: cat.id,
            categoryKey: 'military',
            categoryName: catName,
            title: label,
            targetDateIso: iso,
            ddayText: computeWidgetDdayText(
              targetDate: ld,
              now: now,
              isCountUp: false,
            ),
            isCountUp: false,
            accentColorHex: themeHexes.accentTextHex,
            iconKey: iconKey,
            categoryBgColorHex: themeHexes.cardTintHex,
            categoryBorderColorHex: themeHexes.borderHex,
            categoryAccentTextColorHex: themeHexes.accentTextHex,
            categoryBgPhotoKey: bgPhotoKey,
            subtitle: '${leave.type.labelKo} · $catName',
          ),
        );
      }
      if (military.nextLeaveDate != null) {
        final nd = DateTime(
          military.nextLeaveDate!.year,
          military.nextLeaveDate!.month,
          military.nextLeaveDate!.day,
        );
        final iso = formatIsoDate(nd);
        if (!nd.isBefore(today) && !coveredLeaveDates.contains(iso)) {
          addIfNew(
            WidgetDdayItem(
              id: 'military:${cat.id}:nextLeave',
              categoryId: cat.id,
              categoryKey: 'military',
              categoryName: catName,
              title: '다음 휴가',
              targetDateIso: iso,
              ddayText: computeWidgetDdayText(
                targetDate: nd,
                now: now,
                isCountUp: false,
              ),
              isCountUp: false,
              accentColorHex: themeHexes.accentTextHex,
              iconKey: iconKey,
              categoryBgColorHex: themeHexes.cardTintHex,
              categoryBorderColorHex: themeHexes.borderHex,
              categoryAccentTextColorHex: themeHexes.accentTextHex,
              categoryBgPhotoKey: bgPhotoKey,
              subtitle: '출타 예정 · $catName',
            ),
          );
        }
      }
    } else if (cat.categoryKey == 'fandom') {
      final meta = cat.metadata;
      if (meta != null) {
        final rawFanSince = meta['fanSinceDate'] as String?;
        final fanSince =
            rawFanSince != null ? DateTime.tryParse(rawFanSince) : null;
        final groupName = (meta['groupName'] as String?)?.trim();
        if (fanSince != null) {
          final fanDay = DateTime(fanSince.year, fanSince.month, fanSince.day);
          final elapsed = today.difference(fanDay).inDays;
          final safeDays = (elapsed < 0 ? 0 : elapsed) + 1;
          addIfNew(
            WidgetDdayItem(
              id: 'fandom:${cat.id}:fanSince',
              categoryId: cat.id,
              categoryKey: 'fandom',
              categoryName: catName,
              title: (groupName != null && groupName.isNotEmpty)
                  ? '$groupName 입덕'
                  : '$catName 입덕',
              targetDateIso: formatIsoDate(fanDay),
              ddayText: '$safeDays일',
              isCountUp: true,
              accentColorHex: themeHexes.accentTextHex,
              iconKey: iconKey,
              categoryBgColorHex: themeHexes.cardTintHex,
              categoryBorderColorHex: themeHexes.borderHex,
              categoryAccentTextColorHex: themeHexes.accentTextHex,
              categoryBgPhotoKey: bgPhotoKey,
              subtitle: '입덕 $safeDays일째',
            ),
          );
        }

        final rawDebut = meta['debutDate'] as String?;
        final debutDate = rawDebut != null ? DateTime.tryParse(rawDebut) : null;
        final rawMembers = meta['members'];
        final members = <FandomMember>[];
        if (rawMembers is List) {
          for (final raw in rawMembers) {
            if (raw is Map) {
              try {
                members.add(
                  FandomMember.fromJson(Map<String, dynamic>.from(raw)),
                );
              } catch (_) {}
            }
          }
        }
        final fandomPlans = plans
            .where(
              (p) =>
                  p.categoryKey == 'fandom' &&
                  (p.categoryInstanceId == cat.id),
            )
            .toList();
        final schedules = buildFandomUpcomingSchedules(
          categoryId: cat.id,
          members: members,
          debutDate: debutDate,
          rawItems: fandomPlans,
          now: now,
        );
        for (final entry in schedules) {
          addIfNew(
            WidgetDdayItem(
              id: entry.id,
              categoryId: cat.id,
              categoryKey: 'fandom',
              categoryName: catName,
              title: entry.title,
              targetDateIso: formatIsoDate(entry.date),
              ddayText: computeWidgetDdayText(
                targetDate: entry.date,
                now: now,
                isCountUp: false,
              ),
              isCountUp: false,
              accentColorHex: themeHexes.accentTextHex,
              iconKey: iconKey,
              categoryBgColorHex: themeHexes.cardTintHex,
              categoryBorderColorHex: themeHexes.borderHex,
              categoryAccentTextColorHex: themeHexes.accentTextHex,
              categoryBgPhotoKey: bgPhotoKey,
              subtitle: '[${entry.badgeLabel}] $catName',
            ),
          );
        }
      }
    } else if (cat.categoryKey == 'travel') {
      final trips = ref.watch(travelTripsForCategoryProvider(cat.id));
      for (final trip in trips) {
        final d = DateTime(
          trip.startDate.year,
          trip.startDate.month,
          trip.startDate.day,
        );
        if (d.isBefore(today)) continue;
        addIfNew(
          WidgetDdayItem(
            id: 'trip:${cat.id}:${trip.id}',
            categoryId: cat.id,
            categoryKey: 'travel',
            categoryName: catName,
            title: trip.destination,
            targetDateIso: formatIsoDate(d),
            ddayText: computeWidgetDdayText(
              targetDate: d,
              now: now,
              isCountUp: false,
            ),
            isCountUp: false,
            accentColorHex: themeHexes.accentTextHex,
            iconKey: iconKey,
            categoryBgColorHex: themeHexes.cardTintHex,
            categoryBorderColorHex: themeHexes.borderHex,
            categoryAccentTextColorHex: themeHexes.accentTextHex,
            categoryBgPhotoKey: bgPhotoKey,
          ),
        );
      }
    } else if (cat.categoryKey == 'hobby') {
      final hobbies = ref.watch(hobbiesForCategoryProvider(cat.id));
      final hobbySchedules =
          ref.watch(hobbySchedulesForCategoryProvider(cat.id));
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
            id: 'hobby:${cat.id}:${sched.id}',
            categoryId: cat.id,
            categoryKey: 'hobby',
            categoryName: catName,
            title: label,
            targetDateIso: formatIsoDate(d),
            ddayText: computeWidgetDdayText(
              targetDate: d,
              now: now,
              isCountUp: false,
            ),
            isCountUp: false,
            accentColorHex: themeHexes.accentTextHex,
            iconKey: iconKey,
            categoryBgColorHex: themeHexes.cardTintHex,
            categoryBorderColorHex: themeHexes.borderHex,
            categoryAccentTextColorHex: themeHexes.accentTextHex,
            categoryBgPhotoKey: bgPhotoKey,
          ),
        );
      }
    } else if (cat.categoryKey == 'wedding') {
      final weddingItems = ref.watch(weddingListByCategoryProvider(cat.id));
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
            id: 'wedding:${cat.id}:${item.id}',
            categoryId: cat.id,
            categoryKey: 'wedding',
            categoryName: catName,
            title: item.title,
            targetDateIso: formatIsoDate(d),
            ddayText: computeWidgetDdayText(
              targetDate: d,
              now: now,
              isCountUp: false,
            ),
            isCountUp: false,
            accentColorHex: themeHexes.accentTextHex,
            iconKey: iconKey,
            categoryBgColorHex: themeHexes.cardTintHex,
            categoryBorderColorHex: themeHexes.borderHex,
            categoryAccentTextColorHex: themeHexes.accentTextHex,
            categoryBgPhotoKey: bgPhotoKey,
          ),
        );
      }

      // 결혼 준비 청첩장 모임 D-Day 후보도 함께 집계
      final extras = ref.watch(weddingExtrasByCategoryProvider(cat.id));
      for (final meeting in extras.meetings) {
        if (meeting.isCompleted || meeting.meetingDate == null) continue;
        final d = DateTime(
          meeting.meetingDate!.year,
          meeting.meetingDate!.month,
          meeting.meetingDate!.day,
        );
        if (d.isBefore(today)) continue;
        if (seenIds.contains('plan-wedding-meet-${cat.id}-${meeting.id}')) {
          continue;
        }
        addIfNew(
          WidgetDdayItem(
            id: 'wedding:${cat.id}:meeting:${meeting.id}',
            categoryId: cat.id,
            categoryKey: 'wedding',
            categoryName: catName,
            title: '💌 ${meeting.title}',
            targetDateIso: formatIsoDate(d),
            ddayText: computeWidgetDdayText(
              targetDate: d,
              now: now,
              isCountUp: false,
            ),
            isCountUp: false,
            accentColorHex: themeHexes.accentTextHex,
            iconKey: iconKey,
            categoryBgColorHex: themeHexes.cardTintHex,
            categoryBorderColorHex: themeHexes.borderHex,
            categoryAccentTextColorHex: themeHexes.accentTextHex,
            categoryBgPhotoKey: bgPhotoKey,
            subtitle: meeting.location.trim().isNotEmpty
                ? '청첩장 모임 · ${meeting.location.trim()}'
                : '청첩장 모임 · $catName',
          ),
        );
      }
    } else if (cat.categoryKey == 'baby' &&
        cat.metadata?['babyProfile'] is Map) {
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
            categoryName: catName,
            title: isUpcoming ? '${baby.name} 출생 예정일' : '${baby.name} 태어난 날',
            targetDateIso: formatIsoDate(birth),
            ddayText: computeWidgetDdayText(
              targetDate: birth,
              now: now,
              isCountUp: !isUpcoming,
            ),
            isCountUp: !isUpcoming,
            accentColorHex: themeHexes.accentTextHex,
            iconKey: iconKey,
            categoryBgColorHex: themeHexes.cardTintHex,
            categoryBorderColorHex: themeHexes.borderHex,
            categoryAccentTextColorHex: themeHexes.accentTextHex,
            categoryBgPhotoKey: bgPhotoKey,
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
          // 캘린더 미러 PlanItem(id == goal.id)로 이미 집계된 경우 중복 제외
          if (seenIds.contains(goal.id)) continue;
          addIfNew(
            WidgetDdayItem(
              id: 'goal:${cat.id}:${goal.id}',
              categoryId: cat.id,
              categoryKey: 'goal',
              categoryName: catName,
              title: goal.title,
              targetDateIso: formatIsoDate(d),
              ddayText: computeWidgetDdayText(
                targetDate: d,
                now: now,
                isCountUp: false,
              ),
              isCountUp: false,
              accentColorHex: themeHexes.accentTextHex,
              iconKey: iconKey,
              categoryBgColorHex: themeHexes.cardTintHex,
              categoryBorderColorHex: themeHexes.borderHex,
              categoryAccentTextColorHex: themeHexes.accentTextHex,
              categoryBgPhotoKey: bgPhotoKey,
              subtitle: goal.status.labelKo,
              progressRatio: switch (goal.status) {
                GoalStatus.completed => 1.0,
                GoalStatus.inProgress => 0.5,
                GoalStatus.notStarted => 0.1,
              },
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
          // 캘린더 미러 PlanItem(id == friend.id)로 이미 집계된 경우 중복 제외
          if (seenIds.contains(friend.id)) continue;
          final nextBday = friend.nextBirthdayDate(today);
          final trimmedName = friend.name.trim();
          final displayTitle = trimmedName.endsWith('생일')
              ? trimmedName
              : '$trimmedName 생일';
          addIfNew(
            WidgetDdayItem(
              id: 'birthday:${cat.id}:${friend.id}',
              categoryId: cat.id,
              categoryKey: 'birthday',
              categoryName: catName,
              title: displayTitle,
              targetDateIso: formatIsoDate(nextBday),
              ddayText: computeWidgetDdayText(
                targetDate: nextBday,
                now: now,
                isCountUp: false,
              ),
              isCountUp: false,
              accentColorHex: themeHexes.accentTextHex,
              iconKey: iconKey,
              categoryBgColorHex: themeHexes.cardTintHex,
              categoryBorderColorHex: themeHexes.borderHex,
              categoryAccentTextColorHex: themeHexes.accentTextHex,
              categoryBgPhotoKey: bgPhotoKey,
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
          final petName = pet.name.trim();
          addIfNew(
            WidgetDdayItem(
              id: 'pet:${cat.id}:${pet.id}',
              categoryId: cat.id,
              categoryKey: 'pet',
              categoryName: catName,
              title: petName.isEmpty
                  ? '함께한 날'
                  : '${attachKoreanWaGwa(petName)} 함께한 날',
              targetDateIso: formatIsoDate(baseDate),
              ddayText: '${pet.daysTogether}일',
              isCountUp: true,
              accentColorHex: themeHexes.accentTextHex,
              iconKey: iconKey,
              categoryBgColorHex: themeHexes.cardTintHex,
              categoryBorderColorHex: themeHexes.borderHex,
              categoryAccentTextColorHex: themeHexes.accentTextHex,
              categoryBgPhotoKey: bgPhotoKey,
            ),
          );
        } catch (_) {}
      }
    }
  }

  return items;
});

String? _formatTimeOfDayRange(PlanItem? plan, String? fallbackTime) {
  if (plan != null && !plan.isAllDay && plan.deadlineTime != null) {
    String fmt(int h, int m) {
      final period = h < 12 ? '오전' : '오후';
      final h12 = h % 12 == 0 ? 12 : h % 12;
      return '$period $h12:${m.toString().padLeft(2, '0')}';
    }

    final start = fmt(plan.deadlineTime!.hour, plan.deadlineTime!.minute);
    if (plan.endDeadlineTime == null) return start;
    final eh = plan.endDeadlineTime!.hour;
    final em = plan.endDeadlineTime!.minute;
    if ((plan.deadlineTime!.hour < 12) == (eh < 12)) {
      final h12 = eh % 12 == 0 ? 12 : eh % 12;
      return '$start~$h12:${em.toString().padLeft(2, '0')}';
    }
    return '$start~${fmt(eh, em)}';
  }
  if (fallbackTime != null && fallbackTime.trim().isNotEmpty) {
    final parts = fallbackTime.trim().split(':');
    if (parts.length == 2) {
      final h = int.tryParse(parts[0]);
      final m = int.tryParse(parts[1]);
      if (h != null && m != null) {
        final period = h < 12 ? '오전' : '오후';
        final h12 = h % 12 == 0 ? 12 : h % 12;
        return '$period $h12:${m.toString().padLeft(2, '0')}';
      }
    }
    return fallbackTime.trim();
  }
  return null;
}

/// 캘린더 계열 위젯(오늘 일정 / 미니 달력 / 이번 주 / 이번 달)용 일정 집계 프로바이더.
///
/// - 개인 캘린더(`allUnifiedSchedulesProvider`)와 공유 모임방(`scheduleRoomsProvider`)을 통합.
/// - 커플/모임방 연동 일정은 `isPersonal: false`로 구분해 `내 일정만 보기` 토글을 지원한다.
final widgetCalendarEventsProvider =
    Provider<List<WidgetCalendarEventItem>>((ref) {
  final now = DateTime.now();
  // 현재 달 전후 7일 여유 구간(주간/월간 달력 경계 포함)만 전송해 위젯 스토리지 용량 최적화
  final rangeStart = DateTime(now.year, now.month, 1).subtract(
    const Duration(days: 7),
  );
  final rangeEnd = DateTime(now.year, now.month + 1, 0).add(
    const Duration(days: 7),
  );

  final unified = ref.watch(allUnifiedSchedulesProvider);
  final plans = ref.watch(planListProvider);
  final rooms = ref.watch(scheduleRoomsProvider);
  final allDdays = ref.watch(allActiveWidgetDdaysProvider);
  final categories =
      ref.watch(categoryListProvider).where((c) => !c.isDeleted).toList();
  final planMap = {for (final p in plans) p.id: p};
  final primaryCatIdByKey = <String, String>{};
  for (final c in categories) {
    primaryCatIdByKey.putIfAbsent(c.categoryKey, () => c.id);
  }

  final result = <WidgetCalendarEventItem>[];
  final seenIds = <String>{};

  bool overlapsRange(DateTime start, DateTime end) {
    return !end.isBefore(rangeStart) && !start.isAfter(rangeEnd);
  }

  for (final item in unified) {
    final start = item.startDateOnly;
    final end = item.endDateOnly;
    if (!overlapsRange(start, end)) continue;

    final matchedPlan = item.planItemId != null ? planMap[item.planItemId!] : null;
    final isShared = item.source != 'personal' ||
        item.categoryKey == 'couple' ||
        (matchedPlan?.roomLinks.isNotEmpty ?? false);

    if (!seenIds.add(item.id)) continue;
    result.add(
      WidgetCalendarEventItem(
        id: item.id,
        title: item.title.trim().isEmpty ? '이름 없는 일정' : item.title.trim(),
        dateIso: formatIsoDate(start),
        endDateIso: end.isAfter(start) ? formatIsoDate(end) : null,
        timeLabel: _formatTimeOfDayRange(matchedPlan, item.formattedStartTime),
        isAllDay: item.isAllDay,
        categoryId: (item.categoryId != null && item.categoryId!.isNotEmpty)
            ? item.categoryId
            : (matchedPlan?.categoryInstanceId ??
                primaryCatIdByKey[item.categoryKey]),
        categoryKey: item.categoryKey,
        accentColorHex: item.labelColorHex,
        isPersonal: !isShared,
      ),
    );
  }

  // 카테고리별 독립 D-Day(덕질 생일·데뷔 N주년, 여행, 목표 등)도 해당 월 범위에 있으면 캘린더에 반영
  for (final dday in allDdays) {
    if (dday.isCountUp) continue;
    final parsed = DateTime.tryParse(dday.targetDateIso);
    if (parsed == null) continue;
    final day = DateTime(parsed.year, parsed.month, parsed.day);
    if (!overlapsRange(day, day)) continue;
    final key = 'dday:${dday.id}';
    if (seenIds.contains(dday.id) || !seenIds.add(key)) continue;
    // 같은 날·같은 제목·같은 카테고리의 항목이 이미 있으면 중복 생략
    final duplicateTitle = result.any(
      (e) =>
          e.dateIso == dday.targetDateIso &&
          e.title == dday.title &&
          e.categoryId == dday.categoryId,
    );
    if (duplicateTitle) continue;
    result.add(
      WidgetCalendarEventItem(
        id: key,
        title: dday.title,
        dateIso: dday.targetDateIso,
        isAllDay: true,
        categoryId: dday.categoryId,
        categoryKey: dday.categoryKey,
        accentColorHex: dday.accentColorHex,
        isPersonal: dday.categoryKey != 'couple',
      ),
    );
  }

  // 모임(공유방) 일정 추가 — 개인 캘린더 미러(`mycal-*`, `room-plan-*`, `rp_*`) 중복 제외
  for (final room in rooms) {
    for (final ev in room.events) {
      if (ev.id.startsWith('mycal-') ||
          ev.id.startsWith('room-plan-') ||
          ev.id.startsWith('rp_')) {
        continue;
      }
      final start = DateTime(ev.date.year, ev.date.month, ev.date.day);
      final end = ev.endDate != null
          ? DateTime(ev.endDate!.year, ev.endDate!.month, ev.endDate!.day)
          : start;
      if (!overlapsRange(start, end)) continue;

      final key = 'room:${room.id}:${ev.id}';
      if (!seenIds.add(key)) continue;
      result.add(
        WidgetCalendarEventItem(
          id: key,
          title: ev.title.trim().isEmpty ? '모임 일정' : ev.title.trim(),
          dateIso: formatIsoDate(start),
          endDateIso: end.isAfter(start) ? formatIsoDate(end) : null,
          timeLabel: ev.isAllDay ? null : _formatTimeOfDayRange(null, ev.time),
          isAllDay: ev.isAllDay,
          categoryKey: 'room',
          accentColorHex: '#3B82F6',
          isPersonal: false,
        ),
      );
    }
  }

  result.sort((a, b) {
    final c = a.dateIso.compareTo(b.dateIso);
    if (c != 0) return c;
    if (a.isAllDay != b.isAllDay) return a.isAllDay ? -1 : 1;
    return (a.timeLabel ?? '').compareTo(b.timeLabel ?? '');
  });

  // 네이티브 위젯 저장소 상한 보호 (최대 120건)
  return result.take(120).toList();
});

/// 네이티브 위젯 동기화용 통합 페이로드 프로바이더.
final homeWidgetSyncPayloadProvider = Provider<HomeWidgetSyncPayload>((ref) {
  return buildHomeWidgetSyncPayload(
    allDdays: ref.watch(allActiveWidgetDdaysProvider),
    plans: ref.watch(planListProvider),
    settings: ref.watch(homeWidgetSettingsProvider),
    calendarEvents: ref.watch(widgetCalendarEventsProvider),
    now: DateTime.now(),
  );
});

bool get _supportsNativeHomeWidget =>
    !kIsWeb && (Platform.isAndroid || Platform.isIOS);

/// `Ref`에서 네이티브 홈/잠금화면 위젯을 안전하게 비동기 동기화한다.
/// Android/iOS 외(웹·데스크톱·단위 테스트)에서는 불필요한 플러그인 타임아웃 타이머를
/// 만들지 않고 즉시 반환한다.
Future<void> syncHomeWidgetsFromRef(Ref ref) async {
  if (!_supportsNativeHomeWidget) return;
  await Future<void>.microtask(() async {
    try {
      final payload = ref.read(homeWidgetSyncPayloadProvider);
      await HomeWidgetSyncService.shared.syncAll(payload);
    } catch (_) {
      // 테스트·미지원 환경 무시
    }
  });
}

/// `WidgetRef`에서 네이티브 홈/잠금화면 위젯을 안전하게 비동기 동기화한다.
Future<void> syncHomeWidgetsFromWidgetRef(WidgetRef ref) async {
  if (!_supportsNativeHomeWidget) return;
  await Future<void>.microtask(() async {
    try {
      final payload = ref.read(homeWidgetSyncPayloadProvider);
      await HomeWidgetSyncService.shared.syncAll(payload);
    } catch (_) {
      // 테스트·미지원 환경 무시
    }
  });
}
