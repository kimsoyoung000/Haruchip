import 'dart:io';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

import '../../../core/icons/haruchip_icon_picker.dart';
import '../../../core/icons/haruchip_icon_registry.dart';
import '../../../core/icons/haruchip_icon_viewer.dart';
import '../../../core/models/widget_config_model.dart';
import '../../../design_system/colors.dart';
import '../../../design_system/typography.dart';
import '../../categories/models/category.dart';
import '../logic/home_widget_data.dart';
import '../providers/home_widget_provider.dart';

/// 홈·잠금화면 위젯 꾸미기 & 설정 에디터.
///
/// - 실시간 미리보기(2x2 고정 D-Day / 4x2 다가오는 일정 / 잠금화면 미니)
/// - 고정할 D-Day 카테고리·항목 선택 (커플·아기·군대·여행·목표·취미·일반 일정 통합)
/// - 무료 기본 테마(순백 화이트·다크 슬레이트·은은한 크림·미스트 블루·세이지 캄) 및
///   내 갤러리 사진 배경 적용
/// - 추후 유료 테마 샵(`WidgetThemeStore`) 및 서버 영수증 검증을 위한
///   [WidgetThemeRepository] 확장 구조 연결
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
  int _previewTabIndex = 0; // 0: 고정 2x2, 1: 일정 4x2, 2: 잠금화면

  static Color _safeHexColor(String hex, Color fallback) {
    try {
      final cleaned = hex.trim().replaceFirst('#', '');
      if (cleaned.length == 8) {
        return Color(int.parse(cleaned, radix: 16));
      }
      if (cleaned.length == 6) {
        return Color(int.parse('FF$cleaned', radix: 16));
      }
      return colorFromHex(hex);
    } catch (_) {
      return fallback;
    }
  }

  static bool _isGlass(WidgetThemeConfig config) =>
      config.backgroundType == WidgetBackgroundTypes.glass ||
      config.themeId == WidgetThemeConfig.kGlassThemeId;

  static bool _isDark(Color c) => c.a > 0.6 && c.computeLuminance() < 0.45;

  Future<void> _onTapThemePreset(WidgetThemePreset preset) async {
    final notifier = ref.read(homeWidgetSettingsProvider.notifier);
    if (!preset.isPremium) {
      await notifier.applyThemePreset(preset);
      return;
    }

    // 유료 테마: 클라이언트 자체 잠금 해제 금지 → WidgetThemeRepository(추후 서버 검증) 호출
    final repo = ref.read(widgetThemeRepositoryProvider);
    final unlocked = await repo.fetchUnlockedThemeIds();
    if (unlocked.contains(preset.themeId)) {
      await notifier.applyThemePreset(preset);
      return;
    }

    final result = await repo.verifyAndUnlockPurchase(
      WidgetThemePurchaseVerificationRequest(
        themeId: preset.themeId,
        platform: (!kIsWeb && Platform.isIOS) ? 'ios' : 'android',
        storeProductId: preset.storeProductId ?? preset.themeId,
        receiptOrPurchaseToken: '',
      ),
    );
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          result.message ?? '유료 테마 팩은 서버 결제 검증 오픈 후 이용하실 수 있어요.',
        ),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(homeWidgetSettingsProvider);
    final payload = ref.watch(homeWidgetSyncPayloadProvider);
    final snapshot = ref.watch(homeWidgetSnapshotProvider);
    final allDdays = ref.watch(allActiveWidgetDdaysProvider);
    final presets = ref.watch(widgetThemePresetsProvider);
    final notifier = ref.read(homeWidgetSettingsProvider.notifier);

    final pinnedItem = payload.pinnedPayload.item;
    final upcomingItems = payload.upcomingPayload.items;
    final themeConfig = payload.themeConfig;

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
          '홈·잠금화면 위젯 꾸미기',
          style: AppTypography.cardLabel.copyWith(
            fontSize: 17,
            fontWeight: FontWeight.w700,
            color: const Color(0xFF191F28),
          ),
        ),
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
          children: [
            // 1. 실시간 위젯 미리보기 + 규격 전환 탭
            _buildPreviewStage(
              pinnedItem: pinnedItem,
              upcomingItems: upcomingItems,
              todayLabel: payload.upcomingPayload.todayLabel,
              snapshot: snapshot,
              themeConfig: themeConfig,
            ),
            const SizedBox(height: 16),

            // 2. 고정할 D-Day 카테고리/항목 선택
            _Section(
              title: '고정할 D-Day 선택',
              child: Column(
                children: [
                  _ChoiceTile(
                    key: const Key('widget-plan-auto'),
                    categoryLabel: '자동',
                    label: '가장 가까운 D-Day (자동)',
                    trailing: upcomingItems.isNotEmpty
                        ? upcomingItems.first.ddayText
                        : null,
                    accentColor: const Color(0xFF1E293B),
                    selected: settings.planId == null,
                    onTap: () => notifier.selectPinnedItem(itemId: null),
                  ),
                  for (final item in allDdays) ...[
                    const Divider(height: 1, color: Color(0xFFF2F4F6)),
                    _ChoiceTile(
                      key: Key('widget-plan-${item.id}'),
                      categoryLabel: item.categoryName,
                      label: item.title,
                      trailing: item.ddayText,
                      accentColor: _safeHexColor(
                        item.accentColorHex,
                        const Color(0xFF1E293B),
                      ),
                      selected: settings.planId == item.id,
                      onTap: () => notifier.selectPinnedItem(
                        itemId: item.id,
                        categoryId: item.categoryId,
                      ),
                    ),
                  ],
                  if (allDdays.isEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 16,
                      ),
                      child: Text(
                        '다가오는 D-Day가 없어요. 일정을 등록하면 위젯에 바로 표시돼요.',
                        textAlign: TextAlign.center,
                        style: AppTypography.caption.copyWith(
                          color: const Color(0xFF8B95A1),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 14),

            // 3. 아이콘 · 내 갤러리 사진 배경 · 날짜 표시 옵션
            _Section(
              title: '아이콘 및 배경 사진',
              child: Column(
                children: [
                  ListTile(
                    key: const Key('widget-icon-tile'),
                    dense: true,
                    leading: HaruChipIconViewer(
                      iconKey: snapshot.iconKey,
                      size: 36,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    title: Text(
                      HaruChipIconRegistry.labelForKey(snapshot.iconKey),
                      style: AppTypography.body.copyWith(
                        fontWeight: FontWeight.w600,
                        color: const Color(0xFF191F28),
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
                  const Divider(height: 1, color: Color(0xFFF2F4F6)),
                  ListTile(
                    key: const Key('widget-photo-tile'),
                    dense: true,
                    leading: Container(
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(
                        color: const Color(0xFFF1F5F9),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: const Icon(
                        Icons.photo_outlined,
                        color: Color(0xFF1E293B),
                        size: 20,
                      ),
                    ),
                    title: Text(
                      settings.photoKey == null
                          ? '내 갤러리 사진 배경 추가'
                          : '갤러리 사진 배경 사용 중',
                      style: AppTypography.body.copyWith(
                        fontWeight: FontWeight.w600,
                        color: const Color(0xFF191F28),
                      ),
                    ),
                    subtitle: Text(
                      '커플 사진, 여행 풍경, 반려동물 사진 등 (하단 딤 자동 적용)',
                      style: AppTypography.caption.copyWith(
                        color: const Color(0xFF6B7684),
                      ),
                    ),
                    trailing: settings.photoKey == null
                        ? const Icon(
                            Icons.add_photo_alternate_outlined,
                            color: Color(0xFF6B7684),
                          )
                        : TextButton(
                            onPressed: () => notifier.setPhoto(null),
                            child: const Text(
                              '빼기',
                              style: TextStyle(
                                color: Color(0xFF1E293B),
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                    onTap: () async {
                      final file = await (widget.pickImage ?? _pickFromGallery)();
                      if (file == null) return;
                      final key =
                          await HaruChipIconSandbox.savePhotoToSandbox(file);
                      if (key != null) {
                        await notifier.setPhoto(key);
                      } else if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text(
                              '사진을 불러오지 못했어요. jpg·png 사진을 골라주세요.',
                            ),
                            behavior: SnackBarBehavior.floating,
                          ),
                        );
                      }
                    },
                  ),
                  const Divider(height: 1, color: Color(0xFFF2F4F6)),
                  SwitchListTile.adaptive(
                    key: const Key('widget-show-date-switch'),
                    dense: true,
                    value: settings.themeConfig.showDate,
                    activeTrackColor: const Color(0xFF1E293B),
                    title: Text(
                      '목표 날짜 함께 표시',
                      style: AppTypography.body.copyWith(
                        fontWeight: FontWeight.w600,
                        color: const Color(0xFF191F28),
                      ),
                    ),
                    subtitle: Text(
                      '위젯에 YYYY.MM.DD 날짜를 함께 보여줍니다',
                      style: AppTypography.caption.copyWith(
                        color: const Color(0xFF6B7684),
                      ),
                    ),
                    onChanged: (val) => notifier.setShowDate(val),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),

            // 4. 테마 선택 (순백 화이트 / 투명 유리 2종)
            _Section(
              title: '위젯 테마',
              subtitle: '순백 화이트와 투명 유리 2가지 스타일 중 선택해 보세요',
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: SizedBox(
                  height: 98,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    itemCount: presets.length,
                    separatorBuilder: (_, __) => const SizedBox(width: 10),
                    itemBuilder: (context, index) {
                      final preset = presets[index];
                      final isSelected = settings.photoKey == null &&
                          settings.themeConfig.themeId == preset.themeId;
                      return _ThemePresetChip(
                        key: Key('widget-theme-${preset.themeId}'),
                        preset: preset,
                        selected: isSelected,
                        onTap: () => _onTapThemePreset(preset),
                      );
                    },
                  ),
                ),
              ),
            ),
            const SizedBox(height: 18),

            // 5. OS별 위젯 추가 안내
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: const Color(0xFFE5E8EB)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '홈·잠금화면에 위젯 추가하기',
                    style: AppTypography.cardLabel.copyWith(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                      color: const Color(0xFF191F28),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    '• Android: 홈 화면 빈 곳을 길게 누름 → 위젯 → 하루칩(고정 D-Day / 다가오는 일정) 추가. 위젯을 추가할 때 표시할 D-Day를 바로 고를 수 있어요.\n'
                    '• iOS: 홈·잠금화면 편집 → 좌상단 [+] → 하루칩 검색 후 추가. 위젯을 길게 눌러 [위젯 편집]에서 고정할 D-Day를 개별 선택할 수 있어요.',
                    style: AppTypography.caption.copyWith(
                      color: const Color(0xFF6B7684),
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

  Widget _buildPreviewStage({
    required WidgetDdayItem? pinnedItem,
    required List<WidgetDdayItem> upcomingItems,
    required String todayLabel,
    required HomeWidgetSnapshot snapshot,
    required WidgetThemeConfig themeConfig,
  }) {
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0xFFE5E8EB)),
      ),
      child: Column(
        children: [
          // 규격 전환 세그먼트
          Container(
            height: 32,
            padding: const EdgeInsets.all(3),
            decoration: BoxDecoration(
              color: const Color(0xFFF2F4F6),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Row(
              children: [
                _buildPreviewTab('고정 2x2', 0),
                _buildPreviewTab('일정 4x2', 1),
                _buildPreviewTab('잠금화면', 2),
              ],
            ),
          ),
          const SizedBox(height: 12),

          // 실시간 위젯 미리보기 캔버스
          if (_previewTabIndex == 0)
            _PinnedDdayPreview(
              pinnedItem: pinnedItem,
              snapshot: snapshot,
              themeConfig: themeConfig,
            )
          else if (_previewTabIndex == 1)
            _UpcomingListPreview(
              todayLabel: todayLabel,
              items: upcomingItems,
              snapshot: snapshot,
              themeConfig: themeConfig,
            )
          else
            _LockScreenMiniPreview(pinnedItem: pinnedItem),

          const SizedBox(height: 10),
          Text(
            _previewTabIndex == 0
                ? '고정 D-Day 위젯 미리보기 (2x2)'
                : (_previewTabIndex == 1
                    ? '다가오는 일정 요약 위젯 미리보기 (4x2)'
                    : 'iOS 잠금화면 미니 위젯 미리보기'),
            style: AppTypography.caption.copyWith(
              color: const Color(0xFF8B95A1),
              fontSize: 12,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPreviewTab(String label, int index) {
    final selected = _previewTabIndex == index;
    return Expanded(
      child: GestureDetector(
        onTap: () => setState(() => _previewTabIndex = index),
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
            child: Text(
              label,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                color: selected
                    ? const Color(0xFF191F28)
                    : const Color(0xFF6B7684),
              ),
            ),
          ),
        ),
      ),
    );
  }

  static Future<File?> _pickFromGallery() async {
    // 위젯 비트맵 메모리 한도를 넘지 않게 앨범에서 고를 때 리사이즈
    final x = await ImagePicker().pickImage(
      source: ImageSource.gallery,
      maxWidth: 800,
      maxHeight: 800,
      imageQuality: 85,
    );
    return x == null ? null : File(x.path);
  }
}

class _PinnedDdayPreview extends StatelessWidget {
  const _PinnedDdayPreview({
    required this.pinnedItem,
    required this.snapshot,
    required this.themeConfig,
  });

  final WidgetDdayItem? pinnedItem;
  final HomeWidgetSnapshot snapshot;
  final WidgetThemeConfig themeConfig;

  @override
  Widget build(BuildContext context) {
    final photo = snapshot.photoKey == null
        ? null
        : HaruChipIconSandbox.resolveSafeSandboxFileSync(snapshot.photoKey!);
    final onPhoto = photo != null;
    final isGlass = !onPhoto && _HomeWidgetSettingsScreenState._isGlass(themeConfig);
    final bgColor = isGlass
        ? const Color(0x4DFFFFFF)
        : _HomeWidgetSettingsScreenState._safeHexColor(
            themeConfig.backgroundColorHex,
            Colors.white,
          );
    final borderColor = isGlass
        ? const Color(0x80FFFFFF)
        : _HomeWidgetSettingsScreenState._safeHexColor(
            themeConfig.borderColorHex,
            const Color(0xFFE5E8EB),
          );
    final isDark = !isGlass && _HomeWidgetSettingsScreenState._isDark(bgColor);
    final titleColor = onPhoto
        ? Colors.white
        : _HomeWidgetSettingsScreenState._safeHexColor(
            themeConfig.textColorHex,
            isDark ? const Color(0xFFF9FAFB) : const Color(0xFF191F28),
          );
    final mutedColor = onPhoto
        ? Colors.white.withValues(alpha: 0.84)
        : (isGlass
            ? const Color(0xFF333D4B)
            : (isDark ? const Color(0xFF9CA3AF) : const Color(0xFF6B7684)));
    final accentHex = pinnedItem != null
        ? pinnedItem!.accentColorHex
        : themeConfig.accentColorHex;
    final accentColor = onPhoto
        ? Colors.white
        : _HomeWidgetSettingsScreenState._safeHexColor(
            accentHex,
            isDark ? const Color(0xFF60A5FA) : const Color(0xFF1E293B),
          );

    final displayTitle =
        pinnedItem?.title ?? snapshot.main?.title ?? '등록된 D-Day가 없어요';
    final displayDday = pinnedItem?.ddayText ?? homeWidgetLabel(snapshot.main);
    final displayDate = pinnedItem?.formattedDate ??
        (snapshot.main != null
            ? snapshot.main!.isoDate.replaceAll('-', '.')
            : '');
    final displayCategory = pinnedItem?.categoryName ?? '하루칩';

    final card = Container(
      key: const Key('widget-preview'),
      width: 152,
      height: 152,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(themeConfig.cardRadius),
        border: onPhoto ? null : Border.all(color: borderColor, width: 1.0),
        boxShadow: isGlass
            ? null
            : const [
                BoxShadow(
                  color: Color(0x0D000000),
                  blurRadius: 14,
                  offset: Offset(0, 4),
                ),
              ],
        image: onPhoto
            ? DecorationImage(image: FileImage(photo), fit: BoxFit.cover)
            : null,
      ),
      child: Container(
        decoration: onPhoto
            ? const BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Color(0x1F000000),
                    Color(0x4D000000),
                    Color(0xB3000000),
                  ],
                ),
              )
            : null,
        padding: const EdgeInsets.all(15),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                HaruChipIconViewer(
                  iconKey: snapshot.iconKey,
                  size: 28,
                  borderRadius: BorderRadius.circular(8),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    displayCategory,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                      color: mutedColor,
                    ),
                  ),
                ),
              ],
            ),
            const Spacer(),
            Text(
              displayTitle,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: titleColor,
              ),
            ),
            const SizedBox(height: 2),
            if (displayDday.isNotEmpty)
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(
                  displayDday,
                  maxLines: 1,
                  style: TextStyle(
                    fontSize: 28,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.6,
                    color: accentColor,
                  ),
                ),
              ),
            if (themeConfig.showDate && displayDate.isNotEmpty) ...[
              const SizedBox(height: 2),
              Text(
                displayDate,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w500,
                  color: mutedColor,
                ),
              ),
            ],
          ],
        ),
      ),
    );

    if (!isGlass) return card;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFFC7D9EE), Color(0xFFE3D5EC)],
        ),
      ),
      child: card,
    );
  }
}

class _UpcomingListPreview extends StatelessWidget {
  const _UpcomingListPreview({
    required this.todayLabel,
    required this.items,
    required this.snapshot,
    required this.themeConfig,
  });

  final String todayLabel;
  final List<WidgetDdayItem> items;
  final HomeWidgetSnapshot snapshot;
  final WidgetThemeConfig themeConfig;

  @override
  Widget build(BuildContext context) {
    final isGlass = _HomeWidgetSettingsScreenState._isGlass(themeConfig);
    final bgColor = isGlass
        ? const Color(0x4DFFFFFF)
        : _HomeWidgetSettingsScreenState._safeHexColor(
            themeConfig.backgroundColorHex,
            Colors.white,
          );
    final borderColor = isGlass
        ? const Color(0x80FFFFFF)
        : _HomeWidgetSettingsScreenState._safeHexColor(
            themeConfig.borderColorHex,
            const Color(0xFFE5E8EB),
          );
    final isDark = !isGlass && _HomeWidgetSettingsScreenState._isDark(bgColor);
    final textColor = _HomeWidgetSettingsScreenState._safeHexColor(
      themeConfig.textColorHex,
      isDark ? const Color(0xFFF9FAFB) : const Color(0xFF191F28),
    );
    final mutedColor = isGlass
        ? const Color(0xFF333D4B)
        : (isDark ? const Color(0xFF9CA3AF) : const Color(0xFF8B95A1));
    final themeAccent = _HomeWidgetSettingsScreenState._safeHexColor(
      themeConfig.accentColorHex,
      isDark ? const Color(0xFF60A5FA) : const Color(0xFF1E293B),
    );
    final visible = items.take(3).toList();

    final card = Container(
      key: const Key('widget-list-preview'),
      width: double.infinity,
      constraints: const BoxConstraints(maxWidth: 332),
      padding: const EdgeInsets.fromLTRB(16, 13, 16, 14),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(themeConfig.cardRadius),
        border: Border.all(color: borderColor, width: 1.0),
        boxShadow: isGlass
            ? null
            : const [
                BoxShadow(
                  color: Color(0x0D000000),
                  blurRadius: 14,
                  offset: Offset(0, 4),
                ),
              ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              HaruChipIconViewer(
                iconKey: snapshot.iconKey,
                size: 20,
                borderRadius: BorderRadius.circular(6),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  todayLabel,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                    color: textColor,
                  ),
                ),
              ),
              Text(
                '하루칩',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: mutedColor,
                ),
              ),
            ],
          ),
          Divider(
            height: 16,
            thickness: 1,
            color: isGlass
                ? const Color(0x66FFFFFF)
                : (isDark ? const Color(0xFF1F2937) : const Color(0xFFF2F4F6)),
          ),
          if (visible.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 22),
              child: Center(
                child: Text(
                  '예정된 일정이 없어요',
                  style: TextStyle(fontSize: 12.5, color: mutedColor),
                ),
              ),
            )
          else
            Column(
              children: [
                for (int i = 0; i < visible.length; i++) ...[
                  if (i > 0) const SizedBox(height: 8),
                  Row(
                    children: [
                      Container(
                        width: 7,
                        height: 7,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: isDark
                              ? themeAccent
                              : _HomeWidgetSettingsScreenState._safeHexColor(
                                  visible[i].accentColorHex,
                                  themeAccent,
                                ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          visible[i].title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w500,
                            color: textColor,
                          ),
                        ),
                      ),
                      if (themeConfig.showDate) ...[
                        const SizedBox(width: 6),
                        Text(
                          visible[i].formattedDate.length >= 10
                              ? visible[i].formattedDate.substring(5)
                              : visible[i].formattedDate,
                          style: TextStyle(fontSize: 11, color: mutedColor),
                        ),
                      ],
                      const SizedBox(width: 8),
                      Text(
                        visible[i].ddayText,
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: isDark
                              ? themeAccent
                              : _HomeWidgetSettingsScreenState._safeHexColor(
                                  visible[i].accentColorHex,
                                  themeAccent,
                                ),
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            ),
        ],
      ),
    );

    if (!isGlass) return card;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFFC7D9EE), Color(0xFFE3D5EC)],
        ),
      ),
      child: card,
    );
  }
}

class _LockScreenMiniPreview extends StatelessWidget {
  const _LockScreenMiniPreview({required this.pinnedItem});

  final WidgetDdayItem? pinnedItem;

  @override
  Widget build(BuildContext context) {
    final title = pinnedItem?.title ?? '등록된 D-Day가 없어요';
    final category = pinnedItem?.categoryName ?? '하루칩';
    final dday = pinnedItem?.ddayText ?? '-';
    final compact = dday == 'D-day'
        ? 'DAY'
        : dday
            .replaceAll('D-', '')
            .replaceAll('D+', '+')
            .replaceAll('일', '');

    return Container(
      key: const Key('widget-lockscreen-preview'),
      width: double.infinity,
      constraints: const BoxConstraints(maxWidth: 332),
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 18),
      decoration: BoxDecoration(
        color: const Color(0xFF18181B),
        borderRadius: BorderRadius.circular(24),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          // Rectangular 잠금화면 위젯
          Expanded(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: Colors.white.withValues(alpha: 0.18),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    category,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 10.5,
                      color: Colors.white70,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 12.5,
                      color: Colors.white,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    dday,
                    maxLines: 1,
                    style: const TextStyle(
                      fontSize: 18,
                      color: Colors.white,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(width: 14),
          // Circular 잠금화면 위젯
          Container(
            width: 68,
            height: 68,
            padding: const EdgeInsets.all(6),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: Colors.white.withValues(alpha: 0.14),
              border: Border.all(color: Colors.white.withValues(alpha: 0.22)),
            ),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    category,
                    style: const TextStyle(
                      fontSize: 9,
                      color: Colors.white70,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  Text(
                    compact,
                    style: const TextStyle(
                      fontSize: 17,
                      color: Colors.white,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ThemePresetChip extends StatelessWidget {
  const _ThemePresetChip({
    super.key,
    required this.preset,
    required this.selected,
    required this.onTap,
  });

  final WidgetThemePreset preset;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final isGlass = _HomeWidgetSettingsScreenState._isGlass(preset.config);
    final bg = isGlass
        ? const Color(0x4DFFFFFF)
        : _HomeWidgetSettingsScreenState._safeHexColor(
            preset.config.backgroundColorHex,
            Colors.white,
          );
    final accent = _HomeWidgetSettingsScreenState._safeHexColor(
      preset.config.accentColorHex,
      const Color(0xFF1E293B),
    );
    final border = selected
        ? const Color(0xFF1E293B)
        : (isGlass
            ? const Color(0x80FFFFFF)
            : _HomeWidgetSettingsScreenState._safeHexColor(
                preset.config.borderColorHex,
                const Color(0xFFE5E8EB),
              ));

    return GestureDetector(
      onTap: onTap,
      child: SizedBox(
        width: 88,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 82,
              height: 56,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(14),
                gradient: isGlass
                    ? const LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [Color(0xFFC7D9EE), Color(0xFFE3D5EC)],
                      )
                    : null,
              ),
              child: Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: bg,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: border,
                    width: selected ? 2.0 : 1.0,
                  ),
                ),
                child: Stack(
                  children: [
                    Align(
                      alignment: Alignment.bottomLeft,
                      child: Text(
                        'D-7',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w800,
                          color: accent,
                        ),
                      ),
                    ),
                    if (preset.isPremium)
                      Align(
                        alignment: Alignment.topRight,
                        child: Container(
                          padding: const EdgeInsets.all(3),
                          decoration: BoxDecoration(
                            color: const Color(0xFF1E293B).withValues(alpha: 0.85),
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(
                            Icons.lock_outline_rounded,
                            size: 11,
                            color: Colors.white,
                          ),
                        ),
                      )
                    else if (selected)
                      const Align(
                        alignment: Alignment.topRight,
                        child: Icon(
                          Icons.check_circle_rounded,
                          size: 15,
                          color: Color(0xFF1E293B),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 6),
            Text(
              preset.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                color: selected
                    ? const Color(0xFF191F28)
                    : const Color(0xFF6B7684),
              ),
            ),
            if (preset.isPremium && preset.priceLabel != null)
              Text(
                preset.priceLabel!,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 10,
                  color: Color(0xFF8B95A1),
                  fontWeight: FontWeight.w600,
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _Section extends StatelessWidget {
  const _Section({
    required this.title,
    this.subtitle,
    required this.child,
  });

  final String title;
  final String? subtitle;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 4, bottom: 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: AppTypography.cardLabel.copyWith(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: const Color(0xFF191F28),
                ),
              ),
              if (subtitle != null) ...[
                const SizedBox(height: 2),
                Text(
                  subtitle!,
                  style: AppTypography.caption.copyWith(
                    fontSize: 12,
                    color: const Color(0xFF8B95A1),
                  ),
                ),
              ],
            ],
          ),
        ),
        Material(
          color: Colors.white,
          clipBehavior: Clip.antiAlias,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
            side: const BorderSide(color: Color(0xFFE5E8EB)),
          ),
          child: child,
        ),
      ],
    );
  }
}

class _ChoiceTile extends StatelessWidget {
  const _ChoiceTile({
    super.key,
    required this.categoryLabel,
    required this.label,
    required this.accentColor,
    required this.selected,
    required this.onTap,
    this.trailing,
  });

  final String categoryLabel;
  final String label;
  final String? trailing;
  final Color accentColor;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      onTap: onTap,
      dense: true,
      visualDensity: const VisualDensity(vertical: -2),
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 0),
      leading: Icon(
        selected
            ? Icons.radio_button_checked_rounded
            : Icons.radio_button_off_rounded,
        color: selected ? const Color(0xFF1E293B) : const Color(0xFFB0B8C1),
      ),
      title: Row(
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
            decoration: BoxDecoration(
              color: const Color(0xFFF2F4F6),
              borderRadius: BorderRadius.circular(6),
            ),
            child: Text(
              categoryLabel,
              style: const TextStyle(
                fontSize: 10.5,
                fontWeight: FontWeight.w600,
                color: Color(0xFF4E5968),
              ),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTypography.body.copyWith(
                fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                color: const Color(0xFF191F28),
              ),
            ),
          ),
        ],
      ),
      trailing: trailing == null
          ? null
          : Text(
              trailing!,
              style: AppTypography.cardLabel.copyWith(
                color: accentColor,
                fontWeight: FontWeight.w800,
                fontSize: 13.5,
              ),
            ),
    );
  }
}
