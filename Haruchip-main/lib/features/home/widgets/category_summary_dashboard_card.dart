import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/icons/haruchip_icon_viewer.dart';
import '../../../design_system/layout_tokens.dart';
import '../../../design_system/typography.dart';
import '../../categories/controllers/baby_category_controller.dart';
import '../../categories/data/baby_health_database.dart';
import '../../categories/data/category_types.dart';
import '../../categories/logic/repeat_rule.dart';
import '../../categories/models/baby_profile.dart';
import '../../categories/models/birthday_profile.dart';
import '../../categories/models/category.dart';
import '../../categories/logic/exam_title_formatter.dart';
import '../../categories/models/exam_model.dart';
import '../../categories/models/pet_profile.dart';
import '../../categories/models/solo_profile.dart';
import '../../categories/widgets/skin_theme_card_container.dart';
import '../../couple/providers/couple_provider.dart';
import '../../group/providers/group_category_provider.dart';
import '../../hobby/providers/hobby_provider.dart';
import '../../military/providers/military_provider.dart';
import '../../plan/models/plan_item.dart';
import '../../professional/models/appointment_model.dart';
import '../../professional/models/goal_model.dart';
import '../../professional/models/routine_model.dart';
import '../../travel/providers/travel_provider.dart';
import '../../wedding/providers/wedding_provider.dart';

/// 카테고리별 대시보드 포인트 팔레트 (WCAG AA 명도 대비 보장)
///
/// - 카드 바탕은 항상 순백색(#FFFFFF) 또는 초미세 연틴트 유지
/// - D-Day 강조 텍스트 및 상태 배지 텍스트([primary])는 흰 배경과 [chipBg] 모두에서
///   최소 4.5:1 이상의 명도 대비를 확보하여 어떤 커스텀 색상을 선택해도 묻히지 않음
class CategoryThemePalette {
  const CategoryThemePalette({
    required this.bg,
    required this.border,
    required this.chipBg,
    required this.primary,
    required this.text,
  });

  final Color bg;
  final Color border;
  final Color chipBg;
  final Color primary;
  final Color text;

  static const Color _kFallbackDarkAccent = Color(0xFF334155);
  static const Color _kFallbackChipBg = Color(0xFFF1F5F9);
  static const Color _kNeutralTitle = Color(0xFF191F28);

  /// WCAG 2.1 기준 두 색상의 명도 대비율 계산 (1.0 ~ 21.0)
  static double contrastRatio(Color a, Color b) {
    final l1 = a.computeLuminance();
    final l2 = b.computeLuminance();
    final lighter = l1 > l2 ? l1 : l2;
    final darker = l1 > l2 ? l2 : l1;
    return (lighter + 0.05) / (darker + 0.05);
  }

  /// 임의의 시드 색상(연보라·파스텔 핑크·노랑·민트·화이트·블랙 등)으로부터
  /// 순백 카드(#FFFFFF)와 칩 배경 위에서 WCAG AA(>= 4.5:1) 대비가 보장되는 팔레트 생성
  static CategoryThemePalette fromSeedColor(Color seed) {
    final opaqueSeed = seed.withValues(alpha: 1.0);
    final hsl = HSLColor.fromColor(opaqueSeed);

    // 무채색(흰색·회색·검정) 계열은 담백한 슬레이트 네이비로 안전 정규화
    if (hsl.saturation < 0.08) {
      return const CategoryThemePalette(
        bg: Color(0xFFFFFFFF),
        border: Color(0xFFE5E8EB),
        chipBg: _kFallbackChipBg,
        primary: _kFallbackDarkAccent,
        text: _kNeutralTitle,
      );
    }

    // 연한 칩 배경 (선택한 색상의 Hue 유지 + 높은 명도 0.94)
    final softChipBg = HSLColor.fromAHSL(
      1.0,
      hsl.hue,
      hsl.saturation.clamp(0.32, 0.62),
      0.94,
    ).toColor();

    // 초미세 카드 보더/틴트용 (바탕은 순백 유지)
    final readablePrimary = ensureReadableAccent(
      opaqueSeed,
      onSurface: Colors.white,
      onChipBg: softChipBg,
    );

    return CategoryThemePalette(
      bg: const Color(0xFFFFFFFF),
      border: const Color(0xFFE5E8EB),
      chipBg: softChipBg,
      primary: readablePrimary,
      text: _kNeutralTitle,
    );
  }

  /// 주어진 색상의 Hue를 유지하면서 [onSurface] 및 [onChipBg] 대비율 >= 4.5:1이 될 때까지
  /// 명도를 단계적으로 낮춰 선명한 포인트 텍스트 색상을 반환한다.
  static Color ensureReadableAccent(
    Color seed, {
    Color onSurface = Colors.white,
    Color onChipBg = _kFallbackChipBg,
    double minContrast = 4.6,
  }) {
    final opaque = seed.withValues(alpha: 1.0);
    if (contrastRatio(opaque, onSurface) >= minContrast &&
        contrastRatio(opaque, onChipBg) >= minContrast) {
      return opaque;
    }

    final hsl = HSLColor.fromColor(opaque);
    if (hsl.saturation < 0.08) {
      return _kFallbackDarkAccent;
    }

    final targetSaturation = hsl.saturation.clamp(0.46, 0.78);
    double lightness = hsl.lightness > 0.44 ? 0.44 : hsl.lightness;

    while (lightness >= 0.16) {
      final candidate = HSLColor.fromAHSL(
        1.0,
        hsl.hue,
        targetSaturation,
        lightness,
      ).toColor();
      if (contrastRatio(candidate, onSurface) >= minContrast &&
          contrastRatio(candidate, onChipBg) >= minContrast) {
        return candidate;
      }
      lightness -= 0.03;
    }

    return _kFallbackDarkAccent;
  }

  static CategoryThemePalette forCategoryKey(String key) {
    final raw = _rawPaletteForCategoryKey(key);
    final safePrimary = ensureReadableAccent(
      raw.primary,
      onSurface: Colors.white,
      onChipBg: raw.chipBg,
    );
    return CategoryThemePalette(
      bg: raw.bg,
      border: raw.border,
      chipBg: raw.chipBg,
      primary: safePrimary,
      text: raw.text,
    );
  }

  static CategoryThemePalette _rawPaletteForCategoryKey(String key) {
    switch (key) {
      case 'couple':
        return const CategoryThemePalette(
          bg: Color(0xFFFFFFFF),
          border: Color(0xFFE5E8EB),
          chipBg: Color(0xFFFFF0F3),
          primary: Color(0xFFB52B50),
          text: _kNeutralTitle,
        );
      case 'military':
        return const CategoryThemePalette(
          bg: Color(0xFFFFFFFF),
          border: Color(0xFFE5E8EB),
          chipBg: Color(0xFFE3F0E7),
          primary: Color(0xFF256841),
          text: _kNeutralTitle,
        );
      case 'baby':
        return const CategoryThemePalette(
          bg: Color(0xFFFFFFFF),
          border: Color(0xFFE5E8EB),
          chipBg: Color(0xFFFEF3D1),
          primary: Color(0xFF9A6700),
          text: _kNeutralTitle,
        );
      case 'pet':
        return const CategoryThemePalette(
          bg: Color(0xFFFFFFFF),
          border: Color(0xFFE5E8EB),
          chipBg: Color(0xFFFDECE1),
          primary: Color(0xFFC2410C),
          text: _kNeutralTitle,
        );
      case 'solo':
      case 'custom':
        return const CategoryThemePalette(
          bg: Color(0xFFFFFFFF),
          border: Color(0xFFE5E8EB),
          chipBg: Color(0xFFF1F5F9),
          primary: Color(0xFF334155),
          text: _kNeutralTitle,
        );
      case 'fandom':
        return const CategoryThemePalette(
          bg: Color(0xFFFFFFFF),
          border: Color(0xFFE5E8EB),
          chipBg: Color(0xFFFEF3D1),
          primary: Color(0xFF9A5B00),
          text: _kNeutralTitle,
        );
      case 'exam':
      case 'study':
        return const CategoryThemePalette(
          bg: Color(0xFFFFFFFF),
          border: Color(0xFFE5E8EB),
          chipBg: Color(0xFFE6F0FF),
          primary: Color(0xFF1D4ED8),
          text: _kNeutralTitle,
        );
      case 'birthday':
        return const CategoryThemePalette(
          bg: Color(0xFFFFFFFF),
          border: Color(0xFFE5E8EB),
          chipBg: Color(0xFFFCE7F3),
          primary: Color(0xFFBE185D),
          text: _kNeutralTitle,
        );
      case 'goal':
      case 'routine':
        return const CategoryThemePalette(
          bg: Color(0xFFFFFFFF),
          border: Color(0xFFE5E8EB),
          chipBg: Color(0xFFEFE8FA),
          primary: Color(0xFF6D28D9),
          text: _kNeutralTitle,
        );
      case 'hobby':
        return const CategoryThemePalette(
          bg: Color(0xFFFFFFFF),
          border: Color(0xFFE5E8EB),
          chipBg: Color(0xFFEBF3F0),
          primary: Color(0xFF3B6B5E),
          text: _kNeutralTitle,
        );
      case 'travel':
        return const CategoryThemePalette(
          bg: Color(0xFFFFFFFF),
          border: Color(0xFFE5E8EB),
          chipBg: Color(0xFFE1F5F2),
          primary: Color(0xFF0F766E),
          text: _kNeutralTitle,
        );
      case 'wedding':
        return const CategoryThemePalette(
          bg: Color(0xFFFFFFFF),
          border: Color(0xFFE5E8EB),
          chipBg: Color(0xFFF3E8FA),
          primary: Color(0xFF7E22CE),
          text: _kNeutralTitle,
        );
      case 'group':
        return const CategoryThemePalette(
          bg: Color(0xFFFFFFFF),
          border: Color(0xFFE5E8EB),
          chipBg: Color(0xFFE6F0FF),
          primary: Color(0xFF1D4ED8),
          text: _kNeutralTitle,
        );
      case 'plan':
      case 'appointment':
      default:
        return const CategoryThemePalette(
          bg: Color(0xFFFFFFFF),
          border: Color(0xFFE5E8EB),
          chipBg: Color(0xFFF1F5F9),
          primary: Color(0xFF334155),
          text: _kNeutralTitle,
        );
    }
  }
}

/// 다가오는 D-Day 표준 엔트리 (임박순 정렬 & 지난 일정 제외용)
class _UpcomingDdayEntry {
  const _UpcomingDdayEntry({
    required this.title,
    required this.dDayBadge,
    required this.sortDateTime,
  });

  final String title;
  final String dDayBadge;
  final DateTime sortDateTime;
}

/// 홈/대시보드(칩 데이) 메인 표준 카테고리 요약 카드 (화이트 미니멀)
///
/// - 순백색(#FFFFFF) 배경 + 1px 연한 보더(#E5E8EB) + 라운드 18로 시각 피로도 최소화
/// - 카테고리 고유 포인트 컬러는 아이콘 원형 배지, 서브 상태 칩, 우측 D-Day 강조 텍스트에만 절제 적용
/// - 리스트 모드([isWideList] == true)는 콘텐츠 맞춤 높이로 빈 상태의 불필요한 여백 제거
/// - 2열 그리드 모드([isWideList] == false)는 [kFixedCardHeight] 고정 높이 유지
/// - 그룹 1 (커플/솔로/덕질/아기/반려동물/직접 추가): N일째 칩 최대 3개 + 다가오는 D-Day 행 최대 2개
/// - 그룹 2 (시험/결혼/생일/일정·약속/목표/루틴/취미/여행): N일째 없이 다가오는 D-Day 행 최대 3개
/// - 그룹 3 (군대): 슬림 복무율 프로그레스 바 + 가장 가까운 다가오는 D-Day 행 최대 2개
class CategorySummaryDashboardCard extends ConsumerWidget {
  const CategorySummaryDashboardCard({
    super.key,
    required this.category,
    required this.countUpItems,
    required this.countDownItems,
    this.customCountUpText,
    this.onTap,
    this.onLongPress,
    this.onHide,
    this.onDelete,
    this.isEditMode = false,
    this.isWideList = false,
  });

  /// 2열 그리드 모드 카드의 고정 세로 높이
  static const double kFixedCardHeight = 154.0;

  static const Color _kCardBg = Color(0xFFFFFFFF);
  static const Color _kCardBorder = Color(0xFFE5E8EB);
  static const Color _kDividerColor = Color(0xFFF2F4F6);
  static const Color _kTitleColor = Color(0xFF191F28);
  static const Color _kMutedIconColor = Color(0xFFB0B8C1);
  static const Color _kEmptyTextColor = Color(0xFF8B95A1);

  /// 그룹 2 (D-Day 전용, 최대 3개) 카테고리 키 집합
  static const Set<String> _kGroup2Keys = {
    'exam',
    'study',
    'wedding',
    'birthday',
    'plan',
    'appointment',
    'goal',
    'routine',
    'hobby',
    'travel',
    'group',
  };

  final CategoryModel category;
  final List<PlanItem> countUpItems;
  final List<PlanItem> countDownItems;
  final String? customCountUpText;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final VoidCallback? onHide;
  final VoidCallback? onDelete;
  final bool isEditMode;
  final bool isWideList;

  String _formatDaysCount(DateTime date) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final target = DateTime(date.year, date.month, date.day);
    final diff = today.difference(target).inDays + 1;
    return diff > 0 ? '$diff일째' : 'D-Day';
  }

  String _formatUpcomingDday(DateTime targetDate, DateTime today) {
    final d = DateTime(targetDate.year, targetDate.month, targetDate.day);
    final diff = d.difference(today).inDays;
    return diff <= 0 ? 'D-Day' : 'D-$diff';
  }

  /// 날짜/시간이 이미 지난 과거 일정인지 판별 (지난 일정은 메인 카드에서 자동 제외)
  bool _isUpcoming(DateTime date, TimeOfDay? time, DateTime now, DateTime today) {
    final d = DateTime(date.year, date.month, date.day);
    if (d.isBefore(today)) return false;
    if (d == today && time != null) {
      final dt = DateTime(d.year, d.month, d.day, time.hour, time.minute);
      if (dt.isBefore(now)) return false;
    }
    return true;
  }

  /// PlanItem 목록에서 지난 일정을 제외하고 오늘 기준 임박순(오름차순) 정렬
  List<_UpcomingDdayEntry> _upcomingFromPlanItems(
    List<PlanItem> items,
    DateTime now,
    DateTime today,
  ) {
    final list = <_UpcomingDdayEntry>[];
    for (final item in items) {
      if (!_isUpcoming(item.date, item.deadlineTime, now, today)) continue;
      final d = DateTime(item.date.year, item.date.month, item.date.day);
      final sortDt = item.deadlineTime != null
          ? DateTime(d.year, d.month, d.day, item.deadlineTime!.hour,
              item.deadlineTime!.minute)
          : DateTime(d.year, d.month, d.day, 23, 59);
      list.add(_UpcomingDdayEntry(
        title: item.title,
        dDayBadge: _formatUpcomingDday(d, today),
        sortDateTime: sortDt,
      ));
    }
    list.sort((a, b) => a.sortDateTime.compareTo(b.sortDateTime));
    return list;
  }

  CategoryThemePalette _resolveReadablePalette() {
    final skinTheme = category.skinTheme;
    if (skinTheme != null) {
      final skinBg = colorFromHex(skinTheme.backgroundColor);
      final skinBorder = colorFromHex(skinTheme.borderColor);
      final seed = HSLColor.fromColor(skinBg).saturation >= 0.08
          ? skinBg
          : (HSLColor.fromColor(skinBorder).saturation >= 0.08
              ? skinBorder
              : colorFromHex(category.colorHex));
      return CategoryThemePalette.fromSeedColor(seed);
    }

    // 카테고리 필터 시트 등에서 colorHex만 커스텀 변경한 경우도 WCAG 대비 팔레트 자동 생성
    final defaultHex = getCategoryColorHex(category.categoryKey).toUpperCase();
    final currentHex = category.colorHex.trim().toUpperCase();
    const legacyDefaults = {
      '#FF8DA1',
      '#FF7A9C',
      '#60A5FA',
      '#16A34A',
      '#F472B6',
      '#2C3E50',
      '#354235',
      '#6EE7B7',
      '#5E8B7E',
      '#38BDF8',
      '#818CF8',
      '#FBBF24',
      '#A3E635',
      '#FDE047',
      '#FB923C',
      '#FDA4AF',
      '#7C3AED',
      '#0D9488',
      '#2563EB',
    };
    if (currentHex.isNotEmpty &&
        currentHex != defaultHex &&
        !legacyDefaults.contains(currentHex)) {
      return CategoryThemePalette.fromSeedColor(colorFromHex(currentHex));
    }

    return CategoryThemePalette.forCategoryKey(category.categoryKey);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final skinTheme = category.skinTheme;
    final palette = _resolveReadablePalette();
    final hasPhotoBackground =
        category.background.type == BackgroundType.image &&
            category.background.imageUrl != null &&
            category.background.imageUrl!.trim().isNotEmpty;

    final key = category.categoryKey;
    final displayIcon = skinTheme?.accentEmoji.isNotEmpty == true
        ? skinTheme!.accentEmoji
        : category.icon;

    // 모든 카드 바탕을 순백색(#FFFFFF) 기반으로 통일하여 D-Day·배지 명도 대비를 100% 확보
    const hasCustomSkin = false;
    final Widget bodyWidget;
    if (key == 'military') {
      bodyWidget = _buildGroup3MilitaryBody(ref, palette, hasCustomSkin);
    } else if (_kGroup2Keys.contains(key)) {
      bodyWidget = _buildGroup2DdayOnlyBody(ref, palette, hasCustomSkin);
    } else {
      bodyWidget = _buildGroup1CountUpAndDdayBody(ref, palette, hasCustomSkin);
    }

    final headerIconSize = isWideList ? 28.0 : 24.0;
    final cardContent = Column(
      mainAxisSize: isWideList ? MainAxisSize.min : MainAxisSize.max,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // 1. 단정한 카테고리 헤더 (중간 굵기 w600 + 절제된 원형 아이콘 배지 + 톤다운 우측 액션)
        Row(
          children: [
            Container(
              width: headerIconSize,
              height: headerIconSize,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: palette.chipBg,
                shape: BoxShape.circle,
              ),
              child: HaruChipIconViewer(
                iconKey: displayIcon,
                size: isWideList ? 16 : 15,
                circular: true,
              ),
            ),
            SizedBox(width: isWideList ? 9 : 7),
            Expanded(
              child: Text(
                category.name,
                style: AppTypography.cardLabel.copyWith(
                  fontWeight: FontWeight.w600,
                  fontSize: isWideList ? 14 : 13,
                  color: _kTitleColor,
                  letterSpacing: -0.2,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            if (isEditMode) ...[
              if (onHide != null)
                IconButton(
                  icon: const Icon(Icons.visibility_off_outlined,
                      size: 16, color: _kMutedIconColor),
                  tooltip: '대시보드에서 숨기기',
                  onPressed: onHide,
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(),
                ),
              const SizedBox(width: 6),
              const Icon(Icons.drag_handle_rounded,
                  size: 18, color: _kMutedIconColor),
            ] else ...[
              if (onDelete != null) ...[
                InkWell(
                  key: Key('category_delete_btn_${category.id}'),
                  onTap: onDelete,
                  borderRadius: BorderRadius.circular(10),
                  child: const Padding(
                    padding: EdgeInsets.all(3),
                    child: Tooltip(
                      message: '카테고리 삭제',
                      child: Icon(
                        Icons.delete_outline_rounded,
                        size: 16,
                        color: _kMutedIconColor,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 2),
              ],
              const Icon(
                Icons.chevron_right_rounded,
                size: 18,
                color: _kMutedIconColor,
              ),
            ],
          ],
        ),
        SizedBox(height: isWideList ? 10 : 6),

        // 2. 본문 (리스트 모드는 콘텐츠 맞춤 높이 / 그리드 모드는 고정 영역 내 안전 배치)
        if (isWideList)
          bodyWidget
        else
          Expanded(
            child: SingleChildScrollView(
              physics: const NeverScrollableScrollPhysics(),
              child: bodyWidget,
            ),
          ),
      ],
    );

    final cardPadding = isWideList
        ? const EdgeInsets.fromLTRB(16, 14, 16, 14)
        : AppLayoutTokens.cardInternalPadding;

    // 사용자가 배경 사진을 직접 설정한 경우에만 사진 + 가독성 화이트 오버레이 적용
    if (skinTheme != null && hasPhotoBackground) {
      final photoCard = InkWell(
        onTap: isEditMode ? null : onTap,
        onLongPress: onLongPress,
        borderRadius: BorderRadius.circular(18),
        child: SkinThemeCardContainer(
          theme: skinTheme,
          borderless: true,
          backgroundImageUrl: category.background.imageUrl,
          padding: EdgeInsets.zero,
          child: Container(
            width: double.infinity,
            padding: cardPadding,
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.88),
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: _kCardBorder, width: 1),
            ),
            child: cardContent,
          ),
        ),
      );
      return isWideList
          ? photoCard
          : SizedBox(height: kFixedCardHeight, child: photoCard);
    }

    // 모든 카테고리(기본 + 커스텀 색상 변경 포함): 순백색(#FFFFFF) 바탕 + 연한 1px 보더(#E5E8EB) + 라운드 18
    final whiteMinimalCard = Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: _kCardBg,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: _kCardBorder, width: 1),
        boxShadow: const [
          BoxShadow(
            color: Color(0x05000000),
            blurRadius: 6,
            offset: Offset(0, 2),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(18),
        child: InkWell(
          onTap: isEditMode ? null : onTap,
          onLongPress: onLongPress,
          borderRadius: BorderRadius.circular(18),
          child: Padding(
            padding: cardPadding,
            child: cardContent,
          ),
        ),
      ),
    );

    return isWideList
        ? whiteMinimalCard
        : SizedBox(height: kFixedCardHeight, child: whiteMinimalCard);
  }

  /// 그룹 1: [커플, 솔로, 덕질, 아기, 반려동물, 직접 설정한 새 카테고리들]
  /// - 상단: 시작일 기준 'N일째' 가로 칩 최대 3개 (카테고리 포인트 컬러)
  /// - 하단: 순백 카드 위 플랫 리스트 행 + 1px 구분선(#F2F4F6) 최대 2개 (임박순, 지난 일정 제외)
  Widget _buildGroup1CountUpAndDdayBody(
    WidgetRef ref,
    CategoryThemePalette palette,
    bool hasCustomSkin,
  ) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final key = category.categoryKey;

    final chips = <String>[];

    BabyProfile? babyProfile;
    if (key == 'couple') {
      final totalDays = ref.watch(totalDaysTogetherProvider);
      chips.add('함께한 지 ${(totalDays < 0 ? 0 : totalDays) + 1}일째');
    } else if (key == 'baby') {
      if (category.metadata?['babyProfile'] != null) {
        try {
          babyProfile = BabyProfile.fromJson(
            Map<String, dynamic>.from(category.metadata!['babyProfile'] as Map),
          );
        } catch (_) {}
      }
      const babyController = BabyCategoryController();
      if (babyProfile != null) {
        chips.add(babyController.formatBabyDaysCount(babyProfile.birthDate));
        final rawAge =
            babyController.formatBabyAgeDetailed(babyProfile.birthDate);
        final compactAge = rawAge.contains('(')
            ? rawAge.substring(0, rawAge.indexOf('(')).trim()
            : rawAge;
        chips.add(compactAge);
      } else {
        chips.add('태어난 지 1일째');
        chips.add('생후 0개월 1일차');
      }
    } else if (key == 'solo') {
      SoloProfile? soloProfile;
      if (category.metadata?['soloProfile'] != null) {
        try {
          soloProfile = SoloProfile.fromJson(
            Map<String, dynamic>.from(category.metadata!['soloProfile'] as Map),
          );
        } catch (_) {}
      }
      final days = soloProfile?.daysCount() ??
          (countUpItems.isNotEmpty
              ? (today
                      .difference(DateTime(
                        countUpItems.first.date.year,
                        countUpItems.first.date.month,
                        countUpItems.first.date.day,
                      ))
                      .inDays +
                  1)
              : 1);
      chips.add('나에게 집중한 지 $days일째');
    } else if (key == 'fandom') {
      final fandomStartRaw = category.metadata?['fandomStartDate'] as String?;
      final debutRaw = category.metadata?['debutDate'] as String?;
      final fandomStart =
          fandomStartRaw != null ? DateTime.tryParse(fandomStartRaw) : null;
      final debutDate = debutRaw != null ? DateTime.tryParse(debutRaw) : null;
      if (fandomStart != null) {
        chips.add('입덕 ${_formatDaysCount(fandomStart)}');
      }
      if (debutDate != null) {
        chips.add('데뷔 ${_formatDaysCount(debutDate)}');
      }
    } else if (key == 'pet') {
      final petsRaw = category.metadata?['pets'] as List<dynamic>?;
      if (petsRaw != null) {
        for (final raw in petsRaw) {
          if (chips.length >= 3) break;
          try {
            final pet = PetProfile.fromJson(
              Map<String, dynamic>.from(raw as Map),
            );
            if (pet.daysTogether > 0) {
              chips.add('${pet.name} ${pet.daysTogether}일째');
            }
          } catch (_) {}
        }
      }
    } else if (customCountUpText != null && customCountUpText!.isNotEmpty) {
      chips.add(customCountUpText!);
    }

    // 아기 카드는 '태어난 지 N일째' + '생후 N개월 N일차' 핵심 2개 뱃지만 깔끔하게 노출
    if (key != 'baby') {
      for (final item in countUpItems) {
        if (chips.length >= 3) break;
        final text = '${item.title} ${_formatDaysCount(item.date)}';
        if (!chips.contains(text)) {
          chips.add(text);
        }
      }
    }

    final limitedChips = key == 'baby' ? chips.take(2).toList() : chips.take(3).toList();
    final upcomingEntries = <_UpcomingDdayEntry>[
      ..._upcomingFromPlanItems(countDownItems, now, today),
    ];

    if (key == 'couple') {
      final anniversaries = ref.watch(upcomingAnniversariesProvider);
      for (final anniv in anniversaries.take(5)) {
        final d = DateTime(anniv.date.year, anniv.date.month, anniv.date.day);
        if (d.isBefore(today)) continue;
        upcomingEntries.add(_UpcomingDdayEntry(
          title: anniv.label,
          dDayBadge: _formatUpcomingDday(d, today),
          sortDateTime: DateTime(d.year, d.month, d.day, 23, 59),
        ));
      }
      upcomingEntries.sort((a, b) => a.sortDateTime.compareTo(b.sortDateTime));
    } else if (key == 'baby' && babyProfile != null) {
      const babyController = BabyCategoryController();
      final vaccines = babyProfile.vaccineDoses.isNotEmpty
          ? babyProfile.vaccineDoses
          : kDefaultVaccineDoses;
      for (final v in vaccines) {
        if (v.isCompleted) continue;
        final target =
            babyController.calculateVaccineDoseTargetDate(babyProfile.birthDate, v);
        final d = DateTime(target.year, target.month, target.day);
        if (d.isBefore(today)) continue;
        upcomingEntries.add(_UpcomingDdayEntry(
          title: '💉 ${v.name}',
          dDayBadge: _formatUpcomingDday(d, today),
          sortDateTime: DateTime(d.year, d.month, d.day, 12, 0),
        ));
      }

      final checkups = babyProfile.checkupDoses.isNotEmpty
          ? babyProfile.checkupDoses
          : kDefaultHealthCheckupDoses;
      for (final c in checkups) {
        if (c.isCompleted) continue;
        final start = babyProfile.birthDate.add(Duration(days: c.startDays));
        final end = babyProfile.birthDate.add(Duration(days: c.endDays));
        final startDay = DateTime(start.year, start.month, start.day);
        final endDay = DateTime(end.year, end.month, end.day);
        if (endDay.isBefore(today)) continue;
        final targetDay = startDay.isBefore(today) ? endDay : startDay;
        upcomingEntries.add(_UpcomingDdayEntry(
          title: '🩺 ${c.stage}차 영유아 건강검진',
          dDayBadge: _formatUpcomingDday(targetDay, today),
          sortDateTime: DateTime(targetDay.year, targetDay.month, targetDay.day, 12, 0),
        ));
      }
      upcomingEntries.sort((a, b) => a.sortDateTime.compareTo(b.sortDateTime));
    } else if (key == 'pet') {
      final petsRaw = category.metadata?['pets'] as List<dynamic>?;
      if (petsRaw != null) {
        final seenPetKeys = {
          for (final e in upcomingEntries)
            '${e.title.toLowerCase()}|${e.sortDateTime.year}-${e.sortDateTime.month}-${e.sortDateTime.day}',
        };
        for (final raw in petsRaw) {
          try {
            final pet = PetProfile.fromJson(
              Map<String, dynamic>.from(raw as Map),
            );
            final nextBday = pet.nextUpcomingBirthday;
            if (nextBday == null || nextBday.isBefore(today)) continue;
            final title = '🎂 ${pet.name} 생일';
            final dedupeKey =
                '${title.toLowerCase()}|${nextBday.year}-${nextBday.month}-${nextBday.day}';
            if (seenPetKeys.add(dedupeKey)) {
              upcomingEntries.add(_UpcomingDdayEntry(
                title: title,
                dDayBadge: _formatUpcomingDday(nextBday, today),
                sortDateTime:
                    DateTime(nextBday.year, nextBday.month, nextBday.day, 12, 0),
              ));
            }
          } catch (_) {}
        }
        upcomingEntries.sort((a, b) => a.sortDateTime.compareTo(b.sortDateTime));
      }
    }

    final upcoming = upcomingEntries.take(2).toList();

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // 상단 N일째 서브 상태 칩 영역 (최대 3개, 1줄 가로 스크롤)
        if (limitedChips.isNotEmpty) ...[
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            physics: const BouncingScrollPhysics(),
            child: Row(
              children: [
                for (final label in limitedChips)
                  Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: Container(
                      padding: EdgeInsets.symmetric(
                        horizontal: isWideList ? 9 : 8,
                        vertical: isWideList ? 4 : 3,
                      ),
                      decoration: BoxDecoration(
                        color: palette.chipBg,
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        label,
                        style: TextStyle(
                          fontSize: isWideList ? 11.5 : 10.5,
                          fontWeight: FontWeight.w700,
                          color: palette.primary,
                          height: 1.15,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          SizedBox(height: isWideList ? (upcoming.isNotEmpty ? 10 : 8) : 6),
        ],

        // 하단 다가오는 D-Day 플랫 리스트 행 (최대 2개, 이중 박스 제거)
        if (upcoming.isNotEmpty)
          _buildScheduleList(
            upcoming,
            palette,
            hasCustomSkin: hasCustomSkin,
            showTopDivider: isWideList,
          )
        else
          _buildEmptyPlaceholder(hasCustomSkin: hasCustomSkin, palette: palette),
      ],
    );
  }

  /// 그룹 2: [시험/자격증, 결혼 준비, 생일, 일정/약속, 목표/버킷리스트, 루틴/주간계획표, 취미, 여행]
  /// - N일째 표기 없이, 오직 다가오는 'D-Day 일정'만 최대 3개까지 플랫 리스트 행으로 표기
  Widget _buildGroup2DdayOnlyBody(
    WidgetRef ref,
    CategoryThemePalette palette,
    bool hasCustomSkin,
  ) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final key = category.categoryKey;
    final entries = <_UpcomingDdayEntry>[];

    if (key == 'exam' || key == 'study') {
      final raw = category.metadata?['exams'] as List<dynamic>?;
      final seenExamKeys = <String>{};
      if (raw != null) {
        for (final r in raw) {
          try {
            final exam = ExamProfile.fromJson(Map<String, dynamic>.from(r as Map));
            if (exam.isHidden) continue;
            for (final stage in exam.stages) {
              if (stage.isCompleted) continue;
              final target = (stage.stageType == ExamStageType.application &&
                      stage.endDate != null &&
                      today.isAfter(DateTime(stage.startDate.year,
                          stage.startDate.month, stage.startDate.day)))
                  ? stage.endDate!
                  : stage.startDate;
              final d = DateTime(target.year, target.month, target.day);
              if (!d.isBefore(today)) {
                final cleanTitle =
                    ExamTitleFormatter.formatStageTitle(exam.title, stage.name);
                final dedupeKey =
                    '${cleanTitle.toLowerCase()}|${d.year}-${d.month}-${d.day}';
                if (seenExamKeys.add(dedupeKey)) {
                  entries.add(_UpcomingDdayEntry(
                    title: cleanTitle,
                    dDayBadge: _formatUpcomingDday(d, today),
                    sortDateTime: d,
                  ));
                }
              }
            }
            for (final sub in exam.subjects) {
              if (sub.isCompleted) continue;
              final d = DateTime(
                  sub.examDate.year, sub.examDate.month, sub.examDate.day);
              if (!d.isBefore(today)) {
                final cleanTitle = ExamTitleFormatter.formatStageTitle(
                    exam.title, sub.subjectName);
                final dedupeKey =
                    '${cleanTitle.toLowerCase()}|${d.year}-${d.month}-${d.day}';
                if (seenExamKeys.add(dedupeKey)) {
                  entries.add(_UpcomingDdayEntry(
                    title: cleanTitle,
                    dDayBadge: _formatUpcomingDday(d, today),
                    sortDateTime: d,
                  ));
                }
              }
            }
          } catch (_) {}
        }
      }
      // exam-plan-* 미러 항목은 위 exams 메타데이터와 중복되므로 제외하고,
      // 직접 추가된 일반 일정만 중복 체크 후 병합한다.
      final nonMirrorPlans =
          countDownItems.where((p) => !p.id.startsWith('exam-plan-')).toList();
      for (final planEntry in _upcomingFromPlanItems(nonMirrorPlans, now, today)) {
        final cleanTitle = ExamTitleFormatter.cleanPlanItemTitle(planEntry.title);
        final d = planEntry.sortDateTime;
        final dedupeKey =
            '${cleanTitle.toLowerCase()}|${d.year}-${d.month}-${d.day}';
        if (seenExamKeys.add(dedupeKey)) {
          entries.add(_UpcomingDdayEntry(
            title: cleanTitle,
            dDayBadge: planEntry.dDayBadge,
            sortDateTime: d,
          ));
        }
      }
    } else if (key == 'wedding') {
      final weddingDate = ref.watch(weddingDateProvider);
      if (weddingDate != null) {
        final wd =
            DateTime(weddingDate.year, weddingDate.month, weddingDate.day);
        if (!wd.isBefore(today)) {
          entries.add(_UpcomingDdayEntry(
            title: '💍 본식 (결혼식)',
            dDayBadge: _formatUpcomingDday(wd, today),
            sortDateTime: wd,
          ));
        }
      }
      final weddingItems = ref.watch(weddingListProvider);
      for (final item in weddingItems) {
        if (item.isCompleted || item.targetDate == null) continue;
        final d = DateTime(item.targetDate!.year, item.targetDate!.month,
            item.targetDate!.day);
        if (!d.isBefore(today)) {
          entries.add(_UpcomingDdayEntry(
            title: item.title,
            dDayBadge: _formatUpcomingDday(d, today),
            sortDateTime: d,
          ));
        }
      }
      entries.addAll(_upcomingFromPlanItems(countDownItems, now, today));
    } else if (key == 'travel') {
      final trips = ref.watch(travelTripListProvider);
      final seenTravelKeys = <String>{};
      for (final trip in trips) {
        final s = DateTime(
            trip.startDate.year, trip.startDate.month, trip.startDate.day);
        final e =
            DateTime(trip.endDate.year, trip.endDate.month, trip.endDate.day);
        if (e.isBefore(today)) continue; // 지난 여행은 보관함으로 분리
        final isOngoing = !today.isBefore(s) && !today.isAfter(e);
        final sortDt = isOngoing ? today : s;
        final dedupeKey =
            '${trip.destination.toLowerCase()}|${sortDt.year}-${sortDt.month}-${sortDt.day}';
        if (seenTravelKeys.add(dedupeKey)) {
          entries.add(_UpcomingDdayEntry(
            title: trip.destination,
            dDayBadge: isOngoing
                ? '${trip.currentDayNumber()}일차'
                : _formatUpcomingDday(s, today),
            sortDateTime: sortDt,
          ));
        }
      }
      for (final item in _upcomingFromPlanItems(countDownItems, now, today)) {
        final d = item.sortDateTime;
        final dedupeKey =
            '${item.title.toLowerCase()}|${d.year}-${d.month}-${d.day}';
        if (seenTravelKeys.add(dedupeKey)) {
          entries.add(item);
        }
      }
    } else if (key == 'group') {
      final groupSchedules = ref.watch(groupScheduleListProvider);
      final seenGroupKeys = <String>{};
      for (final sched in groupSchedules) {
        if (sched.isPassed) continue;
        final d = DateTime(
          sched.dateTime.year,
          sched.dateTime.month,
          sched.dateTime.day,
        );
        final t = TimeOfDay(
          hour: sched.dateTime.hour,
          minute: sched.dateTime.minute,
        );
        if (!_isUpcoming(d, t, now, today)) continue;
        final dedupeKey =
            '${sched.title.toLowerCase()}|${d.year}-${d.month}-${d.day}';
        if (seenGroupKeys.add(dedupeKey)) {
          entries.add(_UpcomingDdayEntry(
            title: sched.title,
            dDayBadge: _formatUpcomingDday(d, today),
            sortDateTime: sched.dateTime,
          ));
        }
      }
      for (final item in _upcomingFromPlanItems(countDownItems, now, today)) {
        final d = item.sortDateTime;
        final dedupeKey =
            '${item.title.toLowerCase()}|${d.year}-${d.month}-${d.day}';
        if (seenGroupKeys.add(dedupeKey)) {
          entries.add(item);
        }
      }
    } else if (key == 'hobby') {
      final schedules = ref.watch(hobbyScheduleListProvider);
      final hobbies = ref.watch(hobbyListProvider);
      for (final sched in schedules) {
        final d = DateTime(sched.date.year, sched.date.month, sched.date.day);
        final t = sched.hasTime
            ? TimeOfDay(hour: sched.date.hour, minute: sched.date.minute)
            : null;
        if (!_isUpcoming(d, t, now, today)) continue;
        final hMatch = hobbies.where((h) => h.id == sched.hobbyId);
        final prefix = hMatch.isNotEmpty ? '${hMatch.first.icon} ' : '';
        entries.add(_UpcomingDdayEntry(
          title: '$prefix${sched.title}',
          dDayBadge: _formatUpcomingDday(d, today),
          sortDateTime: sched.date,
        ));
      }
      entries.addAll(_upcomingFromPlanItems(countDownItems, now, today));
    } else if (key == 'routine') {
      final seenRoutineKeys = <String>{};
      // 1) category.metadata['routines']에 저장된 루틴 항목 동기화
      final rawRoutines = category.metadata?['routines'] as List<dynamic>?;
      if (rawRoutines != null) {
        for (final r in rawRoutines) {
          try {
            final routine = RoutineItem.fromJson(
              Map<String, dynamic>.from(r as Map),
            );
            if (routine.isArchived || routine.daysOfWeek.isEmpty) continue;
            final nextDate = routine.nextUpcomingDate(now);
            final nd = DateTime(nextDate.year, nextDate.month, nextDate.day);
            final dedupeKey =
                '${routine.title.toLowerCase()}|${nd.year}-${nd.month}-${nd.day}';
            if (seenRoutineKeys.add(dedupeKey)) {
              entries.add(_UpcomingDdayEntry(
                title: routine.title,
                dDayBadge: _formatUpcomingDday(nd, today),
                sortDateTime: nextDate,
              ));
            }
          } catch (_) {}
        }
      }
      // 2) planListProvider의 일반/반복 루틴 일정 병합
      final allRoutineItems = [...countDownItems, ...countUpItems];
      for (final item in allRoutineItems) {
        final hour = item.deadlineTime?.hour ?? 23;
        final minute = item.deadlineTime?.minute ?? 59;
        DateTime? nextDate;
        if (item.repeatConfig.type == RepeatType.daily) {
          final cand = DateTime(today.year, today.month, today.day, hour, minute);
          nextDate = cand.isAfter(now) ? cand : cand.add(const Duration(days: 1));
        } else if (item.repeatConfig.type == RepeatType.weekly &&
            item.repeatConfig.weekdays.isNotEmpty) {
          for (int i = 0; i <= 7; i++) {
            final check = today.add(Duration(days: i));
            final wd = check.weekday % 7;
            if (item.repeatConfig.weekdays.contains(wd) ||
                item.repeatConfig.weekdays.contains(check.weekday)) {
              final cand =
                  DateTime(check.year, check.month, check.day, hour, minute);
              if (cand.isAfter(now) || i > 0) {
                nextDate = cand;
                break;
              }
            }
          }
        } else if (_isUpcoming(item.date, item.deadlineTime, now, today)) {
          nextDate = DateTime(
              item.date.year, item.date.month, item.date.day, hour, minute);
        }
        if (nextDate != null) {
          final nd = DateTime(nextDate.year, nextDate.month, nextDate.day);
          final dedupeKey =
              '${item.title.toLowerCase()}|${nd.year}-${nd.month}-${nd.day}';
          if (seenRoutineKeys.add(dedupeKey)) {
            entries.add(_UpcomingDdayEntry(
              title: item.title,
              dDayBadge: _formatUpcomingDday(nd, today),
              sortDateTime: nextDate,
            ));
          }
        }
      }
    } else if (key == 'goal') {
      final rawGoals = category.metadata?['goals'] as List<dynamic>?;
      final completedGoalIds = <String>{};
      final seenGoalIds = <String>{};
      final seenGoalKeys = <String>{};
      if (rawGoals != null) {
        for (final r in rawGoals) {
          try {
            final goal = GoalItem.fromJson(Map<String, dynamic>.from(r as Map));
            if (goal.isCompleted || goal.isArchived) {
              completedGoalIds.add(goal.id);
              continue;
            }
            if (goal.deadline == null) continue;
            final d = DateTime(
              goal.deadline!.year,
              goal.deadline!.month,
              goal.deadline!.day,
            );
            if (d.isBefore(today)) continue;
            seenGoalIds.add(goal.id);
            final dedupeKey =
                '${goal.title.toLowerCase()}|${d.year}-${d.month}-${d.day}';
            if (seenGoalKeys.add(dedupeKey)) {
              entries.add(_UpcomingDdayEntry(
                title: goal.title,
                dDayBadge: _formatUpcomingDday(d, today),
                sortDateTime: DateTime(d.year, d.month, d.day, 23, 59),
              ));
            }
          } catch (_) {}
        }
      }
      final remainingPlans = countDownItems
          .where((p) =>
              !completedGoalIds.contains(p.id) && !seenGoalIds.contains(p.id))
          .toList();
      for (final item in _upcomingFromPlanItems(remainingPlans, now, today)) {
        final d = item.sortDateTime;
        final dedupeKey =
            '${item.title.toLowerCase()}|${d.year}-${d.month}-${d.day}';
        if (seenGoalKeys.add(dedupeKey)) {
          entries.add(item);
        }
      }
    } else if (key == 'birthday') {
      final rawFriends = category.metadata?['friends'] as List<dynamic>?;
      final seenIds = <String>{};
      final seenKeys = <String>{};
      if (rawFriends != null) {
        for (final r in rawFriends) {
          try {
            final friend = BirthdayProfile.fromJson(
              Map<String, dynamic>.from(r as Map),
            );
            final nextDate = friend.nextBirthdayDate();
            final d = DateTime(nextDate.year, nextDate.month, nextDate.day);
            if (d.isBefore(today)) continue;
            seenIds.add(friend.id);
            final title = '${friend.name} 생일';
            final dedupeKey =
                '${title.toLowerCase()}|${d.year}-${d.month}-${d.day}';
            if (seenKeys.add(dedupeKey)) {
              entries.add(_UpcomingDdayEntry(
                title: title,
                dDayBadge: _formatUpcomingDday(d, today),
                sortDateTime: DateTime(d.year, d.month, d.day, 23, 59),
              ));
            }
          } catch (_) {}
        }
      }
      final remainingPlans =
          countDownItems.where((p) => !seenIds.contains(p.id)).toList();
      for (final item in _upcomingFromPlanItems(remainingPlans, now, today)) {
        final d = item.sortDateTime;
        final dedupeKey =
            '${item.title.toLowerCase()}|${d.year}-${d.month}-${d.day}';
        if (seenKeys.add(dedupeKey)) {
          entries.add(item);
        }
      }
    } else if (key == 'plan' || key == 'appointment') {
      final rawAppts = category.metadata?['appointments'] as List<dynamic>?;
      final archivedIds = <String>{};
      final seenIds = <String>{};
      final seenKeys = <String>{};
      if (rawAppts != null) {
        for (final r in rawAppts) {
          try {
            final appt = AppointmentItem.fromJson(
              Map<String, dynamic>.from(r as Map),
            );
            if (appt.isArchived) {
              archivedIds.add(appt.id);
              continue;
            }
            final d = DateTime(appt.date.year, appt.date.month, appt.date.day);
            final effectiveTime = appt.isAllDay ? null : appt.time;
            if (!_isUpcoming(d, effectiveTime, now, today)) continue;
            seenIds.add(appt.id);
            final sortDt = effectiveTime != null
                ? DateTime(d.year, d.month, d.day, effectiveTime.hour,
                    effectiveTime.minute)
                : DateTime(d.year, d.month, d.day, 23, 59);
            final dedupeKey =
                '${appt.title.toLowerCase()}|${d.year}-${d.month}-${d.day}';
            if (seenKeys.add(dedupeKey)) {
              entries.add(_UpcomingDdayEntry(
                title: appt.title,
                dDayBadge: _formatUpcomingDday(d, today),
                sortDateTime: sortDt,
              ));
            }
          } catch (_) {}
        }
      }
      final remainingPlans = countDownItems
          .where((p) => !archivedIds.contains(p.id) && !seenIds.contains(p.id))
          .toList();
      for (final item in _upcomingFromPlanItems(remainingPlans, now, today)) {
        final d = item.sortDateTime;
        final dedupeKey =
            '${item.title.toLowerCase()}|${d.year}-${d.month}-${d.day}';
        if (seenKeys.add(dedupeKey)) {
          entries.add(item);
        }
      }
    } else {
      entries.addAll(_upcomingFromPlanItems(countDownItems, now, today));
    }

    entries.sort((a, b) => a.sortDateTime.compareTo(b.sortDateTime));
    final top3 = entries.take(3).toList();

    if (top3.isEmpty) {
      return _buildEmptyPlaceholder(
        hasCustomSkin: hasCustomSkin,
        palette: palette,
      );
    }

    return _buildScheduleList(
      top3,
      palette,
      hasCustomSkin: hasCustomSkin,
      showTopDivider: isWideList,
    );
  }

  /// 그룹 3: [군대 (곰신)]
  /// - 슬림 복무율 프로그레스 바(%) 유지 + 바로 아래 가장 가까운 다가오는 D-Day 일정 최대 2개 표기
  Widget _buildGroup3MilitaryBody(
    WidgetRef ref,
    CategoryThemePalette palette,
    bool hasCustomSkin,
  ) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final service = ref.watch(militaryServiceProvider);
    final progress = ref.watch(militaryProgressProvider);
    final dischargeDday = ref.watch(militaryDischargeDdayProvider);
    final nextRankMilestone = ref.watch(militaryNextRankMilestoneProvider);
    final progressPercent = (progress * 100).toStringAsFixed(1);

    // 가장 가까운 다가오는 군대 D-Day 최대 2개 산출 (등록된 출타 + 진급 + 전역 + 커스텀 일정)
    final candidates = <_UpcomingDdayEntry>[];
    for (final leave in service.leaves) {
      final ld = DateTime(
        leave.startDate.year,
        leave.startDate.month,
        leave.startDate.day,
      );
      if (!ld.isBefore(today)) {
        candidates.add(_UpcomingDdayEntry(
          title: '${leave.type.emoji} ${leave.summaryLabel}',
          dDayBadge: _formatUpcomingDday(ld, today),
          sortDateTime: ld,
        ));
      }
    }
    if (service.nextLeaveDate != null && candidates.isEmpty) {
      final ld = DateTime(service.nextLeaveDate!.year,
          service.nextLeaveDate!.month, service.nextLeaveDate!.day);
      if (!ld.isBefore(today)) {
        candidates.add(_UpcomingDdayEntry(
          title: '🏖️ 다음 휴가',
          dDayBadge: _formatUpcomingDday(ld, today),
          sortDateTime: ld,
        ));
      }
    }
    if (nextRankMilestone != null) {
      final rd = DateTime(nextRankMilestone.startDate.year,
          nextRankMilestone.startDate.month, nextRankMilestone.startDate.day);
      if (!rd.isBefore(today)) {
        candidates.add(_UpcomingDdayEntry(
          title: '🎖️ ${nextRankMilestone.rank.labelKo} 진급',
          dDayBadge: _formatUpcomingDday(rd, today),
          sortDateTime: rd,
        ));
      }
    }
    final dd = DateTime(service.effectiveDischargeDate.year,
        service.effectiveDischargeDate.month, service.effectiveDischargeDate.day);
    if (!dd.isBefore(today)) {
      candidates.add(_UpcomingDdayEntry(
        title: '🎉 전역일 (만기제대)',
        dDayBadge: _formatUpcomingDday(dd, today),
        sortDateTime: dd,
      ));
    }
    final customMilitaryItems = countDownItems
        .where((item) => !item.id.startsWith('mil-leave-'))
        .toList();
    candidates.addAll(_upcomingFromPlanItems(customMilitaryItems, now, today));
    candidates.sort((a, b) => a.sortDateTime.compareTo(b.sortDateTime));

    final topTwo = candidates.take(2).toList();

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Expanded(
              child: Text(
                '복무율 $progressPercent%',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: isWideList ? 12 : 11,
                  fontWeight: FontWeight.w700,
                  color: palette.primary,
                  height: 1.15,
                ),
              ),
            ),
            const SizedBox(width: 4),
            Flexible(
              fit: FlexFit.loose,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerRight,
                child: Text(
                  '전역 $dischargeDday',
                  maxLines: 1,
                  style: TextStyle(
                    fontSize: isWideList ? 12.5 : 11,
                    fontWeight: FontWeight.w800,
                    color: hasCustomSkin ? palette.text : _kTitleColor,
                    height: 1.15,
                  ),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 5),
        ClipRRect(
          borderRadius: BorderRadius.circular(999),
          child: Container(
            height: 5,
            width: double.infinity,
            color: _kDividerColor,
            alignment: Alignment.centerLeft,
            child: FractionallySizedBox(
              widthFactor: progress.clamp(0.0, 1.0),
              child: Container(
                decoration: BoxDecoration(
                  color: palette.primary,
                  borderRadius: BorderRadius.circular(999),
                ),
              ),
            ),
          ),
        ),
        SizedBox(height: isWideList ? 10 : 6),
        if (topTwo.isNotEmpty)
          _buildScheduleList(
            topTwo,
            palette,
            hasCustomSkin: hasCustomSkin,
            showTopDivider: isWideList,
          )
        else
          _buildEmptyPlaceholder(
            hasCustomSkin: hasCustomSkin,
            palette: palette,
          ),
      ],
    );
  }

  /// 순백 카드 위 플랫 일정 리스트 (이중 박스 제거 + 1px 구분선 #F2F4F6)
  Widget _buildScheduleList(
    List<_UpcomingDdayEntry> entries,
    CategoryThemePalette palette, {
    required bool hasCustomSkin,
    required bool showTopDivider,
  }) {
    final dividerColor = hasCustomSkin
        ? palette.text.withValues(alpha: 0.12)
        : _kDividerColor;

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (showTopDivider)
          Divider(height: 1, thickness: 1, color: dividerColor),
        for (int i = 0; i < entries.length; i++) ...[
          _buildScheduleRow(
            entries[i].title,
            entries[i].dDayBadge,
            palette,
            hasCustomSkin: hasCustomSkin,
            isFirst: i == 0,
            isLast: i == entries.length - 1,
          ),
          if (i < entries.length - 1)
            Divider(height: 1, thickness: 1, color: dividerColor),
        ],
      ],
    );
  }

  /// 플랫 일정 행 (선명한 일정 제목 + 우측 포인트 컬러 D-Day 시선 앵커)
  Widget _buildScheduleRow(
    String title,
    String dDayBadge,
    CategoryThemePalette palette, {
    required bool hasCustomSkin,
    required bool isFirst,
    required bool isLast,
  }) {
    final EdgeInsets rowPadding;
    if (isWideList) {
      rowPadding = EdgeInsets.only(
        top: 9,
        bottom: isLast ? 2 : 9,
      );
    } else {
      rowPadding = EdgeInsets.only(
        top: isFirst ? 3 : 5,
        bottom: isLast ? 2 : 5,
      );
    }

    return Padding(
      padding: rowPadding,
      child: Row(
        children: [
          Expanded(
            child: Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: isWideList ? 14 : 12,
                fontWeight: FontWeight.w600,
                color: hasCustomSkin ? palette.text : _kTitleColor,
                letterSpacing: -0.2,
              ),
            ),
          ),
          SizedBox(width: isWideList ? 12 : 6),
          ConstrainedBox(
            constraints: BoxConstraints(maxWidth: isWideList ? 96 : 56),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerRight,
              child: Text(
                dDayBadge,
                maxLines: 1,
                style: TextStyle(
                  fontSize: isWideList ? 14 : 12,
                  fontWeight: FontWeight.w800,
                  color: palette.primary,
                  letterSpacing: -0.2,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// 얇은 구분선 아래 균형 잡힌 상하 패딩으로 정돈된 빈 상태 안내 문구
  Widget _buildEmptyPlaceholder({
    required bool hasCustomSkin,
    required CategoryThemePalette palette,
  }) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Divider(height: 1, thickness: 1, color: _kDividerColor),
        Padding(
          padding: EdgeInsets.only(
            top: isWideList ? 16 : 20,
            bottom: isWideList ? 4 : 16,
          ),
          child: Text(
            '등록된 일정이 없어요',
            textAlign: TextAlign.center,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: isWideList ? 13 : 11.5,
              color: _kEmptyTextColor,
              fontWeight: FontWeight.w500,
              letterSpacing: -0.1,
            ),
          ),
        ),
      ],
    );
  }
}
