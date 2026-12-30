import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

import '../../../core/icons/haruchip_icon_picker.dart';
import '../../../core/icons/haruchip_icon_registry.dart';
import '../../../core/icons/haruchip_icon_viewer.dart';
import '../../../core/models/widget_config_model.dart';
import '../../../core/services/home_widget_sync_service.dart';
import '../../../core/services/widget_deep_link_coordinator.dart';
import '../../../core/theme/category_theme_tokens.dart';
import '../../../design_system/app_spacing.dart';
import '../../../design_system/app_typography.dart';
import '../../../design_system/colors.dart';
import '../../calendar/widgets/themed_color_palette_sheet.dart';
import '../../categories/models/category.dart';
import '../../categories/providers/category_provider.dart';
import '../../plan/models/plan_item.dart';
import '../../plan/providers/plan_provider.dart';
import '../logic/home_widget_data.dart';
import '../providers/home_widget_provider.dart';
import '../widgets/widget_preview_cards.dart';

/// 하루칩 실데이터 기반 홈·잠금화면 위젯 꾸미기 & 시뮬레이터 통합 화면.
///
/// - 상단: 실제 스마트폰 배경 비율 프리뷰 프레임 (밝은/어두운 배경 전환 토글 포함)
/// - 1단계: 표시 대상 선택 (전체 D-Day 모아보기 / 특정 카테고리(`category_id`) / 캘린더 보기)
/// - 2단계: 위젯 크기 선택 (`1×1`, `2×1`, `2×2`, `4×1`, `4×2`)
/// - 3단계: 배경 & 스타일 꾸미기 (화이트 / 투명·글래스 / 카테고리 테마 / 6×6 단색 / 배경 사진 + 어두운·밝은 오버레이)
/// - 하단 CTA: `위젯에 적용` 탭 시에만 저장 + `HomeWidgetSyncService.syncAll` 1회 안전 동기화 (슬라이더 ANR/렉 방지)
class HomeWidgetSettingsScreen extends ConsumerStatefulWidget {
  const HomeWidgetSettingsScreen({
    super.key,
    this.pickImage,
    this.syncService,
    this.screenTitle = '홈·잠금화면 위젯 꾸미기',
    this.initialSizeKey,
    this.targetAppWidgetId,
  });

  /// 테스트용 사진 선택 대체 (기본: 기기 앨범)
  final Future<File?> Function()? pickImage;

  /// 테스트용 위젯 네이티브 동기화 서비스 대체 (기본: [HomeWidgetSyncService.shared])
  final HomeWidgetSyncService? syncService;

  /// AppBar 제목 (위젯 시뮬레이터 진입 시 `'모바일 위젯 시뮬레이터'` 등으로 표기)
  final String screenTitle;

  /// 초기 미리보기 크기 오버라이드 (선택)
  final String? initialSizeKey;

  /// Android 특정 위젯 인스턴스 설정 창에서 진입한 경우의 `appWidgetId`
  final int? targetAppWidgetId;

  @override
  ConsumerState<HomeWidgetSettingsScreen> createState() =>
      _HomeWidgetSettingsScreenState();
}

class _HomeWidgetSettingsScreenState
    extends ConsumerState<HomeWidgetSettingsScreen> {
  late HomeWidgetSettings _draft;
  late final TextEditingController _customTitleController;
  bool _isDarkWallpaper = false;
  bool _isDirty = false;
  bool _isApplying = false;
  bool _showAdvancedOptions = false;

  @override
  void initState() {
    super.initState();
    final saved = ref.read(homeWidgetSettingsProvider);
    final baseStyle = saved.effectiveStyle;
    final initialSize = widget.initialSizeKey != null
        ? WidgetSizeKeys.normalize(widget.initialSizeKey)
        : baseStyle.widgetSizeKey;
    final initialSlot = widget.targetAppWidgetId != null
        ? saved.slotForInstance(widget.targetAppWidgetId!, initialSize)
        : saved.slotForSize(initialSize);
    _draft = initialSlot.toSettings(
      widgetType: _widgetTypeForSize(
        initialSize,
        initialSlot.styleConfig.displayMode,
      ),
    );
    _customTitleController =
        TextEditingController(text: _draft.effectiveStyle.customTitle ?? '');
    WidgetDeepLinkCoordinator.instance.markWidgetStudioOpened(
      this,
      WidgetStudioLaunchRequest(
        appWidgetId: widget.targetAppWidgetId,
        sizeKey: widget.initialSizeKey,
      ),
    );
  }

  @override
  void dispose() {
    WidgetDeepLinkCoordinator.instance.markWidgetStudioClosed(this);
    _customTitleController.dispose();
    super.dispose();
  }

  void _updateDraft(HomeWidgetSettings Function(HomeWidgetSettings cur) fn) {
    setState(() {
      _draft = fn(_draft);
      _isDirty = true;
    });
  }

  void _updateStyle(WidgetStyleConfig Function(WidgetStyleConfig cur) fn) {
    _updateDraft((cur) {
      final nextStyle = fn(cur.effectiveStyle);
      final nextTheme = nextStyle.toThemeConfig(
        widgetType: _widgetTypeForSize(nextStyle.widgetSizeKey, nextStyle.displayMode),
        pinnedItemId: cur.planId ?? cur.themeConfig.pinnedItemId,
        pinnedCategoryId: nextStyle.selectedCategoryId ?? cur.themeConfig.pinnedCategoryId,
      );
      return cur.copyWith(
        styleConfig: nextStyle,
        themeConfig: nextTheme,
      );
    });
  }

  String _widgetTypeForSize(String sizeKey, String displayMode) {
    if (displayMode == WidgetDisplayModes.calendar ||
        sizeKey == WidgetSizeKeys.size4x2) {
      return WidgetTypes.todayMiniCalendar;
    }
    if (sizeKey == WidgetSizeKeys.size1x1) {
      return WidgetTypes.lockScreenDday;
    }
    if (sizeKey == WidgetSizeKeys.size4x1) {
      return WidgetTypes.upcomingList;
    }
    return WidgetTypes.pinnedDday;
  }

  void _selectDisplayMode(
    String mode,
    List<Category> categories,
    List<WidgetDdayItem> allDdays,
  ) {
    final normalized = WidgetDisplayModes.normalize(mode);
    if (normalized == WidgetDisplayModes.allDday) {
      _updateDraft((cur) {
        final nextStyle = cur.effectiveStyle.copyWith(
          displayMode: WidgetDisplayModes.allDday,
          clearSelectedCategoryId: true,
        );
        return cur.copyWith(
          clearPlan: true,
          styleConfig: nextStyle,
          themeConfig: nextStyle.toThemeConfig(
            widgetType: _widgetTypeForSize(
              nextStyle.widgetSizeKey,
              nextStyle.displayMode,
            ),
          ),
        );
      });
      return;
    }

    if (normalized == WidgetDisplayModes.calendar) {
      _updateDraft((cur) {
        final nextStyle = cur.effectiveStyle.copyWith(
          displayMode: WidgetDisplayModes.calendar,
          widgetSizeKey: WidgetSizeKeys.size4x2,
        );
        return cur.copyWith(
          styleConfig: nextStyle,
          themeConfig: nextStyle.toThemeConfig(
            widgetType: WidgetTypes.todayMiniCalendar,
            pinnedItemId: cur.planId,
            pinnedCategoryId: nextStyle.selectedCategoryId,
          ),
        );
      });
      return;
    }

    // 특정 카테고리 선택 모드
    final curCatId = _draft.effectiveStyle.selectedCategoryId;
    Category? targetCat;
    if (curCatId != null) {
      for (final c in categories) {
        if (c.id == curCatId) {
          targetCat = c;
          break;
        }
      }
    }
    targetCat ??= categories.isNotEmpty ? categories.first : null;
    if (targetCat != null) {
      _selectCategory(targetCat, allDdays, switchToCategoryMode: true);
    } else {
      _updateStyle(
        (s) => s.copyWith(
          displayMode: WidgetDisplayModes.category,
          clearSelectedCategoryId: true,
        ),
      );
    }
  }

  void _selectCategory(
    Category cat,
    List<WidgetDdayItem> allDdays, {
    bool switchToCategoryMode = false,
  }) {
    final catItems = allDdays.where((e) => e.categoryId == cat.id).toList();
    final themeHexes = resolveCategoryWidgetThemeHexes(cat, cat.categoryKey);
    final catPhoto = resolveCategoryBackgroundPhotoKey(cat);
    final firstItem = catItems.isNotEmpty ? catItems.first : null;

    _updateDraft((cur) {
      final prevStyle = cur.effectiveStyle;
      final nextMode = switchToCategoryMode
          ? WidgetDisplayModes.category
          : prevStyle.displayMode;
      final nextStyle = prevStyle.copyWith(
        displayMode: nextMode,
        selectedCategoryId: cat.id,
        categoryBackgroundColorHex: themeHexes.cardTintHex,
        categoryBorderColorHex: themeHexes.borderHex,
        categoryAccentTextColorHex: themeHexes.accentTextHex,
        categoryBackgroundPhotoPath: catPhoto,
        clearCategoryBackgroundPhotoPath: catPhoto == null,
      );
      return cur.copyWith(
        planId: firstItem?.id,
        clearPlan: firstItem == null,
        styleConfig: nextStyle,
        themeConfig: nextStyle.toThemeConfig(
          widgetType: _widgetTypeForSize(
            nextStyle.widgetSizeKey,
            nextStyle.displayMode,
          ),
          pinnedItemId: firstItem?.id,
          pinnedCategoryId: cat.id,
        ),
      );
    });
  }

  void _selectCategoryItem(Category cat, WidgetDdayItem item) {
    final themeHexes = resolveCategoryWidgetThemeHexes(cat, cat.categoryKey);
    final catPhoto = resolveCategoryBackgroundPhotoKey(cat);
    _updateDraft((cur) {
      final nextStyle = cur.effectiveStyle.copyWith(
        displayMode: WidgetDisplayModes.category,
        selectedCategoryId: cat.id,
        categoryBackgroundColorHex: themeHexes.cardTintHex,
        categoryBorderColorHex: themeHexes.borderHex,
        categoryAccentTextColorHex: themeHexes.accentTextHex,
        categoryBackgroundPhotoPath: catPhoto,
        clearCategoryBackgroundPhotoPath: catPhoto == null,
      );
      return cur.copyWith(
        planId: item.id,
        styleConfig: nextStyle,
        themeConfig: nextStyle.toThemeConfig(
          widgetType: _widgetTypeForSize(
            nextStyle.widgetSizeKey,
            nextStyle.displayMode,
          ),
          pinnedItemId: item.id,
          pinnedCategoryId: cat.id,
        ),
      );
    });
  }

  void _selectBackgroundMode(
    String presetKey, {
    Category? activeCategory,
  }) {
    final normalized = WidgetThemePresetKeys.normalize(presetKey);
    final themeHexes = activeCategory != null
        ? resolveCategoryWidgetThemeHexes(
            activeCategory,
            activeCategory.categoryKey,
          )
        : null;
    final catPhoto = resolveCategoryBackgroundPhotoKey(activeCategory);

    _updateDraft((cur) {
      final prev = cur.effectiveStyle;
      final double nextOpacity;
      if (normalized == prev.themePreset) {
        nextOpacity = prev.opacity;
      } else if (normalized == WidgetThemePresetKeys.glass) {
        nextOpacity = 0.55;
      } else if (normalized == WidgetThemePresetKeys.photo ||
          normalized == WidgetThemePresetKeys.categoryPhoto) {
        nextOpacity = 0.45;
      } else {
        nextOpacity = 1.0;
      }

      var nextStyle = prev.copyWith(
        themePreset: normalized,
        opacity: nextOpacity,
        categoryBackgroundColorHex:
            themeHexes?.cardTintHex ?? prev.categoryBackgroundColorHex,
        categoryBorderColorHex:
            themeHexes?.borderHex ?? prev.categoryBorderColorHex,
        categoryAccentTextColorHex:
            themeHexes?.accentTextHex ?? prev.categoryAccentTextColorHex,
        categoryBackgroundPhotoPath:
            catPhoto ?? prev.categoryBackgroundPhotoPath,
      );

      if (normalized == WidgetThemePresetKeys.customColor &&
          (nextStyle.customBackgroundColorHex == null ||
              nextStyle.customBackgroundColorHex!.isEmpty)) {
        final fallbackHex =
            kThemedColorPaletteGroups.first.hexColors.first;
        nextStyle = nextStyle.copyWith(customBackgroundColorHex: fallbackHex);
      }

      final nextTheme = nextStyle.toThemeConfig(
        widgetType:
            _widgetTypeForSize(nextStyle.widgetSizeKey, nextStyle.displayMode),
        pinnedItemId: cur.planId,
        pinnedCategoryId: nextStyle.selectedCategoryId,
      );
      return cur.copyWith(
        styleConfig: nextStyle,
        themeConfig: nextTheme,
      );
    });
  }

  Future<void> _pickGalleryPhoto() async {
    try {
      final file = await (widget.pickImage ?? _pickFromGallery)();
      if (file == null) return;
      final key = await HaruChipIconSandbox.savePhotoToSandbox(file);
      if (!mounted) return;
      if (key == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('사진을 불러오지 못했어요. jpg·png 사진을 선택해 주세요.'),
            behavior: SnackBarBehavior.floating,
          ),
        );
        return;
      }
      _updateDraft((cur) {
        final prev = cur.effectiveStyle;
        final nextStyle = prev.copyWith(
          themePreset: WidgetThemePresetKeys.photo,
          backgroundImagePath: key,
          opacity: prev.themePreset == WidgetThemePresetKeys.photo
              ? prev.opacity
              : 0.45,
        );
        return cur.copyWith(
          photoKey: key,
          styleConfig: nextStyle,
          themeConfig: nextStyle.toThemeConfig(
            widgetType: _widgetTypeForSize(
              nextStyle.widgetSizeKey,
              nextStyle.displayMode,
            ),
            pinnedItemId: cur.planId,
            pinnedCategoryId: nextStyle.selectedCategoryId,
          ),
        );
      });
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('갤러리에서 사진을 가져오는 중 문제가 발생했어요.'),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  void _applyCategoryPhoto(Category? activeCategory) {
    final photo = resolveCategoryBackgroundPhotoKey(activeCategory);
    if (photo == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('선택한 카테고리에 설정된 배경 사진이 없어요. 갤러리에서 골라보세요.'),
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }
    _updateDraft((cur) {
      final prev = cur.effectiveStyle;
      final nextStyle = prev.copyWith(
        themePreset: WidgetThemePresetKeys.categoryPhoto,
        categoryBackgroundPhotoPath: photo,
        opacity: prev.isPhoto ? prev.opacity : 0.45,
      );
      return cur.copyWith(
        styleConfig: nextStyle,
        themeConfig: nextStyle.toThemeConfig(
          widgetType: _widgetTypeForSize(
            nextStyle.widgetSizeKey,
            nextStyle.displayMode,
          ),
          pinnedItemId: cur.planId,
          pinnedCategoryId: nextStyle.selectedCategoryId,
        ),
      );
    });
  }

  void _removePhoto() {
    _updateDraft((cur) {
      final nextStyle = cur.effectiveStyle.copyWith(
        themePreset: WidgetThemePresetKeys.white,
        opacity: 1.0,
        clearBackgroundImagePath: true,
      );
      return cur.copyWith(
        clearPhoto: true,
        styleConfig: nextStyle,
        themeConfig: nextStyle.toThemeConfig(
          widgetType: _widgetTypeForSize(
            nextStyle.widgetSizeKey,
            nextStyle.displayMode,
          ),
          pinnedItemId: cur.planId,
          pinnedCategoryId: nextStyle.selectedCategoryId,
        ),
      );
    });
  }

  static Future<File?> _pickFromGallery() async {
    final x = await ImagePicker().pickImage(
      source: ImageSource.gallery,
      maxWidth: 720,
      maxHeight: 720,
      imageQuality: 82,
    );
    return x == null ? null : File(x.path);
  }

  void _selectSizeKey(String sizeKey) {
    final normalized = WidgetSizeKeys.normalize(sizeKey);
    final saved = ref.read(homeWidgetSettingsProvider);
    // 아직 편집을 시작하지 않은 상태라면 해당 크기에 저장된 독립 스타일을 불러온다.
    if (!_isDirty &&
        widget.targetAppWidgetId == null &&
        saved.sizeConfigs.containsKey(normalized)) {
      final slot = saved.slotForSize(normalized);
      setState(() {
        _draft = slot.toSettings(
          widgetType: _widgetTypeForSize(
            normalized,
            slot.styleConfig.displayMode,
          ),
        );
        _customTitleController.text = _draft.effectiveStyle.customTitle ?? '';
      });
      return;
    }
    _updateStyle((s) => s.copyWith(widgetSizeKey: normalized));
  }

  Future<void> _applyToHomeWidget({
    required HomeWidgetSettings effectiveDraft,
    required List<WidgetDdayItem> allDdays,
    required List<PlanItem> plans,
    required List<WidgetCalendarEventItem> calendarEvents,
    required DateTime now,
  }) async {
    if (_isApplying) return;
    setState(() => _isApplying = true);
    try {
      final activeSizeKey = effectiveDraft.effectiveStyle.widgetSizeKey;
      final currentSaved = ref.read(homeWidgetSettingsProvider);
      // 선택한 크기(및 특정 appWidgetId)만 독립 저장하고 다른 크기 위젯 설정은 그대로 보존한다.
      final nextSettings = currentSaved.applySlotForSize(
        sizeKey: activeSizeKey,
        editedDraft: effectiveDraft,
        targetAppWidgetId: widget.targetAppWidgetId,
      );
      await ref
          .read(homeWidgetSettingsProvider.notifier)
          .applySettings(nextSettings);

      final service = widget.syncService ?? HomeWidgetSyncService.shared;
      if (widget.targetAppWidgetId != null) {
        await service.clearNativeInstanceStyleOverride(
          widget.targetAppWidgetId!,
        );
      }
      final fullPayload = buildHomeWidgetSyncPayload(
        allDdays: allDdays,
        plans: plans,
        settings: nextSettings,
        calendarEvents: calendarEvents,
        now: now,
      );
      await service.syncAll(fullPayload, force: true);
      if (!mounted) return;
      setState(() {
        _draft = effectiveDraft;
        _isDirty = false;
      });
      final sizeLabel = WidgetSizeKeys.labelFor(activeSizeKey);
      final msg = widget.targetAppWidgetId != null
          ? '선택한 $sizeLabel 위젯에 설정을 적용했어요.'
          : '$sizeLabel 위젯 설정을 적용했어요. 다른 크기 위젯은 기존 스타일이 유지돼요.';
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(msg),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('설정은 기기에 저장되었어요. 홈 위젯 갱신은 잠시 후 다시 반영돼요.'),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } finally {
      if (mounted) setState(() => _isApplying = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final categories =
        ref.watch(categoryListProvider).where((c) => !c.isDeleted).toList();
    final allDdays = ref.watch(allActiveWidgetDdaysProvider);
    final plans = ref.watch(planListProvider);
    final calendarEvents = ref.watch(widgetCalendarEventsProvider);
    final now = DateTime.now();

    final draftStyle = _draft.effectiveStyle;
    Category? selectedCategory;
    if (draftStyle.selectedCategoryId != null) {
      for (final c in categories) {
        if (c.id == draftStyle.selectedCategoryId) {
          selectedCategory = c;
          break;
        }
      }
    }

    // 선택된 카테고리 토큰/배경사진이 최신 상태와 어긋나지 않도록 실시간 보강
    WidgetStyleConfig previewStyle = draftStyle;
    if (selectedCategory != null) {
      final tokens = resolveCategoryWidgetThemeHexes(
        selectedCategory,
        selectedCategory.categoryKey,
      );
      final catPhoto = resolveCategoryBackgroundPhotoKey(selectedCategory);
      previewStyle = previewStyle.copyWith(
        categoryBackgroundColorHex: tokens.cardTintHex,
        categoryBorderColorHex: tokens.borderHex,
        categoryAccentTextColorHex: tokens.accentTextHex,
        categoryBackgroundPhotoPath: catPhoto,
        clearCategoryBackgroundPhotoPath: catPhoto == null,
      );
    }

    final effectiveDraft = _draft.copyWith(styleConfig: previewStyle);
    final previewPayload = buildHomeWidgetSyncPayload(
      allDdays: allDdays,
      plans: plans,
      settings: effectiveDraft,
      calendarEvents: calendarEvents,
      now: now,
    );

    // 선택 모드에 따라 미리보기 우측 리스트 / 와이드 리스트 스코프 결정
    final scopedUpcoming = selectedCategory != null
        ? allDdays.where((e) => e.categoryId == selectedCategory!.id).toList()
        : previewPayload.upcomingPayload.items;

    final activeThemeTokens = selectedCategory != null
        ? CategoryThemeTokens.fromCategory(selectedCategory)
        : null;
    final ctaColor =
        activeThemeTokens?.accentColor ?? const Color(0xFF191F28);
    final ctaFg = activeThemeTokens?.onAccentColor ?? Colors.white;

    final bool isPhotoBgMode =
        previewStyle.themePreset == WidgetThemePresetKeys.photo ||
            previewStyle.themePreset == WidgetThemePresetKeys.categoryPhoto;
    final selectedCategoryPhoto =
        resolveCategoryBackgroundPhotoKey(selectedCategory);

    return Scaffold(
      backgroundColor: const Color(0xFFF7F8FA),
      appBar: AppBar(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(
            Icons.arrow_back_ios_new_rounded,
            size: 20,
            color: AppColors.protoHeading,
          ),
          onPressed: () => Navigator.of(context).pop(),
        ),
        title: Text(
          widget.screenTitle,
          style: AppTypography.screenTitle.copyWith(fontSize: 18),
        ),
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.lg,
            AppSpacing.md,
            AppSpacing.lg,
            AppSpacing.xl,
          ),
          children: [
            // 0. 실제 데이터 & 실제 비율 스마트폰 배경 프리뷰 프레임
            WidgetPhonePreviewFrame(
              sizeKey: previewStyle.widgetSizeKey,
              displayMode: previewStyle.displayMode,
              pinnedItem: previewPayload.pinnedPayload.item,
              upcomingItems: scopedUpcoming,
              calendarPayload: previewPayload.calendarPayload,
              snapshot: previewPayload.legacySnapshot,
              style: previewPayload.effectiveStyle,
              now: now,
              isDarkWallpaper: _isDarkWallpaper,
              onWallpaperChanged: (dark) =>
                  setState(() => _isDarkWallpaper = dark),
              selectedCategoryName: selectedCategory?.name,
            ),
            const SizedBox(height: AppSpacing.lg),

            // 1단계 — 표시 대상 선택
            const _StepHeader(
              stepNumber: '1',
              title: '표시 대상 선택',
              subtitle: '전체 D-Day, 특정 카테고리, 또는 캘린더 중 원하는 구성을 고르세요',
            ),
            const SizedBox(height: AppSpacing.sm),
            _SectionCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      _DisplayModeButton(
                        key: const Key('widget-mode-all_dday'),
                        icon: Icons.auto_awesome_rounded,
                        label: '전체 D-Day',
                        selected:
                            previewStyle.displayMode == WidgetDisplayModes.allDday,
                        onTap: () => _selectDisplayMode(
                          WidgetDisplayModes.allDday,
                          categories,
                          allDdays,
                        ),
                      ),
                      const SizedBox(width: AppSpacing.xs),
                      _DisplayModeButton(
                        key: const Key('widget-mode-category'),
                        icon: Icons.grid_view_rounded,
                        label: '특정 카테고리',
                        selected: previewStyle.displayMode ==
                            WidgetDisplayModes.category,
                        onTap: () => _selectDisplayMode(
                          WidgetDisplayModes.category,
                          categories,
                          allDdays,
                        ),
                      ),
                      const SizedBox(width: AppSpacing.xs),
                      _DisplayModeButton(
                        key: const Key('widget-mode-calendar'),
                        icon: Icons.calendar_month_rounded,
                        label: '캘린더 보기',
                        selected: previewStyle.displayMode ==
                            WidgetDisplayModes.calendar,
                        onTap: () => _selectDisplayMode(
                          WidgetDisplayModes.calendar,
                          categories,
                          allDdays,
                        ),
                      ),
                    ],
                  ),

                  // 모드별 상세 선택 UI
                  if (previewStyle.displayMode == WidgetDisplayModes.allDday) ...[
                    const SizedBox(height: AppSpacing.md),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(AppSpacing.sm + 2),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF8FAFC),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: const Color(0xFFE5E8EB)),
                      ),
                      child: Row(
                        children: [
                          const Icon(
                            Icons.sort_rounded,
                            size: 18,
                            color: Color(0xFF4E5968),
                          ),
                          const SizedBox(width: AppSpacing.sm),
                          Expanded(
                            child: Text(
                              previewPayload.upcomingPayload.items.isEmpty
                                  ? '등록된 D-Day가 생기면 가까운 순으로 자동 표시돼요.'
                                  : '가까운 D-Day 순으로 자동 정렬돼요 (현재 ${previewPayload.upcomingPayload.items.length}건).',
                              style: AppTypography.caption.copyWith(
                                color: const Color(0xFF4E5968),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ] else if (previewStyle.displayMode ==
                      WidgetDisplayModes.category) ...[
                    const SizedBox(height: AppSpacing.md),
                    Text(
                      '카테고리 선택 (${categories.length}개)',
                      style: AppTypography.caption.copyWith(
                        fontWeight: FontWeight.w700,
                        color: const Color(0xFF4E5968),
                      ),
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    if (categories.isEmpty)
                      Padding(
                        padding:
                            const EdgeInsets.symmetric(vertical: AppSpacing.md),
                        child: Text(
                          '등록된 카테고리가 없어요. 홈에서 카테고리를 먼저 추가해 보세요.',
                          style: AppTypography.caption.copyWith(
                            color: const Color(0xFF8B95A1),
                          ),
                        ),
                      )
                    else
                      Wrap(
                        spacing: AppSpacing.sm,
                        runSpacing: AppSpacing.sm,
                        children: [
                          for (final cat in categories)
                            _CategorySelectorChip(
                              key: Key('widget-cat-chip-${cat.id}'),
                              category: cat,
                              itemCount: allDdays
                                  .where((e) => e.categoryId == cat.id)
                                  .length,
                              selected: selectedCategory?.id == cat.id,
                              onTap: () => _selectCategory(cat, allDdays),
                            ),
                        ],
                      ),

                    // 선택된 category_id의 D-Day / 기념일만 펼쳐서 선택
                    if (selectedCategory != null) ...[
                      const SizedBox(height: AppSpacing.md),
                      const Divider(height: 1, color: Color(0xFFF2F4F6)),
                      const SizedBox(height: AppSpacing.sm),
                      Text(
                        '${selectedCategory.name}의 D-Day · 기념일',
                        style: AppTypography.caption.copyWith(
                          fontWeight: FontWeight.w700,
                          color: const Color(0xFF333D4B),
                        ),
                      ),
                      const SizedBox(height: AppSpacing.xs),
                      if (scopedUpcoming.isEmpty)
                        Padding(
                          padding: const EdgeInsets.symmetric(
                            vertical: AppSpacing.sm,
                          ),
                          child: Text(
                            '이 카테고리에 등록된 D-Day가 아직 없어요.',
                            style: AppTypography.caption.copyWith(
                              color: const Color(0xFF8B95A1),
                            ),
                          ),
                        )
                      else
                        Column(
                          children: [
                            for (final item in scopedUpcoming)
                              _CategoryDdayRow(
                                key: Key('widget-cat-item-${item.id}'),
                                item: item,
                                selected:
                                    previewPayload.pinnedPayload.item?.id ==
                                        item.id,
                                onTap: () =>
                                    _selectCategoryItem(selectedCategory!, item),
                              ),
                          ],
                        ),
                    ],
                  ] else ...[
                    // 캘린더 보기 모드: 전체 또는 특정 category_id 필터
                    const SizedBox(height: AppSpacing.md),
                    Text(
                      '캘린더에 표시할 카테고리',
                      style: AppTypography.caption.copyWith(
                        fontWeight: FontWeight.w700,
                        color: const Color(0xFF4E5968),
                      ),
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    Wrap(
                      spacing: AppSpacing.sm,
                      runSpacing: AppSpacing.sm,
                      children: [
                        ChoiceChip(
                          key: const Key('widget-cal-cat-all'),
                          label: const Text('전체 일정'),
                          selected: selectedCategory == null,
                          onSelected: (_) => _updateStyle(
                            (s) => s.copyWith(clearSelectedCategoryId: true),
                          ),
                          selectedColor: const Color(0xFF191F28),
                          backgroundColor: const Color(0xFFF3F4F6),
                          labelStyle: AppTypography.caption.copyWith(
                            fontWeight: FontWeight.w700,
                            color: selectedCategory == null
                                ? Colors.white
                                : const Color(0xFF333D4B),
                          ),
                          side: BorderSide.none,
                        ),
                        for (final cat in categories)
                          _CategorySelectorChip(
                            key: Key('widget-cal-cat-${cat.id}'),
                            category: cat,
                            itemCount: allDdays
                                .where((e) => e.categoryId == cat.id)
                                .length,
                            selected: selectedCategory?.id == cat.id,
                            onTap: () => _selectCategory(cat, allDdays),
                          ),
                      ],
                    ),
                  ],

                  // 세부 표시 옵션 (접이식: 커스텀 제목 / 내 일정만 보기 / 목표 날짜 / 아이콘)
                  const SizedBox(height: AppSpacing.md),
                  const Divider(height: 1, color: Color(0xFFF2F4F6)),
                  InkWell(
                    key: const Key('widget-advanced-options-toggle'),
                    onTap: () => setState(
                      () => _showAdvancedOptions = !_showAdvancedOptions,
                    ),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(
                        minHeight: AppSpacing.minTouchTarget,
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              '세부 표시 옵션 (제목·날짜·아이콘·필터)',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AppTypography.caption.copyWith(
                                fontWeight: FontWeight.w700,
                                color: const Color(0xFF4E5968),
                              ),
                            ),
                          ),
                          const SizedBox(width: AppSpacing.xs),
                          Icon(
                            _showAdvancedOptions
                                ? Icons.keyboard_arrow_up_rounded
                                : Icons.keyboard_arrow_down_rounded,
                            size: 20,
                            color: const Color(0xFF6B7684),
                          ),
                        ],
                      ),
                    ),
                  ),
                  if (_showAdvancedOptions) ...[
                    const SizedBox(height: AppSpacing.xs),
                    TextField(
                      key: const Key('widget-custom-title-field'),
                      controller: _customTitleController,
                      maxLength: 24,
                      textInputAction: TextInputAction.done,
                      style: AppTypography.body.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                      decoration: InputDecoration(
                        isDense: true,
                        counterText: '',
                        labelText: '위젯 표시 제목 직접 입력 (이모지 가능)',
                        hintText: '비우면 원본 제목을 그대로 사용해요',
                        filled: true,
                        fillColor: const Color(0xFFF8FAFC),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10),
                          borderSide:
                              const BorderSide(color: Color(0xFFE5E8EB)),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10),
                          borderSide:
                              const BorderSide(color: Color(0xFFE5E8EB)),
                        ),
                        suffixIcon: _customTitleController.text.isNotEmpty
                            ? IconButton(
                                key: const Key('widget-custom-title-clear-btn'),
                                icon: const Icon(
                                  Icons.cancel_rounded,
                                  size: 18,
                                  color: Color(0xFF9CA3AF),
                                ),
                                onPressed: () {
                                  _customTitleController.clear();
                                  _updateStyle(
                                    (s) => s.copyWith(clearCustomTitle: true),
                                  );
                                },
                              )
                            : null,
                      ),
                      onChanged: (value) {
                        final trimmed = value.trim();
                        _updateStyle(
                          (s) => trimmed.isEmpty
                              ? s.copyWith(clearCustomTitle: true)
                              : s.copyWith(customTitle: trimmed),
                        );
                      },
                    ),
                    SwitchListTile.adaptive(
                      key: const Key('widget-my-events-only-switch'),
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      value: previewStyle.myEventsOnly,
                      activeTrackColor: ctaColor,
                      title: Text(
                        '내 일정만 보기',
                        style: AppTypography.body
                            .copyWith(fontWeight: FontWeight.w600),
                      ),
                      subtitle: Text(
                        '공유 모임·커플 일정을 숨기고 내 개인 일정만 표시해요',
                        style: AppTypography.caption
                            .copyWith(color: const Color(0xFF6B7684)),
                      ),
                      onChanged: (val) =>
                          _updateStyle((s) => s.copyWith(myEventsOnly: val)),
                    ),
                    SwitchListTile.adaptive(
                      key: const Key('widget-show-date-switch'),
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      value: previewStyle.showDate,
                      activeTrackColor: ctaColor,
                      title: Text(
                        '목표 날짜 함께 표시',
                        style: AppTypography.body
                            .copyWith(fontWeight: FontWeight.w600),
                      ),
                      onChanged: (val) =>
                          _updateStyle((s) => s.copyWith(showDate: val)),
                    ),
                    ListTile(
                      key: const Key('widget-icon-tile'),
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      leading: HaruChipIconViewer(
                        iconKey: previewPayload.legacySnapshot.iconKey,
                        size: 32,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      title: Text(
                        '위젯 아이콘 · ${HaruChipIconRegistry.labelForKey(previewPayload.legacySnapshot.iconKey)}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTypography.body
                            .copyWith(fontWeight: FontWeight.w600),
                      ),
                      trailing: _draft.iconKey == null
                          ? const Icon(
                              Icons.chevron_right_rounded,
                              color: Color(0xFF8B95A1),
                            )
                          : TextButton(
                              onPressed: () =>
                                  _updateDraft((c) => c.copyWith(clearIcon: true)),
                              child: const Text('기본'),
                            ),
                      onTap: () async {
                        final picked = await showHaruChipIconPicker(
                          context,
                          initialIconKey: _draft.iconKey,
                          title: '위젯 아이콘',
                        );
                        if (picked != null) {
                          _updateDraft((c) => c.copyWith(iconKey: picked));
                        }
                      },
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.lg),

            // 2단계 — 위젯 크기 선택
            _StepHeader(
              stepNumber: '2',
              title: '위젯 크기 선택',
              subtitle: widget.targetAppWidgetId != null
                  ? '선택한 홈 위젯(${WidgetSizeKeys.labelFor(previewStyle.widgetSizeKey)}) 전용으로 독립 저장돼요'
                  : '크기별로 스타일이 독립 저장돼요 (${WidgetSizeKeys.labelFor(previewStyle.widgetSizeKey)} 편집 중)',
            ),
            const SizedBox(height: AppSpacing.sm),
            _SectionCard(
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    for (final sizeKey in WidgetSizeKeys.ordered) ...[
                      _SizeOptionCard(
                        key: Key('widget-size-$sizeKey'),
                        sizeKey: sizeKey,
                        selected: previewStyle.widgetSizeKey == sizeKey,
                        accentColor: ctaColor,
                        onTap: () => _selectSizeKey(sizeKey),
                      ),
                      if (sizeKey != WidgetSizeKeys.ordered.last)
                        const SizedBox(width: AppSpacing.sm),
                    ],
                  ],
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.lg),

            // 3단계 — 배경 & 스타일 꾸미기
            const _StepHeader(
              stepNumber: '3',
              title: '배경 & 스타일 꾸미기',
              subtitle: '화이트 · 투명 글래스 · 카테고리 테마 · 6×6 단색 · 배경 사진을 자유롭게 꾸며보세요',
            ),
            const SizedBox(height: AppSpacing.sm),
            _SectionCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    spacing: AppSpacing.sm,
                    runSpacing: AppSpacing.sm,
                    children: [
                      _BgModeChip(
                        key: const Key('widget-bg-white'),
                        icon: Icons.crop_square_rounded,
                        label: '화이트',
                        selected: previewStyle.themePreset ==
                            WidgetThemePresetKeys.white,
                        onTap: () => _selectBackgroundMode(
                          WidgetThemePresetKeys.white,
                          activeCategory: selectedCategory,
                        ),
                      ),
                      _BgModeChip(
                        key: const Key('widget-bg-glass'),
                        icon: Icons.blur_on_rounded,
                        label: '투명/글래스',
                        selected: previewStyle.themePreset ==
                            WidgetThemePresetKeys.glass,
                        onTap: () => _selectBackgroundMode(
                          WidgetThemePresetKeys.glass,
                          activeCategory: selectedCategory,
                        ),
                      ),
                      _BgModeChip(
                        key: const Key('widget-bg-category_color'),
                        icon: Icons.auto_awesome_mosaic_rounded,
                        label: '카테고리 테마',
                        selected: previewStyle.themePreset ==
                            WidgetThemePresetKeys.categoryColor,
                        swatchColor: WidgetPreviewPalette.parseHex(
                          previewStyle.effectiveCategoryColorHex,
                          const Color(0xFFF7E4E6),
                        ),
                        onTap: () => _selectBackgroundMode(
                          WidgetThemePresetKeys.categoryColor,
                          activeCategory: selectedCategory,
                        ),
                      ),
                      _BgModeChip(
                        key: const Key('widget-bg-custom_color'),
                        icon: Icons.palette_outlined,
                        label: '단색 지정',
                        selected: previewStyle.themePreset ==
                            WidgetThemePresetKeys.customColor,
                        swatchColor: previewStyle.customBackgroundColorHex != null
                            ? WidgetPreviewPalette.parseHex(
                                previewStyle.effectiveCustomBackgroundColorHex,
                                const Color(0xFFF2F4F8),
                              )
                            : null,
                        onTap: () => _selectBackgroundMode(
                          WidgetThemePresetKeys.customColor,
                          activeCategory: selectedCategory,
                        ),
                      ),
                      _BgModeChip(
                        key: const Key('widget-bg-photo'),
                        icon: Icons.photo_outlined,
                        label: '배경 사진',
                        selected: isPhotoBgMode,
                        onTap: () => _selectBackgroundMode(
                          _draft.photoKey != null
                              ? WidgetThemePresetKeys.photo
                              : (selectedCategoryPhoto != null
                                  ? WidgetThemePresetKeys.categoryPhoto
                                  : WidgetThemePresetKeys.photo),
                          activeCategory: selectedCategory,
                        ),
                      ),
                    ],
                  ),

                  // 사용자 지정 단색: 기존 6×6 팔레트 재사용
                  if (previewStyle.themePreset ==
                      WidgetThemePresetKeys.customColor) ...[
                    const SizedBox(height: AppSpacing.md),
                    Text(
                      '6×6 컬러 팔레트에서 배경색 선택',
                      style: AppTypography.caption.copyWith(
                        fontWeight: FontWeight.w700,
                        color: const Color(0xFF4E5968),
                      ),
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    ThemedColorPaletteGrid(
                      compact: true,
                      selectedHex: previewStyle.effectiveCustomBackgroundColorHex,
                      onColorSelected: (hex) => _updateStyle(
                        (s) => s.copyWith(
                          themePreset: WidgetThemePresetKeys.customColor,
                          customBackgroundColorHex: hex,
                        ),
                      ),
                    ),
                  ],

                  // 배경 사진 옵션: ① 카테고리 배경 사진 불러오기 ② 갤러리 사진 선택 ③ 오버레이 톤·투명도
                  if (isPhotoBgMode) ...[
                    const SizedBox(height: AppSpacing.md),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton.icon(
                            key: const Key('widget-photo-from-category-btn'),
                            onPressed: () =>
                                _applyCategoryPhoto(selectedCategory),
                            icon: const Icon(Icons.collections_outlined, size: 17),
                            label: Text(
                              selectedCategoryPhoto != null
                                  ? '카테고리 사진 적용'
                                  : '카테고리 사진 없음',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            style: OutlinedButton.styleFrom(
                              minimumSize: const Size(0, AppSpacing.minTouchTarget),
                              foregroundColor: selectedCategoryPhoto != null
                                  ? const Color(0xFF191F28)
                                  : const Color(0xFF8B95A1),
                              side: BorderSide(
                                color: previewStyle.themePreset ==
                                            WidgetThemePresetKeys.categoryPhoto &&
                                        selectedCategoryPhoto != null
                                    ? const Color(0xFF191F28)
                                    : const Color(0xFFE5E8EB),
                              ),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: AppSpacing.sm),
                        Expanded(
                          child: OutlinedButton.icon(
                            key: const Key('widget-photo-from-gallery-btn'),
                            onPressed: _pickGalleryPhoto,
                            icon: const Icon(Icons.add_photo_alternate_outlined,
                                size: 17),
                            label: Text(
                              _draft.photoKey != null ? '갤러리 사진 변경' : '갤러리에서 선택',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            style: OutlinedButton.styleFrom(
                              minimumSize: const Size(0, AppSpacing.minTouchTarget),
                              foregroundColor: const Color(0xFF191F28),
                              side: BorderSide(
                                color: previewStyle.themePreset ==
                                            WidgetThemePresetKeys.photo &&
                                        _draft.photoKey != null
                                    ? const Color(0xFF191F28)
                                    : const Color(0xFFE5E8EB),
                              ),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                    if (_draft.photoKey != null ||
                        previewStyle.hasCategoryPhoto) ...[
                      const SizedBox(height: AppSpacing.sm),
                      Row(
                        children: [
                          Text(
                            '사진 오버레이 톤',
                            style: AppTypography.caption.copyWith(
                              fontWeight: FontWeight.w700,
                              color: const Color(0xFF4E5968),
                            ),
                          ),
                          const Spacer(),
                          ChoiceChip(
                            key: const Key('widget-photo-overlay-dark'),
                            label: const Text('어둡게'),
                            selected: !previewStyle.isLightPhotoOverlay,
                            onSelected: (_) => _updateStyle(
                              (s) => s.copyWith(
                                photoOverlayMode: WidgetPhotoOverlayModes.dark,
                              ),
                            ),
                            selectedColor: const Color(0xFF191F28),
                            backgroundColor: const Color(0xFFF3F4F6),
                            labelStyle: AppTypography.micro.copyWith(
                              fontWeight: FontWeight.w700,
                              color: !previewStyle.isLightPhotoOverlay
                                  ? Colors.white
                                  : const Color(0xFF333D4B),
                            ),
                            side: BorderSide.none,
                            visualDensity: VisualDensity.compact,
                          ),
                          const SizedBox(width: AppSpacing.xs),
                          ChoiceChip(
                            key: const Key('widget-photo-overlay-light'),
                            label: const Text('밝게'),
                            selected: previewStyle.isLightPhotoOverlay,
                            onSelected: (_) => _updateStyle(
                              (s) => s.copyWith(
                                photoOverlayMode: WidgetPhotoOverlayModes.light,
                              ),
                            ),
                            selectedColor: const Color(0xFF191F28),
                            backgroundColor: const Color(0xFFF3F4F6),
                            labelStyle: AppTypography.micro.copyWith(
                              fontWeight: FontWeight.w700,
                              color: previewStyle.isLightPhotoOverlay
                                  ? Colors.white
                                  : const Color(0xFF333D4B),
                            ),
                            side: BorderSide.none,
                            visualDensity: VisualDensity.compact,
                          ),
                          if (_draft.photoKey != null) ...[
                            const SizedBox(width: AppSpacing.xs),
                            TextButton(
                              key: const Key('widget-photo-remove-btn'),
                              onPressed: _removePhoto,
                              child: const Text(
                                '제거',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: Color(0xFF6B7684),
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ],
                  ],

                  // 투명도 / 오버레이 슬라이더 (드래그 중 로컬 초안만 갱신 → 네이티브 동기화 0회)
                  const Divider(height: AppSpacing.lg, color: Color(0xFFF2F4F6)),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          isPhotoBgMode
                              ? '사진 오버레이 투명도 (가독성 조절)'
                              : '배경 불투명도 (투명 0% ↔ 불투명 100%)',
                          style: AppTypography.body.copyWith(
                            fontWeight: FontWeight.w600,
                            fontSize: 13.5,
                          ),
                        ),
                      ),
                      Text(
                        '${(previewStyle.opacity * 100).round()}%',
                        style: AppTypography.caption.copyWith(
                          fontWeight: FontWeight.w800,
                          color: const Color(0xFF191F28),
                        ),
                      ),
                    ],
                  ),
                  SliderTheme(
                    data: SliderTheme.of(context).copyWith(
                      activeTrackColor: ctaColor,
                      inactiveTrackColor: const Color(0xFFE5E8EB),
                      thumbColor: ctaColor,
                      trackHeight: 4,
                    ),
                    child: Slider(
                      key: const Key('widget-opacity-slider'),
                      value: previewStyle.opacity.clamp(0.0, 1.0),
                      min: 0.0,
                      max: 1.0,
                      divisions: 20,
                      onChanged: (v) =>
                          _updateStyle((s) => s.copyWith(opacity: v)),
                    ),
                  ),

                  // 글자색 대비 옵션
                  const SizedBox(height: AppSpacing.xs),
                  Text(
                    '글자색',
                    style: AppTypography.caption.copyWith(
                      fontWeight: FontWeight.w700,
                      color: const Color(0xFF4E5968),
                    ),
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  Wrap(
                    spacing: AppSpacing.xs,
                    runSpacing: AppSpacing.xs,
                    children: [
                      for (final entry in const [
                        (WidgetTextColorModes.auto, '자동(대비)'),
                        (WidgetTextColorModes.white, '화이트'),
                        (WidgetTextColorModes.black, '블랙'),
                        (WidgetTextColorModes.accent, '포인트'),
                      ])
                        ChoiceChip(
                          key: Key('widget-text-mode-${entry.$1}'),
                          label: Text(entry.$2),
                          selected: previewStyle.textColorMode == entry.$1,
                          onSelected: (_) => _updateStyle(
                            (s) => s.copyWith(textColorMode: entry.$1),
                          ),
                          selectedColor: const Color(0xFF191F28),
                          backgroundColor: const Color(0xFFF3F4F6),
                          labelStyle: AppTypography.caption.copyWith(
                            fontWeight: FontWeight.w700,
                            color: previewStyle.textColorMode == entry.$1
                                ? Colors.white
                                : const Color(0xFF333D4B),
                          ),
                          side: BorderSide.none,
                          visualDensity: VisualDensity.compact,
                        ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.lg),

            // 스마트폰 홈/잠금화면 위젯 설치 가이드
            _SectionCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '스마트폰 홈/잠금화면에 위젯 추가하는 법',
                    style: AppTypography.cardTitle.copyWith(fontSize: 14.5),
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  Text(
                    '• Android: 홈 화면 빈 공간을 길게 누름 → [위젯] → [하루칩]에서 원하는 크기(2×1·2×2·4×1·4×2)를 추가하세요.\n'
                    '• iOS: 홈·잠금화면 편집 → 좌상단 [+] → [하루칩] 검색 후 원하는 크기(잠금화면·소형·중형·대형)를 추가하세요.\n'
                    '• 아래 [위젯에 적용]을 누르면 지금 꾸민 스타일과 선택한 카테고리가 홈 위젯에 즉시 반영돼요.',
                    style: AppTypography.caption.copyWith(
                      color: const Color(0xFF4E5968),
                      height: 1.55,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
      bottomNavigationBar: SafeArea(
        top: false,
        child: Container(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.lg,
            AppSpacing.sm,
            AppSpacing.lg,
            AppSpacing.md,
          ),
          decoration: const BoxDecoration(
            color: Colors.white,
            border: Border(top: BorderSide(color: Color(0xFFE5E8EB))),
          ),
          child: SizedBox(
            height: AppSpacing.minTouchTarget + 4,
            child: ElevatedButton.icon(
              key: const Key('widget-apply-button'),
              onPressed: _isApplying
                  ? null
                  : () => _applyToHomeWidget(
                        effectiveDraft: effectiveDraft,
                        allDdays: allDdays,
                        plans: plans,
                        calendarEvents: calendarEvents,
                        now: now,
                      ),
              icon: _isApplying
                  ? SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: ctaFg,
                      ),
                    )
                  : const Icon(Icons.check_circle_outline_rounded, size: 20),
              label: Text(
                _isApplying
                    ? '위젯에 적용하는 중...'
                    : (_isDirty ? '위젯에 적용' : '위젯에 적용 (최신 상태)'),
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                ),
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor: ctaColor,
                foregroundColor: ctaFg,
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _StepHeader extends StatelessWidget {
  const _StepHeader({
    required this.stepNumber,
    required this.title,
    required this.subtitle,
  });

  final String stepNumber;
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Container(
              width: 22,
              height: 22,
              alignment: Alignment.center,
              decoration: const BoxDecoration(
                color: Color(0xFF191F28),
                shape: BoxShape.circle,
              ),
              child: Text(
                stepNumber,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 11.5,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
            const SizedBox(width: AppSpacing.xs + 2),
            Expanded(
              child: Text(
                title,
                style: AppTypography.sectionTitle.copyWith(fontSize: 15.5),
              ),
            ),
          ],
        ),
        const SizedBox(height: 3),
        Text(
          subtitle,
          style: AppTypography.caption.copyWith(color: const Color(0xFF6B7684)),
        ),
      ],
    );
  }
}

class _SectionCard extends StatelessWidget {
  const _SectionCard({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFFE5E8EB)),
      ),
      child: child,
    );
  }
}

class _DisplayModeButton extends StatelessWidget {
  const _DisplayModeButton({
    super.key,
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          constraints: const BoxConstraints(minHeight: AppSpacing.minTouchTarget),
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
          decoration: BoxDecoration(
            color: selected ? const Color(0xFF191F28) : const Color(0xFFF4F6F8),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                icon,
                size: 18,
                color: selected ? Colors.white : const Color(0xFF4E5968),
              ),
              const SizedBox(height: 3),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                  color: selected ? Colors.white : const Color(0xFF333D4B),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CategorySelectorChip extends StatelessWidget {
  const _CategorySelectorChip({
    super.key,
    required this.category,
    required this.itemCount,
    required this.selected,
    required this.onTap,
  });

  final Category category;
  final int itemCount;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = CategoryThemeTokens.fromCategory(category);
    final rawIcon = category.skinTheme?.accentEmoji.trim().isNotEmpty == true
        ? category.skinTheme!.accentEmoji.trim()
        : category.icon;
    final iconKey = HaruChipIconRegistry.upgradeLegacyCategoryIcon(
      category.categoryKey,
      rawIcon,
    );

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        constraints: const BoxConstraints(minHeight: 40),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
        decoration: BoxDecoration(
          color: selected ? tokens.cardTintStrongColor : tokens.cardTintColor,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: selected ? tokens.accentColor : tokens.borderColor,
            width: selected ? 1.6 : 1,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            HaruChipIconViewer(
              iconKey: iconKey,
              size: 18,
              borderRadius: BorderRadius.circular(5),
            ),
            const SizedBox(width: 6),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 120),
              child: Text(
                category.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                  color: tokens.accentTextColor,
                ),
              ),
            ),
            const SizedBox(width: 5),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
              decoration: BoxDecoration(
                color: selected
                    ? tokens.accentColor
                    : tokens.borderAndBadgeColor,
                borderRadius: BorderRadius.circular(999),
              ),
              child: Text(
                '$itemCount',
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w800,
                  color: selected ? tokens.onAccentColor : tokens.accentTextColor,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CategoryDdayRow extends StatelessWidget {
  const _CategoryDdayRow({
    super.key,
    required this.item,
    required this.selected,
    required this.onTap,
  });

  final WidgetDdayItem item;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final accent = WidgetPreviewPalette.parseHex(
      item.accentColorHex,
      const Color(0xFF191F28),
    );
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        constraints: const BoxConstraints(minHeight: AppSpacing.minTouchTarget),
        margin: const EdgeInsets.only(top: AppSpacing.xs),
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.sm + 2,
          vertical: AppSpacing.sm,
        ),
        decoration: BoxDecoration(
          color: selected ? const Color(0xFFF8FAFC) : Colors.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: selected ? accent : const Color(0xFFE5E8EB),
            width: selected ? 1.5 : 1,
          ),
        ),
        child: Row(
          children: [
            Icon(
              selected
                  ? Icons.check_circle_rounded
                  : Icons.radio_button_unchecked_rounded,
              size: 19,
              color: selected ? accent : const Color(0xFFCBD5E1),
            ),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    item.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTypography.body.copyWith(
                      fontWeight: FontWeight.w700,
                      fontSize: 13.5,
                    ),
                  ),
                  Text(
                    item.subtitle?.isNotEmpty == true
                        ? item.subtitle!
                        : item.formattedDateWithWeekday,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTypography.micro.copyWith(
                      color: const Color(0xFF6B7684),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: AppSpacing.sm),
            Text(
              item.ddayText,
              style: AppTypography.body.copyWith(
                fontWeight: FontWeight.w800,
                color: accent,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SizeOptionCard extends StatelessWidget {
  const _SizeOptionCard({
    super.key,
    required this.sizeKey,
    required this.selected,
    required this.accentColor,
    required this.onTap,
  });

  final String sizeKey;
  final bool selected;
  final Color accentColor;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final (int cols, int rows) = switch (sizeKey) {
      WidgetSizeKeys.size1x1 => (1, 1),
      WidgetSizeKeys.size2x1 => (2, 1),
      WidgetSizeKeys.size2x2 => (2, 2),
      WidgetSizeKeys.size4x1 => (4, 1),
      WidgetSizeKeys.size4x2 => (4, 2),
      _ => (2, 2),
    };
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Container(
        width: 92,
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
        decoration: BoxDecoration(
          color: selected ? const Color(0xFFF8FAFC) : Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: selected ? accentColor : const Color(0xFFE5E8EB),
            width: selected ? 1.8 : 1,
          ),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              height: 26,
              child: Center(
                child: Container(
                  width: cols * 12.0,
                  height: rows * 11.0,
                  decoration: BoxDecoration(
                    color: selected
                        ? accentColor.withValues(alpha: 0.18)
                        : const Color(0xFFF2F4F6),
                    borderRadius: BorderRadius.circular(5),
                    border: Border.all(
                      color: selected ? accentColor : const Color(0xFFCBD5E1),
                      width: 1.2,
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 6),
            Text(
              WidgetSizeKeys.labelFor(sizeKey),
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w800,
                color: selected ? accentColor : const Color(0xFF191F28),
              ),
            ),
            const SizedBox(height: 2),
            Text(
              WidgetSizeKeys.subtitleFor(sizeKey),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 10,
                fontWeight: FontWeight.w600,
                color: Color(0xFF6B7684),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _BgModeChip extends StatelessWidget {
  const _BgModeChip({
    super.key,
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
    this.swatchColor,
  });

  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;
  final Color? swatchColor;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        constraints: const BoxConstraints(minHeight: 40),
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
        decoration: BoxDecoration(
          color: selected ? const Color(0xFF191F28) : const Color(0xFFF4F6F8),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (swatchColor != null)
              Container(
                width: 14,
                height: 14,
                decoration: BoxDecoration(
                  color: swatchColor,
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: selected
                        ? Colors.white
                        : Colors.black.withValues(alpha: 0.16),
                  ),
                ),
              )
            else
              Icon(
                icon,
                size: 16,
                color: selected ? Colors.white : const Color(0xFF4E5968),
              ),
            const SizedBox(width: 6),
            Text(
              label,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
                color: selected ? Colors.white : const Color(0xFF333D4B),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
