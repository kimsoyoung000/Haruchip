import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

import '../../../core/icons/haruchip_icon_picker.dart';
import '../../../core/icons/haruchip_icon_registry.dart';
import '../../../core/icons/haruchip_icon_viewer.dart';
import '../../../core/models/widget_config_model.dart';
import '../../../design_system/app_spacing.dart';
import '../../../design_system/app_typography.dart';
import '../../../design_system/colors.dart';
import '../logic/home_widget_data.dart';
import '../providers/home_widget_provider.dart';
import '../widgets/dday_picker_bottom_sheet.dart';
import '../widgets/widget_preview_cards.dart';
import '../widgets/widget_store_sheet.dart';

/// 하루칩 '위젯 갤러리 + 기본 프리셋 설정' 화면.
///
/// - 상단: 선택한 위젯의 실시간 미리보기 (현재 스타일·커스텀 제목·내 일정만 보기 반영)
/// - 섹션 1: 위젯 갤러리 (보유 무료 위젯 6종 + 추후 스토어 확장 위젯)
/// - 섹션 2: 기본 프리셋 설정 (카테고리 필터 D-Day 선택 시트, 커스텀 이모지 제목, 내 일정만 보기, 날짜/아이콘)
/// - 섹션 3: 위젯 스타일·배경·투명도·글자색 커스텀 (화이트/블랙/투명 글래스/사진 배경 + 스토어 테마 예고)
class HomeWidgetSettingsScreen extends ConsumerStatefulWidget {
  const HomeWidgetSettingsScreen({super.key, this.pickImage});

  /// 테스트용 사진 선택 대체 (기본: 기기 앨범)
  final Future<File?> Function()? pickImage;

  @override
  ConsumerState<HomeWidgetSettingsScreen> createState() =>
      _HomeWidgetSettingsScreenState();
}

class _HomeWidgetSettingsScreenState
    extends ConsumerState<HomeWidgetSettingsScreen> {
  String _selectedWidgetType = WidgetTypes.pinnedDday;
  int _galleryTabIndex = 0; // 0: 보유 위젯, 1: 위젯 스토어
  late final TextEditingController _customTitleController;

  @override
  void initState() {
    super.initState();
    final initialTitle =
        ref.read(homeWidgetSettingsProvider).effectiveStyle.customTitle ?? '';
    _customTitleController = TextEditingController(text: initialTitle);
  }

  @override
  void dispose() {
    _customTitleController.dispose();
    super.dispose();
  }

  Future<void> _onTapGalleryItem(WidgetCatalogItem item) async {
    if (!item.isUnlocked) {
      await showWidgetStoreComingSoonSheet(
        context,
        title: item.name,
        description: item.description,
        priceLabel: item.priceLabel,
        sizeLabel: item.sizeLabel,
        storeProductId: item.storeProductId,
      );
      return;
    }
    setState(() => _selectedWidgetType = item.widgetType);
  }

  Future<void> _onTapThemePreset(WidgetThemePreset preset) async {
    if (!preset.isUnlocked) {
      await showWidgetStoreComingSoonSheet(
        context,
        title: preset.name,
        description: preset.description,
        priceLabel: preset.priceLabel,
        storeProductId: preset.storeProductId,
      );
      return;
    }
    await ref.read(homeWidgetSettingsProvider.notifier).applyThemePreset(preset);
  }

  Future<void> _pickAndApplyPhoto() async {
    final file = await (widget.pickImage ?? _pickFromGallery)();
    if (file == null) return;
    final key = await HaruChipIconSandbox.savePhotoToSandbox(file);
    if (key != null) {
      await ref.read(homeWidgetSettingsProvider.notifier).setPhoto(key);
    } else if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('사진을 불러오지 못했어요. jpg·png 사진을 골라주세요.'),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  static Future<File?> _pickFromGallery() async {
    // 네이티브 위젯 비트맵 메모리·바인더 한도를 넘지 않도록 저용량 리사이징
    final x = await ImagePicker().pickImage(
      source: ImageSource.gallery,
      maxWidth: 720,
      maxHeight: 720,
      imageQuality: 82,
    );
    return x == null ? null : File(x.path);
  }

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(homeWidgetSettingsProvider);
    final payload = ref.watch(homeWidgetSyncPayloadProvider);
    final snapshot = payload.legacySnapshot;
    final allDdays = ref.watch(allActiveWidgetDdaysProvider);
    final catalog = ref.watch(widgetCatalogProvider);
    final presets = ref.watch(widgetThemePresetsProvider);
    final notifier = ref.read(homeWidgetSettingsProvider.notifier);

    final style = payload.effectiveStyle;
    final pinnedItem = payload.pinnedPayload.item;
    final upcomingItems = payload.upcomingPayload.items;
    final now = DateTime.now();

    final ownedCatalog = catalog.where((c) => c.isUnlocked).toList();
    final storeCatalog = catalog.where((c) => !c.isUnlocked).toList();
    final activeCatalog = ownedCatalog.firstWhere(
      (c) => c.widgetType == _selectedWidgetType,
      orElse: () => ownedCatalog.first,
    );

    const showOpacitySlider = true;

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
          '홈·잠금화면 위젯',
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
            // 1. 실시간 위젯 미리보기 스테이지
            _PreviewStageCard(
              activeItem: activeCatalog,
              pinnedItem: pinnedItem,
              calendarPayload: payload.calendarPayload,
              snapshot: snapshot,
              style: style,
              now: now,
            ),
            const SizedBox(height: AppSpacing.lg),

            // 2. 위젯 갤러리 (내 보유 위젯 6종 vs 스토어 위젯)
            _SectionHeader(
              title: '위젯 갤러리',
              subtitle: '원하는 위젯을 눌러 미리보고, 홈·잠금화면에서 추가해 보세요',
            ),
            const SizedBox(height: AppSpacing.sm),
            _GallerySectionCard(
              galleryTabIndex: _galleryTabIndex,
              onTabChanged: (idx) => setState(() => _galleryTabIndex = idx),
              ownedItems: ownedCatalog,
              storeItems: storeCatalog,
              selectedWidgetType: _selectedWidgetType,
              onTapItem: _onTapGalleryItem,
            ),
            const SizedBox(height: AppSpacing.lg),

            // 3. 기본 프리셋 설정 (D-Day 선택 바텀시트 + 커스텀 이모지 제목 + 내 일정만 보기)
            _SectionHeader(
              title: '기본 프리셋 설정',
              subtitle: '여기에 저장한 기본값으로 홈·잠금화면 위젯이 바로 표시돼요',
            ),
            const SizedBox(height: AppSpacing.sm),
            _CardContainer(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // 3-1) 고정할 D-Day 선택 (긴 라디오 리스트 제거 → 카테고리 필터 바텀시트)
                  InkWell(
                    key: const Key('widget-dday-picker-trigger'),
                    onTap: () async {
                      final result = await showWidgetDdayPickerSheet(
                        context,
                        allDdays: allDdays,
                        currentPlanId: settings.planId,
                        autoPreviewDdayText: upcomingItems.isNotEmpty
                            ? upcomingItems.first.ddayText
                            : null,
                      );
                      if (result == null || !result.selected) return;
                      await notifier.selectPinnedItem(
                        itemId: result.item?.id,
                        categoryId: result.item?.categoryId,
                      );
                    },
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(
                        minHeight: AppSpacing.minTouchTarget,
                      ),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: AppSpacing.md,
                          vertical: AppSpacing.sm,
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    '고정할 D-Day',
                                    style: AppTypography.caption.copyWith(
                                      color: const Color(0xFF6B7684),
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Row(
                                    children: [
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 6,
                                          vertical: 2,
                                        ),
                                        decoration: BoxDecoration(
                                          color: const Color(0xFFF2F4F6),
                                          borderRadius:
                                              BorderRadius.circular(5),
                                        ),
                                        child: Text(
                                          settings.planId == null
                                              ? '자동'
                                              : (pinnedItem?.categoryName ??
                                                  '일정'),
                                          style: AppTypography.micro.copyWith(
                                            fontWeight: FontWeight.w700,
                                            color: const Color(0xFF4E5968),
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 6),
                                      Expanded(
                                        child: Text(
                                          settings.planId == null
                                              ? '가장 가까운 D-Day (자동)'
                                              : (pinnedItem?.title ?? '자동 선택'),
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: AppTypography.body.copyWith(
                                            fontWeight: FontWeight.w600,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                            if (pinnedItem != null) ...[
                              const SizedBox(width: AppSpacing.sm),
                              Text(
                                pinnedItem.ddayText,
                                style: AppTypography.body.copyWith(
                                  fontWeight: FontWeight.w800,
                                  color: WidgetPreviewPalette.parseHex(
                                    pinnedItem.accentColorHex,
                                    const Color(0xFF1E293B),
                                  ),
                                ),
                              ),
                            ],
                            const SizedBox(width: AppSpacing.xs),
                            const Icon(
                              Icons.chevron_right_rounded,
                              size: 20,
                              color: Color(0xFF8B95A1),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  const Divider(height: 1, color: Color(0xFFF2F4F6)),

                  // 3-2) 위젯 표시 제목 직접 입력 (이모지 지원)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(
                      AppSpacing.md,
                      AppSpacing.sm,
                      AppSpacing.md,
                      AppSpacing.md,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '위젯 표시 제목 직접 입력 (이모지 가능)',
                          style: AppTypography.caption.copyWith(
                            color: const Color(0xFF6B7684),
                            fontWeight: FontWeight.w600,
                          ),
                        ),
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
                            hintText: '예: 🐻♥🐰 함께한 날 (비우면 원본 제목)',
                            hintStyle: AppTypography.caption.copyWith(
                              color: const Color(0xFF9CA3AF),
                            ),
                            filled: true,
                            fillColor: const Color(0xFFF8FAFC),
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: AppSpacing.md,
                              vertical: 11,
                            ),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(10),
                              borderSide: const BorderSide(
                                color: Color(0xFFE5E8EB),
                              ),
                            ),
                            enabledBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(10),
                              borderSide: const BorderSide(
                                color: Color(0xFFE5E8EB),
                              ),
                            ),
                            focusedBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(10),
                              borderSide: const BorderSide(
                                color: Color(0xFF1E293B),
                                width: 1.2,
                              ),
                            ),
                            suffixIcon: _customTitleController.text.isNotEmpty
                                ? IconButton(
                                    key: const Key(
                                      'widget-custom-title-clear-btn',
                                    ),
                                    icon: const Icon(
                                      Icons.cancel_rounded,
                                      size: 18,
                                      color: Color(0xFF9CA3AF),
                                    ),
                                    onPressed: () {
                                      _customTitleController.clear();
                                      setState(() {});
                                      notifier.setCustomTitle(null);
                                    },
                                  )
                                : null,
                          ),
                          onChanged: (value) {
                            setState(() {});
                            notifier.setCustomTitle(value);
                          },
                        ),
                      ],
                    ),
                  ),
                  const Divider(height: 1, color: Color(0xFFF2F4F6)),

                  // 3-3) 공통 필터: 내 일정만 보기 토글
                  SwitchListTile.adaptive(
                    key: const Key('widget-my-events-only-switch'),
                    dense: true,
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.md,
                    ),
                    value: style.myEventsOnly,
                    activeTrackColor: const Color(0xFF1E293B),
                    title: Text(
                      '내 일정만 보기',
                      style: AppTypography.body.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    subtitle: Text(
                      '공유 모임·커플 일정을 숨기고 내 개인 일정만 표시해요',
                      style: AppTypography.caption.copyWith(
                        color: const Color(0xFF6B7684),
                      ),
                    ),
                    onChanged: (val) => notifier.setMyEventsOnly(val),
                  ),
                  const Divider(height: 1, color: Color(0xFFF2F4F6)),

                  // 3-4) 목표 날짜 함께 표시 토글
                  SwitchListTile.adaptive(
                    key: const Key('widget-show-date-switch'),
                    dense: true,
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.md,
                    ),
                    value: style.showDate,
                    activeTrackColor: const Color(0xFF1E293B),
                    title: Text(
                      '목표 날짜 함께 표시',
                      style: AppTypography.body.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    subtitle: Text(
                      'D-Day 위젯에 YYYY.MM.DD 날짜를 함께 보여줘요',
                      style: AppTypography.caption.copyWith(
                        color: const Color(0xFF6B7684),
                      ),
                    ),
                    onChanged: (val) => notifier.setShowDate(val),
                  ),
                  const Divider(height: 1, color: Color(0xFFF2F4F6)),

                  // 3-5) 위젯 아이콘 선택
                  ListTile(
                    key: const Key('widget-icon-tile'),
                    dense: true,
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.md,
                    ),
                    leading: HaruChipIconViewer(
                      iconKey: snapshot.iconKey,
                      size: 34,
                      borderRadius: BorderRadius.circular(9),
                    ),
                    title: Text(
                      '위젯 아이콘 · ${HaruChipIconRegistry.labelForKey(snapshot.iconKey)}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTypography.body.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    subtitle: Text(
                      '하루칩 아이콘이나 내 사진으로 바꿀 수 있어요',
                      style: AppTypography.caption.copyWith(
                        color: const Color(0xFF6B7684),
                      ),
                    ),
                    trailing: settings.iconKey == null
                        ? const Icon(
                            Icons.chevron_right_rounded,
                            color: Color(0xFF8B95A1),
                          )
                        : TextButton(
                            onPressed: () => notifier.setIcon(null),
                            child: const Text(
                              '기본',
                              style: TextStyle(
                                color: Color(0xFF1E293B),
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                    onTap: () async {
                      final picked = await showHaruChipIconPicker(
                        context,
                        initialIconKey: settings.iconKey,
                        title: '위젯 아이콘',
                      );
                      if (picked != null) await notifier.setIcon(picked);
                    },
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.lg),

            // 4. 위젯 스타일·배경·투명도·글자색 커스텀
            _SectionHeader(
              title: '위젯 스타일 · 배경 · 글자색',
              subtitle: '화이트 · 카테고리 색상 · 카테고리 사진 · 투명/반투명을 모든 위젯에 일괄 적용해요',
            ),
            const SizedBox(height: AppSpacing.sm),
            _CardContainer(
              padding: const EdgeInsets.all(AppSpacing.md),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // 4-1) 테마 프리셋 + 사진 배경
                  SizedBox(
                    height: 92,
                    child: ListView(
                      scrollDirection: Axis.horizontal,
                      children: [
                        for (final preset in presets) ...[
                          _ThemeStyleCard(
                            key: Key('widget-theme-${preset.themeId}'),
                            preset: preset,
                            categoryColorHex: style.effectiveCategoryColorHex,
                            selected: preset.isUnlocked &&
                                style.themePreset == preset.themePresetKey &&
                                (preset.themePresetKey !=
                                        WidgetThemePresetKeys.photo ||
                                    settings.photoKey != null),
                            onTap: () => _onTapThemePreset(preset),
                          ),
                          const SizedBox(width: AppSpacing.sm),
                        ],
                        // 사진 배경 카드
                        _PhotoThemeCard(
                          key: const Key('widget-photo-tile'),
                          hasPhoto: settings.photoKey != null,
                          selected:
                              style.themePreset == WidgetThemePresetKeys.photo &&
                                  settings.photoKey != null,
                          onTap: _pickAndApplyPhoto,
                        ),
                      ],
                    ),
                  ),

                  if (settings.photoKey != null) ...[
                    const SizedBox(height: AppSpacing.sm),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            '갤러리 사진 배경 사용 중',
                            style: AppTypography.caption.copyWith(
                              fontWeight: FontWeight.w600,
                              color: const Color(0xFF333D4B),
                            ),
                          ),
                        ),
                        TextButton(
                          onPressed: _pickAndApplyPhoto,
                          child: const Text(
                            '사진 변경',
                            style: TextStyle(
                              color: Color(0xFF1E293B),
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        const SizedBox(width: AppSpacing.xs),
                        TextButton(
                          key: const Key('widget-photo-remove-btn'),
                          onPressed: () => notifier.setPhoto(null),
                          child: const Text(
                            '빼기',
                            style: TextStyle(
                              color: Color(0xFF6B7684),
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],

                  // 4-2) 투명도 / 어둡기 슬라이더 (모든 위젯 배경 일괄 적용)
                  if (showOpacitySlider) ...[
                    const Divider(height: AppSpacing.lg, color: Color(0xFFF2F4F6)),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            style.isPhoto
                                ? '사진 배경 어둡기'
                                : '배경 불투명도 (투명 ↔ 진하게)',
                            style: AppTypography.body.copyWith(
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        Text(
                          '${(style.opacity * 100).round()}%',
                          style: AppTypography.caption.copyWith(
                            fontWeight: FontWeight.w700,
                            color: const Color(0xFF1E293B),
                          ),
                        ),
                      ],
                    ),
                    SliderTheme(
                      data: SliderTheme.of(context).copyWith(
                        activeTrackColor: const Color(0xFF1E293B),
                        inactiveTrackColor: const Color(0xFFE5E8EB),
                        thumbColor: const Color(0xFF1E293B),
                        trackHeight: 4,
                      ),
                      child: Slider(
                        key: const Key('widget-opacity-slider'),
                        value: style.opacity.clamp(0.0, 1.0),
                        min: 0.0,
                        max: 1.0,
                        divisions: 20,
                        onChanged: (v) => notifier.setOpacity(v),
                      ),
                    ),
                  ],

                  const Divider(height: AppSpacing.lg, color: Color(0xFFF2F4F6)),

                  // 4-3) 글자색 설정 (자동 / 화이트 / 블랙 / 포인트 컬러)
                  Text(
                    '글자색',
                    style: AppTypography.body.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  Text(
                    '투명·사진 배경에서도 잘 보이도록 글자색을 조절할 수 있어요',
                    style: AppTypography.caption.copyWith(
                      color: const Color(0xFF6B7684),
                    ),
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  Wrap(
                    spacing: AppSpacing.sm,
                    runSpacing: AppSpacing.xs,
                    children: [
                      _TextColorModeChip(
                        key: const Key('widget-text-mode-auto'),
                        label: '자동(대비)',
                        selected:
                            style.textColorMode == WidgetTextColorModes.auto,
                        onTap: () => notifier
                            .setTextColorMode(WidgetTextColorModes.auto),
                      ),
                      _TextColorModeChip(
                        key: const Key('widget-text-mode-white'),
                        label: '화이트',
                        selected:
                            style.textColorMode == WidgetTextColorModes.white,
                        onTap: () => notifier
                            .setTextColorMode(WidgetTextColorModes.white),
                      ),
                      _TextColorModeChip(
                        key: const Key('widget-text-mode-black'),
                        label: '블랙',
                        selected:
                            style.textColorMode == WidgetTextColorModes.black,
                        onTap: () => notifier
                            .setTextColorMode(WidgetTextColorModes.black),
                      ),
                      _TextColorModeChip(
                        key: const Key('widget-text-mode-accent'),
                        label: '포인트 컬러',
                        selected:
                            style.textColorMode == WidgetTextColorModes.accent,
                        onTap: () => notifier.setTextColorMode(
                          WidgetTextColorModes.accent,
                          customTextColorHex: style.customTextColorHex,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  Wrap(
                    spacing: AppSpacing.sm,
                    runSpacing: AppSpacing.sm,
                    children: [
                      for (final preset in WidgetColorPresets.textAccents)
                        _ColorPresetDot(
                          key: Key('widget-color-dot-${preset.hex}'),
                          hex: preset.hex,
                          label: preset.label,
                          selected: style.textColorMode ==
                                  WidgetTextColorModes.accent &&
                              style.customTextColorHex.toUpperCase() ==
                                  preset.hex.toUpperCase(),
                          onTap: () => notifier.setTextColorMode(
                            WidgetTextColorModes.accent,
                            customTextColorHex: preset.hex,
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.lg),

            // 5. OS별 위젯 추가 안내
            _CardContainer(
              padding: const EdgeInsets.all(AppSpacing.md),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '홈·잠금화면에 위젯 추가하기',
                    style: AppTypography.cardTitle.copyWith(fontSize: 14.5),
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  Text(
                    '• Android: 홈 화면 빈 곳을 길게 누름 → [위젯] → [하루칩]에서 원하는 위젯(고정 D-Day / 오늘 일정 / 미니 달력 / 이번 주 / 이번 달 / 요약 바)을 추가하세요.\n'
                    '• iOS: 홈·잠금화면 편집 → 좌상단 [+] → [하루칩] 검색 후 추가하세요. 위젯을 길게 눌러 [위젯 편집]에서 고정 D-Day나 "내 일정만 보기"를 위젯별로 바꿀 수 있어요.',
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
    );
  }
}

class _PreviewStageCard extends StatelessWidget {
  const _PreviewStageCard({
    required this.activeItem,
    required this.pinnedItem,
    required this.calendarPayload,
    required this.snapshot,
    required this.style,
    required this.now,
  });

  final WidgetCatalogItem activeItem;
  final WidgetDdayItem? pinnedItem;
  final WidgetCalendarPayload? calendarPayload;
  final HomeWidgetSnapshot snapshot;
  final WidgetStyleConfig style;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFFE5E8EB)),
      ),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: Wrap(
                  spacing: AppSpacing.xs,
                  runSpacing: AppSpacing.xs,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      activeItem.name,
                      style: AppTypography.cardTitle.copyWith(fontSize: 15),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 7,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF2F4F6),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        activeItem.sizeLabel,
                        style: AppTypography.micro.copyWith(
                          fontWeight: FontWeight.w700,
                          color: const Color(0xFF333D4B),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Text(
                '실시간 미리보기',
                style: AppTypography.micro.copyWith(
                  color: const Color(0xFF8B95A1),
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          Center(
            child: WidgetLivePreviewStage(
              widgetType: activeItem.widgetType,
              pinnedItem: pinnedItem,
              calendarPayload: calendarPayload,
              snapshot: snapshot,
              style: style,
              now: now,
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          Text(
            activeItem.description,
            textAlign: TextAlign.center,
            style: AppTypography.caption.copyWith(
              color: const Color(0xFF6B7684),
            ),
          ),
        ],
      ),
    );
  }
}

class _GallerySectionCard extends StatelessWidget {
  const _GallerySectionCard({
    required this.galleryTabIndex,
    required this.onTabChanged,
    required this.ownedItems,
    required this.storeItems,
    required this.selectedWidgetType,
    required this.onTapItem,
  });

  final int galleryTabIndex;
  final ValueChanged<int> onTabChanged;
  final List<WidgetCatalogItem> ownedItems;
  final List<WidgetCatalogItem> storeItems;
  final String selectedWidgetType;
  final ValueChanged<WidgetCatalogItem> onTapItem;

  @override
  Widget build(BuildContext context) {
    final visibleItems = galleryTabIndex == 0 ? ownedItems : storeItems;

    return _CardContainer(
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Column(
        children: [
          // 보유 위젯 vs 위젯 스토어 세그먼트
          Container(
            height: 40,
            padding: const EdgeInsets.all(3),
            decoration: BoxDecoration(
              color: const Color(0xFFF2F4F6),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Row(
              children: [
                _SegmentTab(
                  key: const Key('widget-gallery-tab-owned'),
                  label: '내 위젯 (${ownedItems.length})',
                  selected: galleryTabIndex == 0,
                  onTap: () => onTabChanged(0),
                ),
                _SegmentTab(
                  key: const Key('widget-gallery-tab-store'),
                  label: '스토어 (${storeItems.length})',
                  selected: galleryTabIndex == 1,
                  onTap: () => onTabChanged(1),
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.md),

          LayoutBuilder(
            builder: (context, constraints) {
              final twoCols = constraints.maxWidth >= 270;
              if (!twoCols) {
                return Column(
                  children: [
                    for (final item in visibleItems) ...[
                      _GalleryItemCard(
                        item: item,
                        selected: item.isUnlocked &&
                            item.widgetType == selectedWidgetType,
                        onTap: () => onTapItem(item),
                      ),
                      const SizedBox(height: AppSpacing.sm),
                    ],
                  ],
                );
              }

              final rows = <Widget>[];
              for (int i = 0; i < visibleItems.length; i += 2) {
                final left = visibleItems[i];
                final right =
                    i + 1 < visibleItems.length ? visibleItems[i + 1] : null;
                rows.add(
                  Padding(
                    padding: EdgeInsets.only(
                      bottom: i + 2 < visibleItems.length ? AppSpacing.sm : 0,
                    ),
                    child: IntrinsicHeight(
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Expanded(
                            child: _GalleryItemCard(
                              item: left,
                              selected: left.isUnlocked &&
                                  left.widgetType == selectedWidgetType,
                              onTap: () => onTapItem(left),
                            ),
                          ),
                          const SizedBox(width: AppSpacing.sm),
                          Expanded(
                            child: right == null
                                ? const SizedBox.shrink()
                                : _GalleryItemCard(
                                    item: right,
                                    selected: right.isUnlocked &&
                                        right.widgetType == selectedWidgetType,
                                    onTap: () => onTapItem(right),
                                  ),
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              }
              return Column(children: rows);
            },
          ),
        ],
      ),
    );
  }
}

class _GalleryItemCard extends StatelessWidget {
  const _GalleryItemCard({
    required this.item,
    required this.selected,
    required this.onTap,
  });

  final WidgetCatalogItem item;
  final bool selected;
  final VoidCallback onTap;

  IconData _iconForType(String type) {
    switch (type) {
      case WidgetTypes.todaySchedule:
        return Icons.today_rounded;
      case WidgetTypes.todayMiniCalendar:
        return Icons.calendar_view_day_rounded;
      case WidgetTypes.weeklyCalendar:
        return Icons.view_week_rounded;
      case WidgetTypes.monthlyCalendar:
        return Icons.calendar_month_rounded;
      case WidgetTypes.lockScreenDday:
        return Icons.lock_clock_rounded;
      case WidgetTypes.pinnedDday:
      default:
        return Icons.push_pin_rounded;
    }
  }

  @override
  Widget build(BuildContext context) {
    final locked = !item.isUnlocked;
    return InkWell(
      key: Key('widget-gallery-card-${item.id}'),
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Container(
        constraints: const BoxConstraints(minHeight: 84),
        padding: const EdgeInsets.all(AppSpacing.md),
        decoration: BoxDecoration(
          color: selected ? const Color(0xFFF8FAFC) : Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: selected
                ? const Color(0xFF1E293B)
                : const Color(0xFFE5E8EB),
            width: selected ? 1.5 : 1,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  locked ? Icons.lock_outline_rounded : _iconForType(item.widgetType),
                  size: 16,
                  color: locked
                      ? const Color(0xFF6B7684)
                      : const Color(0xFF1E293B),
                ),
                const SizedBox(width: 6),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: locked
                        ? const Color(0xFFFEF3C7)
                        : const Color(0xFFF2F4F6),
                    borderRadius: BorderRadius.circular(5),
                  ),
                  child: Text(
                    locked ? (item.priceLabel ?? '준비 중') : item.sizeLabel,
                    style: AppTypography.micro.copyWith(
                      fontWeight: FontWeight.w700,
                      color: locked
                          ? const Color(0xFF92400E)
                          : const Color(0xFF4E5968),
                    ),
                  ),
                ),
                const Spacer(),
                if (selected)
                  const Icon(
                    Icons.check_circle_rounded,
                    size: 16,
                    color: Color(0xFF1E293B),
                  ),
              ],
            ),
            const SizedBox(height: AppSpacing.sm),
            Text(
              item.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTypography.body.copyWith(
                fontWeight: FontWeight.w700,
                color: const Color(0xFF191F28),
              ),
            ),
            const SizedBox(height: 2),
            Text(
              item.description,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: AppTypography.micro.copyWith(
                color: const Color(0xFF6B7684),
                height: 1.35,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SegmentTab extends StatelessWidget {
  const _SegmentTab({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: selected ? Colors.white : Colors.transparent,
            borderRadius: BorderRadius.circular(8),
            boxShadow: selected
                ? const [
                    BoxShadow(
                      color: Color(0x0D000000),
                      blurRadius: 4,
                      offset: Offset(0, 1),
                    ),
                  ]
                : null,
          ),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6),
              child: Text(
                label,
                style: AppTypography.caption.copyWith(
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                  color: selected
                      ? const Color(0xFF191F28)
                      : const Color(0xFF6B7684),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ThemeStyleCard extends StatelessWidget {
  const _ThemeStyleCard({
    super.key,
    required this.preset,
    required this.selected,
    required this.onTap,
    this.categoryColorHex,
  });

  final WidgetThemePreset preset;
  final bool selected;
  final VoidCallback onTap;
  final String? categoryColorHex;

  @override
  Widget build(BuildContext context) {
    final locked = !preset.isUnlocked;
    final isGlass = preset.themePresetKey == WidgetThemePresetKeys.glass;
    final isCatColor =
        preset.themePresetKey == WidgetThemePresetKeys.categoryColor;
    final isCatPhoto =
        preset.themePresetKey == WidgetThemePresetKeys.categoryPhoto;
    final resolvedBgHex = (isCatColor || isCatPhoto)
        ? (categoryColorHex ?? preset.config.backgroundColorHex)
        : preset.config.backgroundColorHex;
    final bg = WidgetPreviewPalette.parseHex(resolvedBgHex, Colors.white);
    final isDarkCatBg = isDarkWidgetHexColor(resolvedBgHex);
    final accent = isCatColor
        ? (isDarkCatBg ? Colors.white : const Color(0xFF191F28))
        : WidgetPreviewPalette.parseHex(
            preset.config.accentColorHex,
            const Color(0xFF1E293B),
          );

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Container(
        width: 84,
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: selected
                ? const Color(0xFF1E293B)
                : const Color(0xFFE5E8EB),
            width: selected ? 1.8 : 1,
          ),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 44,
              height: 36,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: isGlass ? null : bg,
                gradient: isGlass
                    ? const LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [Color(0xFFC7D9EE), Color(0xFFE3D5EC)],
                      )
                    : null,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: const Color(0xFFD1D5DB)),
              ),
              child: locked
                  ? const Icon(
                      Icons.lock_outline_rounded,
                      size: 16,
                      color: Color(0xFF4E5968),
                    )
                  : (isCatPhoto
                      ? Icon(
                          Icons.photo_library_outlined,
                          size: 17,
                          color: isDarkCatBg
                              ? Colors.white
                              : const Color(0xFF1E293B),
                        )
                      : (isGlass
                          ? Container(
                              width: 30,
                              height: 24,
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                color: Colors.white.withValues(alpha: 0.45),
                                borderRadius: BorderRadius.circular(7),
                                border: Border.all(
                                  color: Colors.white.withValues(alpha: 0.8),
                                ),
                              ),
                              child: const Text(
                                'D-7',
                                style: TextStyle(
                                  fontSize: 9.5,
                                  fontWeight: FontWeight.w800,
                                  color: Color(0xFF191F28),
                                ),
                              ),
                            )
                          : Text(
                              'D-7',
                              style: TextStyle(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w800,
                                color: accent,
                              ),
                            ))),
            ),
            const SizedBox(height: 6),
            Text(
              preset.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTypography.micro.copyWith(
                fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
                color: const Color(0xFF191F28),
              ),
            ),
            if (locked && preset.priceLabel != null)
              Text(
                preset.priceLabel!,
                maxLines: 1,
                style: AppTypography.micro.copyWith(
                  fontSize: 9,
                  color: const Color(0xFF92400E),
                  fontWeight: FontWeight.w700,
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _PhotoThemeCard extends StatelessWidget {
  const _PhotoThemeCard({
    super.key,
    required this.hasPhoto,
    required this.selected,
    required this.onTap,
  });

  final bool hasPhoto;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Container(
        width: 84,
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: selected
                ? const Color(0xFF1E293B)
                : const Color(0xFFE5E8EB),
            width: selected ? 1.8 : 1,
          ),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 44,
              height: 36,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: const Color(0xFFF1F5F9),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: const Color(0xFFD1D5DB)),
              ),
              child: Icon(
                hasPhoto
                    ? Icons.photo_rounded
                    : Icons.add_photo_alternate_outlined,
                size: 18,
                color: const Color(0xFF1E293B),
              ),
            ),
            const SizedBox(height: 6),
            Text(
              '사진 배경',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTypography.micro.copyWith(
                fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
                color: const Color(0xFF191F28),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _TextColorModeChip extends StatelessWidget {
  const _TextColorModeChip({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return ChoiceChip(
      label: Text(label),
      selected: selected,
      onSelected: (_) => onTap(),
      labelStyle: AppTypography.caption.copyWith(
        fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
        color: selected ? Colors.white : const Color(0xFF333D4B),
      ),
      selectedColor: const Color(0xFF1E293B),
      backgroundColor: const Color(0xFFF3F4F6),
      side: BorderSide.none,
      visualDensity: VisualDensity.compact,
      materialTapTargetSize: MaterialTapTargetSize.padded,
    );
  }
}

class _ColorPresetDot extends StatelessWidget {
  const _ColorPresetDot({
    super.key,
    required this.hex,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String hex;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = WidgetPreviewPalette.parseHex(hex, const Color(0xFF1E293B));
    return Semantics(
      label: '$label 글자색',
      selected: selected,
      button: true,
      child: InkWell(
        onTap: onTap,
        customBorder: const CircleBorder(),
        child: SizedBox(
          width: 40,
          height: 40,
          child: Center(
            child: Container(
              width: 28,
              height: 28,
              decoration: BoxDecoration(
                color: color,
                shape: BoxShape.circle,
                border: Border.all(
                  color: selected ? const Color(0xFF191F28) : Colors.white,
                  width: selected ? 2.5 : 1.5,
                ),
                boxShadow: const [
                  BoxShadow(
                    color: Color(0x22000000),
                    blurRadius: 4,
                    offset: Offset(0, 1),
                  ),
                ],
              ),
              child: selected
                  ? const Icon(
                      Icons.check_rounded,
                      size: 14,
                      color: Colors.white,
                    )
                  : null,
            ),
          ),
        ),
      ),
    );
  }
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader({required this.title, this.subtitle});

  final String title;
  final String? subtitle;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: AppTypography.cardTitle.copyWith(
            fontSize: 15.5,
            fontWeight: FontWeight.w700,
          ),
        ),
        if (subtitle != null) ...[
          const SizedBox(height: 2),
          Text(
            subtitle!,
            style: AppTypography.caption.copyWith(
              color: const Color(0xFF6B7684),
            ),
          ),
        ],
      ],
    );
  }
}

class _CardContainer extends StatelessWidget {
  const _CardContainer({required this.child, this.padding});

  final Widget child;
  final EdgeInsetsGeometry? padding;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: Color(0xFFE5E8EB)),
      ),
      child: padding != null ? Padding(padding: padding!, child: child) : child,
    );
  }
}
