import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/icons/haruchip_icon_viewer.dart';
import '../../../core/theme/category_theme_repository.dart';
import '../../../core/theme/category_theme_tokens.dart';
import '../../../design_system/app_spacing.dart';
import '../../../design_system/colors.dart';
import '../../../design_system/typography.dart';
import '../../categories/providers/category_provider.dart';
import '../../friends/providers/friend_system_provider.dart';
import '../../plan/models/plan_item.dart';
import '../../plan/providers/plan_provider.dart'
    show planItemsByCategoryProvider, planItemsForCategoryProvider;
import '../../shared/widgets/add_event_bottom_sheet.dart';
import '../../shared/widgets/haru_calendar_picker.dart';
import '../../shared/widgets/inline_friend_invite_sheet.dart';
import '../models/military_rank.dart';
import '../models/military_service.dart';
import '../providers/military_provider.dart';
import '../../../shared/widgets/app_modal_bottom_sheet.dart';

/// 군대(곰신) 카테고리 전용 파스텔 무테두리 컴팩트 대시보드 뷰
///
/// 1) 상단 대표 프로필 + 소수점 6자리 실시간 복무율 게이지 (무스크롤 컴팩트 피팅)
/// 2) 6대 핵심 복무 지표 2x3 컴팩트 그리드
/// 3) 호봉/계급 2단계 진급 타임라인 바 (인라인 날짜 터치 수정 & 동적 재계산)
/// 4) 휴가·외박·외출·면회 관리 엔진 (단일/연속 자동 일수 계산 + 캘린더 연속 바 동기화)
/// 5) 군대 전용 D-Day 리스트 (추가/편집 + 섹션 숨김/순서 편집 연동)
class MilitaryCategoryView extends ConsumerStatefulWidget {
  const MilitaryCategoryView({super.key, this.categoryId});

  final String? categoryId;

  @override
  ConsumerState<MilitaryCategoryView> createState() =>
      _MilitaryCategoryViewState();
}

class _MilitaryCategoryViewState extends ConsumerState<MilitaryCategoryView> {
  Timer? _liveTicker;
  DateTime _now = DateTime.now();

  @override
  void initState() {
    super.initState();
    _liveTicker = Timer.periodic(const Duration(milliseconds: 100), (_) {
      if (mounted) {
        setState(() => _now = DateTime.now());
      }
    });
  }

  @override
  void dispose() {
    _liveTicker?.cancel();
    super.dispose();
  }

  String _fmtDate(DateTime d) =>
      '${d.year}.${d.month.toString().padLeft(2, '0')}.${d.day.toString().padLeft(2, '0')}';

  Future<void> _editHobongDate(
    BuildContext context,
    HobongInfo hobongInfo,
  ) async {
    final picked = await showHaruDatePicker(
      context,
      initialDate: hobongInfo.nextHobongDate,
      firstDate: DateTime(2015),
      lastDate: DateTime(2040),
    );
    if (picked != null && mounted) {
      final catId = widget.categoryId;
      if (catId != null && catId.isNotEmpty) {
        ref
            .read(militaryServiceByCategoryProvider(catId).notifier)
            .setCustomNextHobongDate(picked);
      } else {
        ref.read(militaryServiceProvider.notifier).setCustomNextHobongDate(picked);
      }
    }
  }

  Future<void> _editRankDate(
    BuildContext context,
    RankPromotionProgress rankProgress,
  ) async {
    final picked = await showHaruDatePicker(
      context,
      initialDate: rankProgress.targetDate,
      firstDate: DateTime(2015),
      lastDate: DateTime(2040),
    );
    if (picked != null && mounted) {
      final catId = widget.categoryId;
      if (catId != null && catId.isNotEmpty) {
        ref
            .read(militaryServiceByCategoryProvider(catId).notifier)
            .setCustomNextRankDate(picked);
      } else {
        ref.read(militaryServiceProvider.notifier).setCustomNextRankDate(picked);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final categoryId = widget.categoryId;
    final hasScopedId = categoryId != null && categoryId.isNotEmpty;
    final tokens = hasScopedId
        ? ref.watch(
            categoryThemeTokensByIdProvider((
              categoryId: categoryId,
              categoryKey: 'military',
            )),
          )
        : ref.watch(categoryThemeTokensByKeyProvider('military'));
    final service = hasScopedId
        ? ref.watch(militaryServiceByCategoryProvider(categoryId))
        : ref.watch(militaryServiceProvider);
    final dischargeDday = hasScopedId
        ? ref.watch(militaryDischargeDdayByCategoryProvider(categoryId))
        : ref.watch(militaryDischargeDdayProvider);
    final nextLeaveDday = hasScopedId
        ? ref.watch(militaryLeaveDdayByCategoryProvider(categoryId))
        : ref.watch(militaryLeaveDdayProvider);
    final militaryPlans = hasScopedId
        ? ref.watch(
            planItemsForCategoryProvider((
              categoryId: categoryId,
              categoryKey: 'military',
            )),
          )
        : ref.watch(planItemsByCategoryProvider('military'));

    final effectiveDischarge = service.effectiveDischargeDate;
    final today = DateTime(_now.year, _now.month, _now.day);
    final enlistDay = DateTime(
      service.enlistDate.year,
      service.enlistDate.month,
      service.enlistDate.day,
    );
    final dischargeDay = DateTime(
      effectiveDischarge.year,
      effectiveDischarge.month,
      effectiveDischarge.day,
    );

    final totalDays = dischargeDay.difference(enlistDay).inDays.clamp(1, 99999);
    final servedDays =
        (today.difference(enlistDay).inDays + 1).clamp(0, totalDays);
    final remainingDays = dischargeDay.difference(today).inDays.clamp(0, 99999);

    final exactProgress = calculateExactServiceProgress(
      enlistDate: service.enlistDate,
      dischargeDate: effectiveDischarge,
      now: _now,
    );
    final exactPercentStr = (exactProgress * 100).toStringAsFixed(6);

    final hobongInfo = calculateHobongInfo(
      service.enlistDate,
      now: _now,
      customNextHobongDate: service.customNextHobongDate,
    );
    final rankProgress = calculateRankPromotionProgress(
      service.enlistDate,
      effectiveDischarge,
      now: _now,
      customNextRankDate: service.customNextRankDate,
    );
    final remainingWorkdays = calculateRemainingWorkdays(
      dischargeDate: effectiveDischarge,
      leaveRanges: service.leaves
          .map((l) => (startDate: l.startDate, endDate: l.endDate))
          .toList(),
      today: today,
    );

    final nextRankDdayStr = rankProgress.nextRank != null
        ? (rankProgress.dDay == 0 ? 'D-Day' : 'D-${rankProgress.dDay}')
        : '병장 만기';

    final sortedLeaves = List<MilitaryLeaveRecord>.from(service.leaves)
      ..sort((a, b) => a.startDate.compareTo(b.startDate));

    final customDdayItems = militaryPlans
        .where((item) => !item.id.startsWith('mil-leave-'))
        .toList()
      ..sort((a, b) => a.date.compareTo(b.date));

    final orderedSections = service.sectionOrder.isNotEmpty
        ? service.sectionOrder
        : kDefaultMilitarySectionOrder;

    final sectionWidgets = <Widget>[];
    for (final secKey in orderedSections) {
      if (service.hiddenSections.contains(secKey)) continue;
      Widget? section;
      switch (secKey) {
        case 'metrics':
          section = _buildSixMetricsGrid(
            tokens: tokens,
            totalDays: totalDays,
            servedDays: servedDays,
            remainingDays: remainingDays,
            nextRankDdayStr: nextRankDdayStr,
            remainingWorkdays: remainingWorkdays,
            nextLeaveDday: nextLeaveDday ?? '미등록',
          );
          break;
        case 'timeline':
          section = _buildPromotionTimelineCard(
            context: context,
            tokens: tokens,
            service: service,
            hobongInfo: hobongInfo,
            rankProgress: rankProgress,
          );
          break;
        case 'leaves':
          section = _buildLeaveManagementSection(
            context: context,
            tokens: tokens,
            service: service,
            leaves: sortedLeaves,
            today: today,
          );
          break;
        case 'ddayList':
          section = _buildMilitaryDdayListSection(
            context: context,
            tokens: tokens,
            items: customDdayItems,
            today: today,
          );
          break;
      }
      if (section != null) {
        sectionWidgets.add(const SizedBox(height: 9));
        sectionWidgets.add(section);
      }
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // 1. 상단 대표 프로필 & 실시간 정밀 복무율 게이지 (무스크롤 컴팩트 피팅)
        _buildHeroProfileCard(
          context: context,
          tokens: tokens,
          service: service,
          hobongInfo: hobongInfo,
          effectiveDischarge: effectiveDischarge,
          dischargeDday: dischargeDday,
          exactProgress: exactProgress,
          exactPercentStr: exactPercentStr,
        ),
        ...sectionWidgets,
      ],
    );
  }

  Widget _buildHeroProfileCard({
    required BuildContext context,
    required CategoryThemeTokens tokens,
    required MilitaryService service,
    required HobongInfo hobongInfo,
    required DateTime effectiveDischarge,
    required String dischargeDday,
    required double exactProgress,
    required String exactPercentStr,
  }) {
    final rankBadgeText =
        '${service.branch.labelKo} ${hobongInfo.currentRank.labelKo} ${hobongInfo.currentHobong}호봉';

    return Material(
      color: Colors.transparent,
      child: InkWell(
        key: const Key('military_hero_profile_card'),
        onTap: () => showMilitaryProfileEditSheet(
          context,
          ref,
          categoryId: widget.categoryId,
        ),
        borderRadius: BorderRadius.circular(18),
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.fromLTRB(13, 11, 13, 11),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                tokens.cardTintColor,
                tokens.cardTintStrongColor,
              ],
            ),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: tokens.borderColor, width: 1),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.04),
                blurRadius: 10,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  // 베레모 곰돌이 벡터 아바타 (컴팩트 44x44)
                  Stack(
                    clipBehavior: Clip.none,
                    children: [
                      Container(
                        width: 44,
                        height: 44,
                        decoration: BoxDecoration(
                          color: tokens.iconBadgeBgColor,
                          shape: BoxShape.circle,
                        ),
                        alignment: Alignment.center,
                        child: const HaruChipIconViewer(
                          iconKey: 'simple_bear',
                          size: 28,
                        ),
                      ),
                      Positioned(
                        top: -2,
                        right: -2,
                        child: Container(
                          padding: const EdgeInsets.all(3),
                          decoration: BoxDecoration(
                            color: tokens.accentColor,
                            shape: BoxShape.circle,
                          ),
                          child: Icon(
                            Icons.military_tech_rounded,
                            size: 11,
                            color: tokens.onAccentColor,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(width: 10),

                  // 닉네임 + 계급/호봉 뱃지 + 입대~전역일
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Flexible(
                              child: Text(
                                service.soldierName,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: AppTypography.heading2.copyWith(
                                  fontSize: 15.5,
                                  fontWeight: FontWeight.w800,
                                  color: AppColors.protoHeading,
                                ),
                              ),
                            ),
                            const SizedBox(width: 6),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 7,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: tokens.borderAndBadgeColor,
                                borderRadius: BorderRadius.circular(7),
                              ),
                              child: Text(
                                rankBadgeText,
                                style: TextStyle(
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w800,
                                  color: tokens.accentTextColor,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 3),
                        Text(
                          '${_fmtDate(service.enlistDate)} ~ ${_fmtDate(effectiveDischarge)} ($dischargeDday)',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                            color: Color(0xFF6B7280),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const Icon(
                    Icons.chevron_right_rounded,
                    size: 17,
                    color: Color(0xFF9CA3AF),
                  ),
                ],
              ),

              const SizedBox(height: 9),

              // 실시간 정밀 복무율 수치 (소수점 6자리 — 좁은 폭·1.3x 배율 줄바꿈 대응)
              SizedBox(
                width: double.infinity,
                child: Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: AppSpacing.sm,
                  runSpacing: AppSpacing.xs,
                  children: [
                    Text(
                      '실시간 복무율',
                      style: AppTypography.label.copyWith(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        color: const Color(0xFF4B5563),
                      ),
                    ),
                    Text(
                      '$exactPercentStr%',
                      key: const Key('military_live_percent_text'),
                      style: AppTypography.cardTitle.copyWith(
                        fontSize: 15,
                        fontWeight: FontWeight.w900,
                        color: tokens.accentTextColor,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 5),

              // 전역 테마 연동 진행률 바 (30% 트랙 + 10% 포인트 채움)
              ClipRRect(
                borderRadius: BorderRadius.circular(999),
                child: Container(
                  height: 8,
                  width: double.infinity,
                  color: tokens.progressTrackColor,
                  alignment: Alignment.centerLeft,
                  child: FractionallySizedBox(
                    widthFactor: exactProgress.clamp(0.0, 1.0),
                    child: Container(
                      decoration: BoxDecoration(
                        color: tokens.accentColor,
                        borderRadius: BorderRadius.circular(999),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSixMetricsGrid({
    required CategoryThemeTokens tokens,
    required int totalDays,
    required int servedDays,
    required int remainingDays,
    required String nextRankDdayStr,
    required int remainingWorkdays,
    required String nextLeaveDday,
  }) {
    final metrics = [
      (label: '전체 복무일', value: '$totalDays일', accent: const Color(0xFF4B5563)),
      (label: '현재 복무일', value: '$servedDays일째', accent: tokens.accentTextColor),
      (label: '남은 복무일', value: '$remainingDays일', accent: tokens.accentTextColor),
      (label: '계급 진급일', value: nextRankDdayStr, accent: tokens.accentTextColor),
      (label: '남은 일과일', value: '$remainingWorkdays일', accent: tokens.mutedTextColor),
      (label: '다음 휴가일', value: nextLeaveDday, accent: tokens.accentTextColor),
    ];

    final textScale = MediaQuery.textScalerOf(context).scale(1.0);
    final tileHeight = (58.0 * textScale).clamp(58.0, 76.0);

    return GridView.builder(
      key: const Key('military_metrics_section'),
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: metrics.length,
      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 3,
        crossAxisSpacing: AppSpacing.xs + 2,
        mainAxisSpacing: AppSpacing.xs + 2,
        mainAxisExtent: tileHeight,
      ),
      itemBuilder: (context, index) {
        final m = metrics[index];
        return Container(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.sm,
            vertical: AppSpacing.xs + 2,
          ),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(14),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.03),
                blurRadius: 6,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                m.label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTypography.micro.copyWith(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w600,
                  color: const Color(0xFF6B7280),
                ),
              ),
              const SizedBox(height: 2),
              Flexible(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    m.value,
                    style: AppTypography.cardTitle.copyWith(
                      fontSize: 14.5,
                      fontWeight: FontWeight.w900,
                      color: m.accent,
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildPromotionTimelineCard({
    required BuildContext context,
    required CategoryThemeTokens tokens,
    required MilitaryService service,
    required HobongInfo hobongInfo,
    required RankPromotionProgress rankProgress,
  }) {
    final hobongPercent = (hobongInfo.progress * 100).toStringAsFixed(2);
    final rankPercent = (rankProgress.progress * 100).toStringAsFixed(2);
    final hobongDdayLabel =
        hobongInfo.dDay == 0 ? 'D-Day' : 'D-${hobongInfo.dDay}';
    final rankDdayLabel =
        rankProgress.dDay == 0 ? 'D-Day' : 'D-${rankProgress.dDay}';
    final rankTitle = rankProgress.nextRank != null
        ? '${rankProgress.currentRank.labelKo} → ${rankProgress.nextRank!.labelKo} 진급 $rankDdayLabel'
        : '병장 만기 전역 $rankDdayLabel';

    return Container(
      key: const Key('military_timeline_section'),
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(13, 11, 13, 11),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.03),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: double.infinity,
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: AppSpacing.sm,
              runSpacing: AppSpacing.xs,
              children: [
                Text(
                  '계급 · 호봉 승급 타임라인',
                  style: AppTypography.body.copyWith(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w800,
                    color: AppColors.protoHeading,
                  ),
                ),
                Text(
                  '탭하여 날짜 수정',
                  style: AppTypography.micro.copyWith(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w600,
                    color: const Color(0xFF9CA3AF),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),

          // 1) 호봉 승급 바 (탭 -> 인라인 날짜 피커로 수정)
          _buildTimelineBarRow(
            rowKey: const Key('military_hobong_bar'),
            title: '${hobongInfo.nextHobong}호봉 승급 $hobongDdayLabel',
            percentText: '$hobongPercent%',
            dateText: _fmtDate(hobongInfo.nextHobongDate),
            progress: hobongInfo.progress,
            trackColor: tokens.progressTrackColor,
            fillColor: tokens.accentColor.withValues(alpha: 0.72),
            isCustomized: service.customNextHobongDate != null,
            onTap: () => _editHobongDate(context, hobongInfo),
            onReset: service.customNextHobongDate != null
                ? () {
                    final catId = widget.categoryId;
                    if (catId != null && catId.isNotEmpty) {
                      ref
                          .read(militaryServiceByCategoryProvider(catId).notifier)
                          .setCustomNextHobongDate(null);
                    } else {
                      ref
                          .read(militaryServiceProvider.notifier)
                          .setCustomNextHobongDate(null);
                    }
                  }
                : null,
          ),
          const SizedBox(height: 8),

          // 2) 계급 진급 바 (탭 -> 인라인 날짜 피커로 수정)
          _buildTimelineBarRow(
            rowKey: const Key('military_rank_bar'),
            title: rankTitle,
            percentText: '$rankPercent%',
            dateText: _fmtDate(rankProgress.targetDate),
            progress: rankProgress.progress,
            trackColor: tokens.progressTrackColor,
            fillColor: tokens.accentColor,
            isCustomized: service.customNextRankDate != null,
            onTap: () => _editRankDate(context, rankProgress),
            onReset: service.customNextRankDate != null
                ? () {
                    final catId = widget.categoryId;
                    if (catId != null && catId.isNotEmpty) {
                      ref
                          .read(militaryServiceByCategoryProvider(catId).notifier)
                          .setCustomNextRankDate(null);
                    } else {
                      ref
                          .read(militaryServiceProvider.notifier)
                          .setCustomNextRankDate(null);
                    }
                  }
                : null,
          ),
        ],
      ),
    );
  }

  Widget _buildTimelineBarRow({
    required Key rowKey,
    required String title,
    required String percentText,
    required String dateText,
    required double progress,
    required Color trackColor,
    required Color fillColor,
    required bool isCustomized,
    required VoidCallback onTap,
    VoidCallback? onReset,
  }) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        key: rowKey,
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 2),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      '$title · $percentText',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: AppColors.protoHeading,
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    dateText,
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: Color(0xFF6B7280),
                    ),
                  ),
                  const SizedBox(width: 3),
                  const Icon(
                    Icons.edit_calendar_rounded,
                    size: 12,
                    color: Color(0xFF9CA3AF),
                  ),
                  if (isCustomized && onReset != null) ...[
                    const SizedBox(width: 4),
                    GestureDetector(
                      onTap: onReset,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 5,
                          vertical: 1.5,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF3F4F6),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: const Text(
                          '복원',
                          style: TextStyle(
                            fontSize: 9.5,
                            fontWeight: FontWeight.w700,
                            color: Color(0xFF6B7280),
                          ),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 5),
              ClipRRect(
                borderRadius: BorderRadius.circular(999),
                child: LinearProgressIndicator(
                  value: progress.clamp(0.0, 1.0),
                  minHeight: 6.5,
                  backgroundColor: trackColor,
                  valueColor: AlwaysStoppedAnimation<Color>(fillColor),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildMilitaryDdayListSection({
    required BuildContext context,
    required CategoryThemeTokens tokens,
    required List<PlanItem> items,
    required DateTime today,
  }) {
    return Container(
      key: const Key('military_dday_list_section'),
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(13, 12, 13, 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.03),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: double.infinity,
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: AppSpacing.sm,
              runSpacing: AppSpacing.xs,
              children: [
                Text(
                  'D-Day 리스트',
                  style: AppTypography.body.copyWith(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w800,
                    color: AppColors.protoHeading,
                  ),
                ),
                ElevatedButton.icon(
                  key: const Key('military_add_dday_inline_button'),
                  onPressed: () => showAddEventBottomSheet(
                    context,
                    categoryKey: 'military',
                    categoryInstanceId: widget.categoryId,
                  ),
                  icon: const Icon(Icons.add_rounded, size: 14),
                  label: Text(
                    'D-Day 추가',
                    style: AppTypography.label.copyWith(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w800,
                      color: tokens.accentTextColor,
                    ),
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: tokens.borderAndBadgeColor,
                    foregroundColor: tokens.accentTextColor,
                    elevation: 0,
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.sm + 1,
                      vertical: AppSpacing.xs + 1,
                    ),
                    minimumSize: Size.zero,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(9),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          if (items.isEmpty)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(vertical: 12),
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: const Color(0xFFF8F9FA),
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Text(
                '등록된 군대 D-Day 일정이 없습니다. (수료식 · 면회 등)',
                style: TextStyle(fontSize: 11.5, color: Color(0xFF9CA3AF)),
              ),
            )
          else
            for (final item in items) ...[
              _buildMilitaryDdayTile(context, tokens, item, today),
              const SizedBox(height: 6),
            ],
        ],
      ),
    );
  }

  Widget _buildMilitaryDdayTile(
    BuildContext context,
    CategoryThemeTokens tokens,
    PlanItem item,
    DateTime today,
  ) {
    final target = DateTime(item.date.year, item.date.month, item.date.day);
    final diff = target.difference(today).inDays;
    final dDayText = diff == 0
        ? 'D-Day'
        : (diff > 0 ? 'D-$diff' : 'D+${diff.abs()}');
    final isPast = diff < 0;

    return InkWell(
      onTap: () => showAddEventBottomSheet(
        context,
        categoryKey: 'military',
        categoryInstanceId: widget.categoryId,
        existingItem: item,
      ),
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
        decoration: BoxDecoration(
          color: const Color(0xFFF8F9FA),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    item.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w800,
                      color: AppColors.protoHeading,
                    ),
                  ),
                  const SizedBox(height: 1),
                  Text(
                    _fmtDate(item.date),
                    style: const TextStyle(
                      fontSize: 11,
                      color: Color(0xFF6B7280),
                    ),
                  ),
                ],
              ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3.5),
              decoration: BoxDecoration(
                color: isPast
                    ? const Color(0xFFF1F5F9)
                    : tokens.borderAndBadgeColor,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                dDayText,
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                  color: isPast
                      ? const Color(0xFF94A3B8)
                      : tokens.accentTextColor,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildLeaveManagementSection({
    required BuildContext context,
    required CategoryThemeTokens tokens,
    required MilitaryService service,
    required List<MilitaryLeaveRecord> leaves,
    required DateTime today,
  }) {
    return Container(
      key: const Key('military_leaves_section'),
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(13, 12, 13, 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.03),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Expanded(
                child: Text(
                  '휴가 · 외박 · 외출 관리',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                    color: AppColors.protoHeading,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              ElevatedButton.icon(
                key: const Key('military_add_leave_button'),
                onPressed: () => showMilitaryLeaveModal(
                  context,
                  ref,
                  categoryId: widget.categoryId,
                ),
                icon: const Icon(Icons.add_rounded, size: 15),
                label: const Text(
                  '출타 등록',
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800),
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: tokens.borderAndBadgeColor,
                  foregroundColor: tokens.accentTextColor,
                  elevation: 0,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),

          // 휴가 통계 요약 박스 (각 항목 탭하여 즉시 수정 가능)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.sm,
              AppSpacing.xs + 2,
              AppSpacing.sm,
              AppSpacing.xs + 4,
            ),
            decoration: BoxDecoration(
              color: tokens.cardTintColor,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: tokens.borderColor),
            ),
            child: Column(
              children: [
                Align(
                  alignment: Alignment.centerRight,
                  child: Padding(
                    padding: const EdgeInsets.only(right: 4, bottom: 2),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.edit_outlined,
                          size: 10.5,
                          color: tokens.accentTextColor.withValues(alpha: 0.72),
                        ),
                        const SizedBox(width: 2),
                        Text(
                          '탭하여 수정',
                          style: AppTypography.micro.copyWith(
                            fontSize: 9.5,
                            fontWeight: FontWeight.w600,
                            color: tokens.accentTextColor.withValues(alpha: 0.72),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                Row(
                  children: [
                    Expanded(
                      child: _buildLeaveStatChip(
                        key: const Key('military_stat_regular_vacation'),
                        tokens: tokens,
                        label: '남은 정기휴가',
                        value: '${service.remainingVacationDays}일',
                        onTap: () => showMilitaryRegularVacationEditSheet(
                          context,
                          ref,
                          categoryId: widget.categoryId,
                        ),
                      ),
                    ),
                    Container(
                      width: 1,
                      height: 24,
                      color: tokens.borderColor,
                    ),
                    Expanded(
                      child: _buildLeaveStatChip(
                        key: const Key('military_stat_reward_vacation'),
                        tokens: tokens,
                        label: '남은 포상휴가',
                        value: '${service.remainingRewardVacationDays}일',
                        onTap: () => showMilitaryRewardVacationEditSheet(
                          context,
                          ref,
                          categoryId: widget.categoryId,
                        ),
                      ),
                    ),
                    Container(
                      width: 1,
                      height: 24,
                      color: tokens.borderColor,
                    ),
                    Expanded(
                      child: _buildLeaveStatChip(
                        key: const Key('military_stat_overnight_outing'),
                        tokens: tokens,
                        label: '외박/외출',
                        value: '${service.overnightAndOutingCount}회',
                        onTap: () => showMilitaryOvernightEditSheet(
                          context,
                          ref,
                          categoryId: widget.categoryId,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),

          const SizedBox(height: 10),

          if (leaves.isEmpty)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(vertical: 14),
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: const Color(0xFFF8F9FA),
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Text(
                '등록된 휴가·외박·외출 일정이 없습니다.',
                style: TextStyle(fontSize: 12, color: Color(0xFF9CA3AF)),
              ),
            )
          else
            for (final leave in leaves) ...[
              _buildLeaveItemTile(context, tokens, leave, today),
              const SizedBox(height: 6),
            ],
        ],
      ),
    );
  }

  Widget _buildLeaveStatChip({
    required Key key,
    required CategoryThemeTokens tokens,
    required String label,
    required String value,
    required VoidCallback onTap,
  }) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        key: key,
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        splashColor: tokens.borderAndBadgeColor.withValues(alpha: 0.6),
        highlightColor: tokens.borderAndBadgeColor.withValues(alpha: 0.35),
        child: ConstrainedBox(
          constraints: const BoxConstraints(
            minHeight: AppSpacing.minTouchTarget,
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.xs,
              vertical: AppSpacing.xs,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w600,
                    color: Color(0xFF6B7280),
                  ),
                ),
                const SizedBox(height: 2),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      value,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                        color: tokens.accentTextColor,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildLeaveItemTile(
    BuildContext context,
    CategoryThemeTokens tokens,
    MilitaryLeaveRecord leave,
    DateTime today,
  ) {
    final s = DateTime(
      leave.startDate.year,
      leave.startDate.month,
      leave.startDate.day,
    );
    final diff = s.difference(today).inDays;
    final dDayText = diff == 0
        ? 'D-Day'
        : (diff > 0 ? 'D-$diff' : 'D+${diff.abs()}');
    final isPast = diff < 0;
    final dateRangeText = leave.isSingleDay
        ? _fmtDate(leave.startDate)
        : '${_fmtDate(leave.startDate)} ~ ${_fmtDate(leave.endDate)}';

    return InkWell(
      onTap: () => showMilitaryLeaveModal(
        context,
        ref,
        existing: leave,
        categoryId: widget.categoryId,
      ),
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
        decoration: BoxDecoration(
          color: const Color(0xFFF8F9FA),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(
          children: [
            Text(leave.type.emoji, style: const TextStyle(fontSize: 16)),
            const SizedBox(width: 9),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    leave.summaryLabel,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w800,
                      color: AppColors.protoHeading,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    dateRangeText,
                    style: const TextStyle(
                      fontSize: 11,
                      color: Color(0xFF6B7280),
                    ),
                  ),
                ],
              ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
              decoration: BoxDecoration(
                color: isPast
                    ? const Color(0xFFF1F5F9)
                    : tokens.borderAndBadgeColor,
                borderRadius: BorderRadius.circular(9),
              ),
              child: Text(
                dDayText,
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w800,
                  color: isPast
                      ? const Color(0xFF94A3B8)
                      : tokens.accentTextColor,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// 군 복무 정보(닉네임·군종·입대일·전역일·단축일수) 컴팩트 화이트 수정 바텀시트
Future<void> showMilitaryProfileEditSheet(
  BuildContext context,
  WidgetRef ref, {
  String? categoryId,
}) {
  return showAppModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) => _MilitaryProfileEditSheet(categoryId: categoryId),
  );
}

class _MilitaryProfileEditSheet extends ConsumerStatefulWidget {
  const _MilitaryProfileEditSheet({this.categoryId});

  final String? categoryId;

  @override
  ConsumerState<_MilitaryProfileEditSheet> createState() =>
      _MilitaryProfileEditSheetState();
}

class _MilitaryProfileEditSheetState
    extends ConsumerState<_MilitaryProfileEditSheet> {
  late final TextEditingController _nameCtrl;
  late final TextEditingController _shortenedCtrl;
  late final FocusNode _nameFocusNode;
  late final FocusNode _shortenedFocusNode;
  late MilitaryBranch _branch;
  late DateTime _enlistDate;
  late DateTime _dischargeDate;

  @override
  void initState() {
    super.initState();
    final catId = widget.categoryId;
    final current = catId != null && catId.isNotEmpty
        ? ref.read(militaryServiceByCategoryProvider(catId))
        : ref.read(militaryServiceProvider);
    _nameCtrl = TextEditingController(text: current.soldierName);
    _shortenedCtrl = TextEditingController(
      text: current.shortenedDays > 0 ? '${current.shortenedDays}' : '',
    );
    _nameFocusNode = FocusNode();
    _shortenedFocusNode = FocusNode();
    _branch = current.branch;
    _enlistDate = current.enlistDate;
    _dischargeDate = current.dischargeDate;
  }

  void _unfocusAll() {
    if (_nameFocusNode.hasFocus) {
      _nameFocusNode.unfocus();
    }
    if (_shortenedFocusNode.hasFocus) {
      _shortenedFocusNode.unfocus();
    }
  }

  @override
  void deactivate() {
    _unfocusAll();
    super.deactivate();
  }

  @override
  void dispose() {
    _nameFocusNode.dispose();
    _shortenedFocusNode.dispose();
    _nameCtrl.dispose();
    _shortenedCtrl.dispose();
    super.dispose();
  }

  String _fmt(DateTime d) =>
      '${d.year}.${d.month.toString().padLeft(2, '0')}.${d.day.toString().padLeft(2, '0')}';

  Future<void> _pickEnlistDate() async {
    _unfocusAll();
    final picked = await showHaruDatePicker(
      context,
      initialDate: _enlistDate,
      firstDate: DateTime(2015),
      lastDate: DateTime(2035),
      title: '입대일 선택',
    );
    if (!mounted || picked == null) return;
    setState(() {
      _enlistDate = picked;
      _dischargeDate = defaultDischargeDate(picked, _branch);
    });
  }

  Future<void> _pickDischargeDate() async {
    _unfocusAll();
    final picked = await showHaruDatePicker(
      context,
      initialDate: _dischargeDate,
      firstDate: _enlistDate,
      lastDate: DateTime(2040),
      title: '전역일 선택',
    );
    if (!mounted || picked == null) return;
    setState(() => _dischargeDate = picked);
  }

  void _handleSave() {
    if (!mounted) return;
    final trimmedName = _nameCtrl.text.trim();
    final shortened = int.tryParse(_shortenedCtrl.text.trim()) ?? 0;
    _unfocusAll();
    final catId = widget.categoryId;
    if (catId != null && catId.isNotEmpty) {
      ref.read(militaryServiceByCategoryProvider(catId).notifier).setService(
            enlistDate: _enlistDate,
            dischargeDate: _dischargeDate,
            branch: _branch,
            soldierName: trimmedName.isEmpty ? '우리 군인' : trimmedName,
            shortenedDays: shortened.clamp(0, 365),
          );
    } else {
      ref.read(militaryServiceProvider.notifier).setService(
            enlistDate: _enlistDate,
            dischargeDate: _dischargeDate,
            branch: _branch,
            soldierName: trimmedName.isEmpty ? '우리 군인' : trimmedName,
            shortenedDays: shortened.clamp(0, 365),
          );
    }
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final catId = widget.categoryId;
    final tokens = catId != null && catId.isNotEmpty
        ? ref.watch(
            categoryThemeTokensByIdProvider((
              categoryId: catId,
              categoryKey: 'military',
            )),
          )
        : ref.watch(categoryThemeTokensByKeyProvider('military'));
    return PopScope(
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) {
          _unfocusAll();
        }
      },
      child: Padding(
        padding:
            EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
        child: Container(
          decoration: const BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
          ),
          padding: const EdgeInsets.fromLTRB(18, 12, 18, 18),
          child: SafeArea(
            top: false,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Center(
                    child: Container(
                      width: 36,
                      height: 4,
                      decoration: BoxDecoration(
                        color: const Color(0xFFE5E7EB),
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    '복무 정보 설정',
                    style: TextStyle(
                      fontSize: 16.5,
                      fontWeight: FontWeight.w800,
                      color: AppColors.protoHeading,
                    ),
                  ),
                  const SizedBox(height: 14),

                  // 닉네임
                  const Text('군인 닉네임',
                      style:
                          TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
                  const SizedBox(height: 6),
                  TextField(
                    controller: _nameCtrl,
                    focusNode: _nameFocusNode,
                    decoration: InputDecoration(
                      hintText: '예: 용이, 우리 군인',
                      filled: true,
                      fillColor: const Color(0xFFF8F9FA),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide.none,
                      ),
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 10,
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),

                  // 군종 선택 (육군 18 / 해병 18 / 해군 20 / 공군 21 / 사회복무요원 21)
                  const Text('군종 선택',
                      style:
                          TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final b in MilitaryBranch.values)
                        ChoiceChip(
                          label: Text(
                            '${b.labelKo} (${totalServiceMonths[b]}개월)',
                          ),
                          selected: _branch == b,
                          showCheckmark: false,
                          backgroundColor: const Color(0xFFF8F9FA),
                          selectedColor: tokens.borderAndBadgeColor,
                          side: BorderSide(
                            color: _branch == b
                                ? tokens.accentColor
                                : Colors.transparent,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                          labelStyle: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: _branch == b
                                ? tokens.accentTextColor
                                : const Color(0xFF4B5563),
                          ),
                          onSelected: (_) {
                            if (!mounted) return;
                            setState(() {
                              _branch = b;
                              _dischargeDate =
                                  defaultDischargeDate(_enlistDate, b);
                            });
                          },
                        ),
                    ],
                  ),
                  const SizedBox(height: 12),

                  // 입대일 / 전역일
                  Row(
                    children: [
                      Expanded(
                        child: InkWell(
                          onTap: _pickEnlistDate,
                          borderRadius: BorderRadius.circular(12),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 10,
                            ),
                            decoration: BoxDecoration(
                              color: const Color(0xFFF8F9FA),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text('입대일',
                                    style: TextStyle(
                                        fontSize: 10.5,
                                        color: Color(0xFF9CA3AF))),
                                const SizedBox(height: 2),
                                Text(
                                  _fmt(_enlistDate),
                                  style: const TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: InkWell(
                          onTap: _pickDischargeDate,
                          borderRadius: BorderRadius.circular(12),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 10,
                            ),
                            decoration: BoxDecoration(
                              color: const Color(0xFFF8F9FA),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text('전역일',
                                    style: TextStyle(
                                        fontSize: 10.5,
                                        color: Color(0xFF9CA3AF))),
                                const SizedBox(height: 2),
                                Text(
                                  _fmt(_dischargeDate),
                                  style: const TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),

                  // 단축일수
                  const Text('단축일수 (선택, 일 단위)',
                      style:
                          TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
                  const SizedBox(height: 6),
                  TextField(
                    controller: _shortenedCtrl,
                    focusNode: _shortenedFocusNode,
                    keyboardType: TextInputType.number,
                    decoration: InputDecoration(
                      hintText: '예: 0',
                      suffixText: '일',
                      filled: true,
                      fillColor: const Color(0xFFF8F9FA),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide.none,
                      ),
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 10,
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),

                  ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: tokens.accentColor,
                      foregroundColor: tokens.onAccentColor,
                      elevation: 0,
                      minimumSize: const Size(double.infinity, 46),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    onPressed: _handleSave,
                    child: const Text(
                      '저장 완료',
                      style:
                          TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// 휴가 · 외박 · 외출 · 직접입력 등록/수정 바텀시트
Future<void> showMilitaryLeaveModal(
  BuildContext context,
  WidgetRef ref, {
  MilitaryLeaveRecord? existing,
  String? categoryId,
}) {
  return showAppModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) => _MilitaryLeaveModalSheet(
      existing: existing,
      categoryId: categoryId,
    ),
  );
}

class _MilitaryLeaveModalSheet extends ConsumerStatefulWidget {
  const _MilitaryLeaveModalSheet({this.existing, this.categoryId});

  final MilitaryLeaveRecord? existing;
  final String? categoryId;

  @override
  ConsumerState<_MilitaryLeaveModalSheet> createState() =>
      _MilitaryLeaveModalSheetState();
}

class _MilitaryLeaveModalSheetState
    extends ConsumerState<_MilitaryLeaveModalSheet> {
  late MilitaryLeaveType _selectedType;
  late final TextEditingController _titleCtrl;
  late final FocusNode _titleFocusNode;
  late DateTime _startDate;
  late DateTime _endDate;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final existing = widget.existing;
    _selectedType = existing?.type ?? MilitaryLeaveType.regular;
    _titleCtrl = TextEditingController(
      text: existing?.title ?? _selectedType.labelKo,
    );
    _titleFocusNode = FocusNode();
    _startDate = existing?.startDate ?? today;
    _endDate = existing?.endDate ?? today;
  }

  void _unfocusAll() {
    if (_titleFocusNode.hasFocus) {
      _titleFocusNode.unfocus();
    }
  }

  @override
  void deactivate() {
    _unfocusAll();
    super.deactivate();
  }

  @override
  void dispose() {
    _titleFocusNode.dispose();
    _titleCtrl.dispose();
    super.dispose();
  }

  String _fmt(DateTime d) =>
      '${d.year}.${d.month.toString().padLeft(2, '0')}.${d.day.toString().padLeft(2, '0')}';

  Future<void> _pickStartDate() async {
    _unfocusAll();
    final picked = await showHaruDatePicker(
      context,
      initialDate: _startDate,
      firstDate: DateTime(2015),
      lastDate: DateTime(2040),
      title: '시작일 선택',
    );
    if (!mounted || picked == null) return;
    setState(() {
      _startDate = picked;
      if (_selectedType == MilitaryLeaveType.outing ||
          _endDate.isBefore(picked)) {
        _endDate = picked;
      }
    });
  }

  Future<void> _pickEndDate() async {
    _unfocusAll();
    final picked = await showHaruDatePicker(
      context,
      initialDate: _endDate,
      firstDate: _startDate,
      lastDate: DateTime(2040),
      title: '종료일 선택',
    );
    if (!mounted || picked == null) return;
    setState(() => _endDate = picked);
  }

  void _handleSubmit() {
    if (!mounted) return;
    final trimmed = _titleCtrl.text.trim();
    final title = trimmed.isEmpty ? _selectedType.labelKo : trimmed;
    final existing = widget.existing;
    final record = MilitaryLeaveRecord(
      id: existing?.id ?? 'lv_${DateTime.now().microsecondsSinceEpoch}',
      type: _selectedType,
      title: title,
      startDate: _startDate,
      endDate: _endDate.isBefore(_startDate) ? _startDate : _endDate,
    );
    _unfocusAll();
    final catId = widget.categoryId;
    if (catId != null && catId.isNotEmpty) {
      final scopedNotifier =
          ref.read(militaryServiceByCategoryProvider(catId).notifier);
      if (existing != null) {
        scopedNotifier.updateLeave(record);
      } else {
        scopedNotifier.addLeave(record);
      }
    } else {
      final notifier = ref.read(militaryServiceProvider.notifier);
      if (existing != null) {
        notifier.updateLeave(record);
      } else {
        notifier.addLeave(record);
      }
    }
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final catId = widget.categoryId;
    final tokens = catId != null && catId.isNotEmpty
        ? ref.watch(
            categoryThemeTokensByIdProvider((
              categoryId: catId,
              categoryKey: 'military',
            )),
          )
        : ref.watch(categoryThemeTokensByKeyProvider('military'));
    final existing = widget.existing;
    final days = (DateTime(_endDate.year, _endDate.month, _endDate.day)
                .difference(
                    DateTime(_startDate.year, _startDate.month, _startDate.day))
                .inDays +
            1)
        .clamp(1, 365);

    return PopScope(
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) {
          _unfocusAll();
        }
      },
      child: Padding(
        padding:
            EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
        child: Container(
          decoration: const BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
          ),
          padding: const EdgeInsets.fromLTRB(18, 12, 18, 18),
          child: SafeArea(
            top: false,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Center(
                    child: Container(
                      width: 36,
                      height: 4,
                      decoration: BoxDecoration(
                        color: const Color(0xFFE5E7EB),
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        existing != null ? '출타 일정 수정' : '출타 일정 등록',
                        style: const TextStyle(
                          fontSize: 16.5,
                          fontWeight: FontWeight.w800,
                          color: AppColors.protoHeading,
                        ),
                      ),
                      if (existing != null)
                        TextButton(
                          onPressed: () {
                            _unfocusAll();
                            final catId = widget.categoryId;
                            if (catId != null && catId.isNotEmpty) {
                              ref
                                  .read(
                                    militaryServiceByCategoryProvider(catId)
                                        .notifier,
                                  )
                                  .deleteLeave(existing.id);
                            } else {
                              ref
                                  .read(militaryServiceProvider.notifier)
                                  .deleteLeave(existing.id);
                            }
                            Navigator.of(context).pop();
                          },
                          child: Text(
                            '삭제',
                            style: TextStyle(
                              color: tokens.subTones.statusDanger.foreground,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 10),

                  // 출타 4대 분류 + 직접입력 칩
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final type in MilitaryLeaveType.values)
                        ChoiceChip(
                          label: Text(
                            type == MilitaryLeaveType.custom
                                ? '+ 직접입력'
                                : type.labelKo,
                          ),
                          selected: _selectedType == type,
                          showCheckmark: false,
                          backgroundColor: const Color(0xFFF8F9FA),
                          selectedColor: tokens.borderAndBadgeColor,
                          side: BorderSide(
                            color: _selectedType == type
                                ? tokens.accentColor
                                : Colors.transparent,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                          labelStyle: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                            color: _selectedType == type
                                ? tokens.accentTextColor
                                : const Color(0xFF4B5563),
                          ),
                          onSelected: (_) {
                            if (!mounted) return;
                            setState(() {
                              _selectedType = type;
                              if (type != MilitaryLeaveType.custom) {
                                _titleCtrl.text = type.labelKo;
                              } else {
                                _titleCtrl.clear();
                              }
                              if (type == MilitaryLeaveType.outing) {
                                _endDate = _startDate;
                              }
                            });
                          },
                        ),
                    ],
                  ),
                  const SizedBox(height: 12),

                  // 일정 제목 (직접입력 또는 커스텀 명칭)
                  TextField(
                    controller: _titleCtrl,
                    focusNode: _titleFocusNode,
                    decoration: InputDecoration(
                      hintText: '예: 신병 위로휴가, 면회',
                      filled: true,
                      fillColor: const Color(0xFFF8F9FA),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide.none,
                      ),
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 10,
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),

                  // 시작일 ~ 종료일 + 자동 계산 일수
                  Row(
                    children: [
                      Expanded(
                        child: InkWell(
                          onTap: _pickStartDate,
                          borderRadius: BorderRadius.circular(12),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 10,
                            ),
                            decoration: BoxDecoration(
                              color: const Color(0xFFF8F9FA),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text('시작일',
                                    style: TextStyle(
                                        fontSize: 10.5,
                                        color: Color(0xFF9CA3AF))),
                                const SizedBox(height: 2),
                                Text(
                                  _fmt(_startDate),
                                  style: const TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                      const Padding(
                        padding: EdgeInsets.symmetric(horizontal: 6),
                        child: Text('~',
                            style: TextStyle(fontWeight: FontWeight.bold)),
                      ),
                      Expanded(
                        child: InkWell(
                          onTap: _pickEndDate,
                          borderRadius: BorderRadius.circular(12),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 10,
                            ),
                            decoration: BoxDecoration(
                              color: const Color(0xFFF8F9FA),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text('종료일',
                                    style: TextStyle(
                                        fontSize: 10.5,
                                        color: Color(0xFF9CA3AF))),
                                const SizedBox(height: 2),
                                Text(
                                  _fmt(_endDate),
                                  style: const TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: tokens.cardTintColor,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: tokens.borderColor),
                    ),
                    child: Text(
                      days == 1
                          ? '당일 일정 · 1일 사용 (칩 캘린더 자동 연동)'
                          : '${days - 1}박 $days일 · 총 $days일 사용 (칩 캘린더 연속 바 자동 연동)',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: tokens.accentTextColor,
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),

                  ElevatedButton(
                    key: const Key('military_leave_submit_button'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: tokens.accentColor,
                      foregroundColor: tokens.onAccentColor,
                      elevation: 0,
                      minimumSize: const Size(double.infinity, 46),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    onPressed: _handleSubmit,
                    child: Text(
                      existing != null ? '수정 완료' : '등록 완료',
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// 곰신-군인 실시간 공유 초대 바텀시트
Future<void> showMilitaryGomshinShareModal(
  BuildContext context,
  WidgetRef ref, {
  String? categoryId,
}) {
  return showAppModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) => _MilitaryGomshinShareModalSheet(categoryId: categoryId),
  );
}

class _MilitaryGomshinShareModalSheet extends ConsumerStatefulWidget {
  const _MilitaryGomshinShareModalSheet({this.categoryId});

  final String? categoryId;

  @override
  ConsumerState<_MilitaryGomshinShareModalSheet> createState() =>
      _MilitaryGomshinShareModalSheetState();
}

class _MilitaryGomshinShareModalSheetState
    extends ConsumerState<_MilitaryGomshinShareModalSheet> {
  late final String _myCode;
  late final TextEditingController _codeCtrl;
  late final FocusNode _codeFocusNode;

  bool get _hasCategoryId =>
      widget.categoryId != null && widget.categoryId!.isNotEmpty;

  @override
  void initState() {
    super.initState();
    _myCode = _hasCategoryId
        ? ref
            .read(militaryServiceByCategoryProvider(widget.categoryId!).notifier)
            .ensureShareCode()
        : ref.read(militaryServiceProvider.notifier).ensureShareCode();
    _codeCtrl = TextEditingController();
    _codeFocusNode = FocusNode();
  }

  void _unfocusAll() {
    if (_codeFocusNode.hasFocus) {
      _codeFocusNode.unfocus();
    }
  }

  @override
  void deactivate() {
    _unfocusAll();
    super.deactivate();
  }

  @override
  void dispose() {
    _codeFocusNode.dispose();
    _codeCtrl.dispose();
    super.dispose();
  }

  Future<void> _handleConnect() async {
    if (!mounted) return;
    final input = _codeCtrl.text.trim();
    if (input.isEmpty) return;
    _unfocusAll();
    final messenger = ScaffoldMessenger.of(context);
    if (_hasCategoryId) {
      await ref
          .read(militaryServiceByCategoryProvider(widget.categoryId!).notifier)
          .connectPartnerRoom(input);
    } else {
      await ref.read(militaryServiceProvider.notifier).connectPartnerRoom(input);
    }
    if (!mounted) return;
    Navigator.of(context).pop();
    messenger.showSnackBar(
      const SnackBar(
        content: Text('곰신 · 군인 실시간 동기화가 연결되었습니다.'),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  Future<void> _handleInviteFromFriends() async {
    if (!mounted) return;
    _unfocusAll();
    final picked = await showInlineFriendInviteSheet(
      context,
      title: '군대 카테고리 연동 요청',
      subtitle: '먼저 친구로 수락된 내 친구 목록에서만 연동 요청을 보낼 수 있어요.',
      allowMultiSelect: false,
      friendsOnly: true,
      singleActionLabel: '요청',
    );
    if (picked == null || picked.isEmpty || !mounted) return;
    final partner = picked.first;
    final messenger = ScaffoldMessenger.of(context);
    final res = await ref
        .read(friendSystemProvider.notifier)
        .sendCategoryShareRequest(
          categoryKey: 'military',
          categoryId: widget.categoryId,
          categoryName: '군대',
          target: partner,
        );
    if (!mounted) return;
    messenger.showSnackBar(
      SnackBar(
        content: Text(
          res.ok
              ? '${partner.nickname}님에게 군대 연동 요청을 보냈어요. 수락하면 연동됩니다.'
              : (res.error ?? '연동 요청을 보내지 못했어요.'),
        ),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final service = _hasCategoryId
        ? ref.watch(militaryServiceByCategoryProvider(widget.categoryId!))
        : ref.watch(militaryServiceProvider);
    final allowLegacy = !_hasCategoryId ||
        ref.watch(
          isPrimaryLegacyCategoryProvider((
            categoryId: widget.categoryId!,
            categoryKey: 'military',
          )),
        );
    final linkedPartner = ref.watch(
      friendSystemProvider.select(
        (s) => s.partnerForCategory(
          categoryId: widget.categoryId,
          categoryKey: 'military',
          allowLegacyKeyFallback: allowLegacy,
        ),
      ),
    );
    final pendingReq = ref.watch(
      friendSystemProvider.select(
        (s) => s.pendingOutgoingCategoryRequest(
          categoryId: widget.categoryId,
          categoryKey: 'military',
          allowLegacyKeyFallback: allowLegacy,
        ),
      ),
    );
    final connectedDisplay =
        linkedPartner?.partner.fullHandle ?? service.connectedPartnerCode;
    final isConnected =
        connectedDisplay != null && connectedDisplay.isNotEmpty;

    return PopScope(
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) {
          _unfocusAll();
        }
      },
      child: Padding(
        padding:
            EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
        child: Container(
          decoration: const BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
          ),
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
          child: SafeArea(
            top: false,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: Container(
                    width: 36,
                    height: 4,
                    decoration: BoxDecoration(
                      color: const Color(0xFFE5E7EB),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                const Text(
                  '곰신 · 군인 실시간 공유',
                  style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                    color: AppColors.protoHeading,
                  ),
                ),
                const SizedBox(height: 4),
                const Text(
                  '초대 코드를 연결하면 복무율, 진급일, 휴가 일정이 양방향으로 실시간 동기화됩니다.',
                  style: TextStyle(fontSize: 12, color: Color(0xFF6B7280)),
                ),
                const SizedBox(height: 14),

                // 내 친구에서 바로 검색 · 추가 후 초대 (단일 선택)
                Builder(
                  builder: (_) {
                    final tokens = ref.watch(
                      categoryThemeTokensByIdProvider((
                        categoryId: widget.categoryId,
                        categoryKey: 'military',
                      )),
                    );
                    return Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (!isConnected && pendingReq != null) ...[
                          Container(
                            key: Key('military_pending_share_${pendingReq.id}'),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 9,
                            ),
                            decoration: BoxDecoration(
                              color: const Color(0xFFF3F4F6),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Row(
                              children: [
                                const Icon(
                                  Icons.hourglass_top_rounded,
                                  size: 16,
                                  color: Color(0xFF9CA3AF),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    pendingReq.outgoingPendingLabel,
                                    style: const TextStyle(
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w700,
                                      color: Color(0xFF9CA3AF),
                                    ),
                                  ),
                                ),
                                TextButton(
                                  key: Key('military_cancel_pending_${pendingReq.id}'),
                                  onPressed: () async {
                                    await ref
                                        .read(friendSystemProvider.notifier)
                                        .cancelCategoryShareRequest(pendingReq.id);
                                  },
                                  style: TextButton.styleFrom(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                      vertical: 4,
                                    ),
                                    minimumSize: Size.zero,
                                    tapTargetSize:
                                        MaterialTapTargetSize.shrinkWrap,
                                  ),
                                  child: const Text(
                                    '취소',
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w700,
                                      color: Color(0xFF6B7280),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 10),
                        ],
                        SizedBox(
                          width: double.infinity,
                          child: ElevatedButton.icon(
                            key: const Key('military_inline_friend_invite_btn'),
                            onPressed: _handleInviteFromFriends,
                            icon: const Icon(Icons.person_search_rounded, size: 18),
                            label: Text(
                              isConnected
                                  ? '다른 친구로 파트너 변경하기'
                                  : '내 친구에게 연동 요청하기',
                              style: const TextStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: tokens.accentColor,
                              foregroundColor: tokens.onAccentColor,
                              elevation: 0,
                              padding: const EdgeInsets.symmetric(vertical: 11),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(14),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 14),

                        // 내 난수 초대 코드 박스
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 12,
                          ),
                          decoration: BoxDecoration(
                            color: tokens.cardTintColor,
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(color: tokens.borderColor),
                          ),
                          child: Row(
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    const Text(
                                      '내 초대 코드',
                                      style: TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w600,
                                        color: Color(0xFF6B7280),
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      _myCode,
                                      key: const Key('military_my_invite_code'),
                                      style: TextStyle(
                                        fontSize: 16,
                                        fontWeight: FontWeight.w900,
                                        letterSpacing: 1.0,
                                        color: tokens.accentTextColor,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              ElevatedButton(
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: tokens.borderAndBadgeColor,
                                  foregroundColor: tokens.accentTextColor,
                                  elevation: 0,
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 12,
                                    vertical: 8,
                                  ),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                ),
                                onPressed: () {
                                  Clipboard.setData(ClipboardData(text: _myCode));
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    const SnackBar(
                                      content: Text('초대 코드가 복사되었습니다.'),
                                      behavior: SnackBarBehavior.floating,
                                    ),
                                  );
                                },
                                child: const Text(
                                  '복사',
                                  style: TextStyle(fontWeight: FontWeight.w800),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 14),

                        if (isConnected) ...[
                          Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: tokens.borderAndBadgeColor,
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Row(
                              children: [
                                Icon(
                                  Icons.sync_rounded,
                                  size: 18,
                                  color: tokens.accentTextColor,
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    '실시간 연동 중 ($connectedDisplay)',
                                    style: TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w700,
                                      color: tokens.accentTextColor,
                                    ),
                                  ),
                                ),
                                TextButton(
                                  onPressed: () {
                                    ref
                                        .read(friendSystemProvider.notifier)
                                        .disconnectCategoryPartner(
                                          'military',
                                          categoryId: widget.categoryId,
                                        );
                                    if (_hasCategoryId) {
                                      ref
                                          .read(
                                            militaryServiceByCategoryProvider(
                                              widget.categoryId!,
                                            ).notifier,
                                          )
                                          .disconnectPartnerRoom();
                                    } else {
                                      ref
                                          .read(militaryServiceProvider.notifier)
                                          .disconnectPartnerRoom();
                                    }
                                  },
                                  child: Text(
                                    '해제',
                                    style: TextStyle(
                                      color: tokens.subTones.statusDanger.foreground,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ] else ...[
                          TextField(
                            controller: _codeCtrl,
                            focusNode: _codeFocusNode,
                            textCapitalization: TextCapitalization.characters,
                            decoration: InputDecoration(
                              hintText: '상대방 초대 코드 입력 (예: MIL-XXXX-XXXX)',
                              filled: true,
                              fillColor: const Color(0xFFF8F9FA),
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(12),
                                borderSide: BorderSide.none,
                              ),
                              contentPadding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 11,
                              ),
                            ),
                          ),
                          const SizedBox(height: 10),
                          ElevatedButton(
                            key: const Key('military_connect_partner_button'),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: tokens.accentColor,
                              foregroundColor: tokens.onAccentColor,
                              elevation: 0,
                              minimumSize: const Size(double.infinity, 46),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(14),
                              ),
                            ),
                            onPressed: _handleConnect,
                            child: const Text(
                              '실시간 공유 연결하기',
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                        ],
                      ],
                    );
                  },
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// 군대 카테고리 상단 앱바 [+] 터치 시: [출타 등록] vs [일반 D-Day 등록] 선택 시트
Future<void> showMilitaryAddActionSheet(
  BuildContext context,
  WidgetRef ref, {
  String? categoryId,
}) async {
  final tokens = categoryId != null && categoryId.isNotEmpty
      ? ref.read(
          categoryThemeTokensByIdProvider((
            categoryId: categoryId,
            categoryKey: 'military',
          )),
        )
      : ref.read(categoryThemeTokensByKeyProvider('military'));
  await showAppModalBottomSheet<void>(
    context: context,
    backgroundColor: Colors.transparent,
    builder: (ctx) => Container(
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      padding: const EdgeInsets.fromLTRB(18, 12, 18, 22),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 36,
                height: 4,
                decoration: BoxDecoration(
                  color: const Color(0xFFE2E8F0),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 14),
            const Text(
              '군대 일정 추가',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w800,
                color: AppColors.protoHeading,
              ),
            ),
            const SizedBox(height: 12),
            Material(
              color: tokens.cardTintColor,
              borderRadius: BorderRadius.circular(14),
              child: InkWell(
                key: const Key('military_choice_add_leave'),
                borderRadius: BorderRadius.circular(14),
                onTap: () {
                  Navigator.pop(ctx);
                  showMilitaryLeaveModal(context, ref, categoryId: categoryId);
                },
                child: const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 14, vertical: 13),
                  child: Row(
                    children: [
                      Text('🌴', style: TextStyle(fontSize: 20)),
                      SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '출타 등록',
                              style: TextStyle(
                                fontSize: 14.5,
                                fontWeight: FontWeight.w800,
                                color: AppColors.protoHeading,
                              ),
                            ),
                            SizedBox(height: 2),
                            Text(
                              '정기휴가 · 포상휴가 · 외박 · 외출 (일수 자동 차감)',
                              style: TextStyle(
                                fontSize: 11.5,
                                color: Color(0xFF6B7280),
                              ),
                            ),
                          ],
                        ),
                      ),
                      Icon(
                        Icons.chevron_right_rounded,
                        size: 18,
                        color: Color(0xFF9CA3AF),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(height: 8),
            Material(
              color: tokens.sheetHeaderTintColor,
              borderRadius: BorderRadius.circular(14),
              child: InkWell(
                key: const Key('military_choice_add_dday'),
                borderRadius: BorderRadius.circular(14),
                onTap: () {
                  Navigator.pop(ctx);
                  showAddEventBottomSheet(
                    context,
                    categoryKey: 'military',
                    categoryInstanceId: categoryId,
                  );
                },
                child: const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 14, vertical: 13),
                  child: Row(
                    children: [
                      Text('📅', style: TextStyle(fontSize: 20)),
                      SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '일반 D-Day 등록',
                              style: TextStyle(
                                fontSize: 14.5,
                                fontWeight: FontWeight.w800,
                                color: AppColors.protoHeading,
                              ),
                            ),
                            SizedBox(height: 2),
                            Text(
                              '수료식 · 면회 · 기념일 등 자유로운 D-Day 일정',
                              style: TextStyle(
                                fontSize: 11.5,
                                color: Color(0xFF6B7280),
                              ),
                            ),
                          ],
                        ),
                      ),
                      Icon(
                        Icons.chevron_right_rounded,
                        size: 18,
                        color: Color(0xFF9CA3AF),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

/// 군대 카테고리 섹션 순서 & 숨김 관리 바텀시트 (드래그 순서 변경 + 숨김 토글)
Future<void> showMilitarySectionManagementModal(
  BuildContext context,
  WidgetRef ref, {
  String? categoryId,
}) async {
  final tokens = categoryId != null && categoryId.isNotEmpty
      ? ref.read(
          categoryThemeTokensByIdProvider((
            categoryId: categoryId,
            categoryKey: 'military',
          )),
        )
      : ref.read(categoryThemeTokensByKeyProvider('military'));
  final current = categoryId != null && categoryId.isNotEmpty
      ? ref.read(militaryServiceByCategoryProvider(categoryId))
      : ref.read(militaryServiceProvider);
  final order = List<String>.from(
    current.sectionOrder.isNotEmpty
        ? current.sectionOrder
        : kDefaultMilitarySectionOrder,
  );
  final hidden = Set<String>.from(current.hiddenSections);

  const sectionLabels = <String, ({String title, String subtitle})>{
    'metrics': (title: '복무 지표', subtitle: '전체·현재·남은 복무일 및 일과일 6대 지표'),
    'timeline': (title: '진급 타임라인', subtitle: '호봉 승급 및 계급 진급 프로그레스 바'),
    'leaves': (title: '출타 관리', subtitle: '정기휴가 · 포상휴가 · 외박 · 외출 리스트'),
    'ddayList': (title: 'D-Day 리스트', subtitle: '수료식 · 면회 등 군대 전용 D-Day 목록'),
  };

  await showAppModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (ctx) => StatefulBuilder(
      builder: (context, setModalState) => Container(
        decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
        ),
        padding: const EdgeInsets.fromLTRB(18, 10, 18, 16),
        child: SafeArea(
          top: false,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 36,
                  height: 4,
                  decoration: BoxDecoration(
                    color: const Color(0xFFE2E8F0),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 10),
              const Text(
                '군대 섹션 순서 및 숨김 관리',
                style: TextStyle(
                  fontSize: 15.5,
                  fontWeight: FontWeight.w800,
                  color: AppColors.protoHeading,
                ),
              ),
              const SizedBox(height: 3),
              const Text(
                '드래그하여 순서를 바꾸거나 스위치를 꺼서 원하는 섹션을 숨길 수 있어요.',
                style: TextStyle(fontSize: 11.5, color: Color(0xFF6B7280)),
              ),
              const SizedBox(height: 10),
              ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 248),
                child: ReorderableListView.builder(
                  shrinkWrap: true,
                  buildDefaultDragHandles: false,
                  itemCount: order.length,
                  onReorderItem: (oldIndex, newIndex) {
                    setModalState(() {
                      final moved = order.removeAt(oldIndex);
                      order.insert(newIndex, moved);
                    });
                  },
                  itemBuilder: (context, index) {
                    final key = order[index];
                    final meta = sectionLabels[key] ??
                        (title: key, subtitle: '');
                    final isVisible = !hidden.contains(key);
                    return Container(
                      key: ValueKey('mil_sec_$key'),
                      margin: const EdgeInsets.only(bottom: 6),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 11,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF8F9FA),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Row(
                        children: [
                          ReorderableDragStartListener(
                            index: index,
                            child: const Padding(
                              padding: EdgeInsets.only(right: 10),
                              child: Icon(
                                Icons.drag_handle_rounded,
                                size: 20,
                                color: Color(0xFF9CA3AF),
                              ),
                            ),
                          ),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  meta.title,
                                  style: const TextStyle(
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.w800,
                                    color: AppColors.protoHeading,
                                  ),
                                ),
                                Text(
                                  meta.subtitle,
                                  style: const TextStyle(
                                    fontSize: 11,
                                    color: Color(0xFF6B7280),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Switch.adaptive(
                            key: Key('military_section_toggle_$key'),
                            value: isVisible,
                            activeTrackColor: tokens.borderAndBadgeColor,
                            activeThumbColor: tokens.accentColor,
                            onChanged: (val) {
                              setModalState(() {
                                if (val) {
                                  hidden.remove(key);
                                } else {
                                  hidden.add(key);
                                }
                              });
                            },
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ),
              const SizedBox(height: 12),
              ElevatedButton(
                key: const Key('military_section_save_button'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: tokens.accentColor,
                  foregroundColor: tokens.onAccentColor,
                  elevation: 0,
                  minimumSize: const Size(double.infinity, 46),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                onPressed: () {
                  if (categoryId != null && categoryId.isNotEmpty) {
                    ref
                        .read(
                          militaryServiceByCategoryProvider(categoryId).notifier,
                        )
                        .updateSectionConfig(
                          order: order,
                          hidden: hidden,
                        );
                  } else {
                    ref.read(militaryServiceProvider.notifier).updateSectionConfig(
                          order: order,
                          hidden: hidden,
                        );
                  }
                  Navigator.pop(ctx);
                },
                child: const Text(
                  '적용하기',
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

/// 1) 남은 정기휴가 직접 수정 시트 (총 부여 일수 / 사용한 일수 / 남은 일수 연동 + 군대 설정 동기화)
Future<void> showMilitaryRegularVacationEditSheet(
  BuildContext context,
  WidgetRef ref, {
  String? categoryId,
}) {
  return showAppModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) => _MilitaryRegularVacationEditSheet(categoryId: categoryId),
  );
}

class _MilitaryRegularVacationEditSheet extends ConsumerStatefulWidget {
  const _MilitaryRegularVacationEditSheet({this.categoryId});

  final String? categoryId;

  @override
  ConsumerState<_MilitaryRegularVacationEditSheet> createState() =>
      _MilitaryRegularVacationEditSheetState();
}

class _MilitaryRegularVacationEditSheetState
    extends ConsumerState<_MilitaryRegularVacationEditSheet> {
  late final TextEditingController _totalCtrl;
  late final TextEditingController _usedCtrl;
  late final TextEditingController _remainingCtrl;

  @override
  void initState() {
    super.initState();
    final catId = widget.categoryId;
    final service = catId != null && catId.isNotEmpty
        ? ref.read(militaryServiceByCategoryProvider(catId))
        : ref.read(militaryServiceProvider);
    _totalCtrl = TextEditingController(text: '${service.totalVacationDays}');
    _usedCtrl = TextEditingController(text: '${service.usedRegularLeaveDays}');
    _remainingCtrl =
        TextEditingController(text: '${service.remainingVacationDays}');
  }

  @override
  void dispose() {
    _totalCtrl.dispose();
    _usedCtrl.dispose();
    _remainingCtrl.dispose();
    super.dispose();
  }

  int _parseNonNegative(TextEditingController ctrl) =>
      (int.tryParse(ctrl.text.trim()) ?? 0).clamp(0, 999);

  void _syncRemainingFromTotalAndUsed() {
    final total = _parseNonNegative(_totalCtrl);
    final used = _parseNonNegative(_usedCtrl);
    final rem = (total - used).clamp(0, 999);
    _remainingCtrl.text = '$rem';
    setState(() {});
  }

  void _setRemainingDirectly(int nextRemaining) {
    final safeRem = nextRemaining.clamp(0, 999);
    final used = _parseNonNegative(_usedCtrl);
    final nextTotal = (safeRem + used).clamp(0, 999);
    _remainingCtrl.text = '$safeRem';
    _totalCtrl.text = '$nextTotal';
    setState(() {});
  }

  void _handleSave() {
    final total = _parseNonNegative(_totalCtrl);
    final used = _parseNonNegative(_usedCtrl);
    final catId = widget.categoryId;
    if (catId != null && catId.isNotEmpty) {
      ref
          .read(militaryServiceByCategoryProvider(catId).notifier)
          .updateRegularVacation(total: total, used: used);
    } else {
      ref
          .read(militaryServiceProvider.notifier)
          .updateRegularVacation(total: total, used: used);
    }
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final catId = widget.categoryId;
    final tokens = catId != null && catId.isNotEmpty
        ? ref.watch(
            categoryThemeTokensByIdProvider((
              categoryId: catId,
              categoryKey: 'military',
            )),
          )
        : ref.watch(categoryThemeTokensByKeyProvider('military'));
    final currentRemaining = _parseNonNegative(_remainingCtrl);

    return Padding(
      padding:
          EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: Container(
        key: const Key('military_regular_vacation_edit_sheet'),
        decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
        ),
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.lg,
          AppSpacing.md,
          AppSpacing.lg,
          AppSpacing.lg,
        ),
        child: SafeArea(
          top: false,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: Container(
                    width: 36,
                    height: 4,
                    decoration: BoxDecoration(
                      color: const Color(0xFFE5E7EB),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
                Row(
                  children: [
                    const Expanded(
                      child: Text(
                        '정기휴가 일수 수정',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                          color: AppColors.protoHeading,
                        ),
                      ),
                    ),
                    IconButton(
                      onPressed: () => Navigator.of(context).pop(),
                      icon: const Icon(
                        Icons.close_rounded,
                        size: 20,
                        color: Color(0xFF9CA3AF),
                      ),
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(
                        minWidth: AppSpacing.minTouchTarget,
                        minHeight: AppSpacing.minTouchTarget,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.sm),

                // 남은 정기휴가 빠른 +/- 스텝퍼 & 직접 입력
                Container(
                  padding: const EdgeInsets.all(AppSpacing.md),
                  decoration: BoxDecoration(
                    color: tokens.cardTintColor,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: tokens.borderColor),
                  ),
                  child: Column(
                    children: [
                      Text(
                        '남은 정기휴가',
                        style: AppTypography.label.copyWith(
                          fontWeight: FontWeight.w700,
                          color: tokens.accentTextColor,
                        ),
                      ),
                      const SizedBox(height: AppSpacing.sm),
                      _MilitaryNumberStepperRow(
                        minusKey: const Key('military_regular_rem_minus_btn'),
                        plusKey: const Key('military_regular_rem_plus_btn'),
                        inputKey: const Key('military_regular_rem_input'),
                        controller: _remainingCtrl,
                        unit: '일',
                        tokens: tokens,
                        onDecrement: () =>
                            _setRemainingDirectly(currentRemaining - 1),
                        onIncrement: () =>
                            _setRemainingDirectly(currentRemaining + 1),
                        onChanged: (val) => _setRemainingDirectly(val),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: AppSpacing.md),

                // 총 부여 일수 / 사용한 일수 상세 편집 (군대 설정과 100% 동기화)
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        key: const Key('military_regular_total_input'),
                        controller: _totalCtrl,
                        keyboardType: TextInputType.number,
                        inputFormatters: [
                          FilteringTextInputFormatter.digitsOnly,
                          LengthLimitingTextInputFormatter(3),
                        ],
                        onChanged: (_) => _syncRemainingFromTotalAndUsed(),
                        decoration: InputDecoration(
                          labelText: '총 부여 일수',
                          suffixText: '일',
                          isDense: true,
                          filled: true,
                          fillColor: const Color(0xFFF8F9FA),
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: AppSpacing.md,
                            vertical: 11,
                          ),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                            borderSide: BorderSide.none,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    Expanded(
                      child: TextField(
                        key: const Key('military_regular_used_input'),
                        controller: _usedCtrl,
                        keyboardType: TextInputType.number,
                        inputFormatters: [
                          FilteringTextInputFormatter.digitsOnly,
                          LengthLimitingTextInputFormatter(3),
                        ],
                        onChanged: (_) => _syncRemainingFromTotalAndUsed(),
                        decoration: InputDecoration(
                          labelText: '사용한 일수',
                          suffixText: '일',
                          isDense: true,
                          filled: true,
                          fillColor: const Color(0xFFF8F9FA),
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: AppSpacing.md,
                            vertical: 11,
                          ),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                            borderSide: BorderSide.none,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.lg),
                ElevatedButton(
                  key: const Key('military_regular_save_btn'),
                  onPressed: _handleSave,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: tokens.accentColor,
                    foregroundColor: tokens.onAccentColor,
                    elevation: 0,
                    minimumSize: const Size(
                      double.infinity,
                      AppSpacing.minTouchTarget,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  child: const Text(
                    '저장하기',
                    style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// 2) 남은 포상휴가 직접 수정 시트 (직접 입력 + +/- 빠른 조정)
Future<void> showMilitaryRewardVacationEditSheet(
  BuildContext context,
  WidgetRef ref, {
  String? categoryId,
}) {
  return showAppModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) => _MilitaryRewardVacationEditSheet(categoryId: categoryId),
  );
}

class _MilitaryRewardVacationEditSheet extends ConsumerStatefulWidget {
  const _MilitaryRewardVacationEditSheet({this.categoryId});

  final String? categoryId;

  @override
  ConsumerState<_MilitaryRewardVacationEditSheet> createState() =>
      _MilitaryRewardVacationEditSheetState();
}

class _MilitaryRewardVacationEditSheetState
    extends ConsumerState<_MilitaryRewardVacationEditSheet> {
  late final TextEditingController _remainingCtrl;
  late int _value;

  @override
  void initState() {
    super.initState();
    final catId = widget.categoryId;
    final service = catId != null && catId.isNotEmpty
        ? ref.read(militaryServiceByCategoryProvider(catId))
        : ref.read(militaryServiceProvider);
    _value = service.remainingRewardVacationDays;
    _remainingCtrl = TextEditingController(text: '$_value');
  }

  @override
  void dispose() {
    _remainingCtrl.dispose();
    super.dispose();
  }

  void _setValue(int next) {
    final safe = next.clamp(0, 999);
    setState(() {
      _value = safe;
      _remainingCtrl.text = '$safe';
    });
  }

  void _handleSave() {
    final safe = (int.tryParse(_remainingCtrl.text.trim()) ?? _value)
        .clamp(0, 999);
    final catId = widget.categoryId;
    if (catId != null && catId.isNotEmpty) {
      ref
          .read(militaryServiceByCategoryProvider(catId).notifier)
          .updateRemainingRewardVacation(safe);
    } else {
      ref
          .read(militaryServiceProvider.notifier)
          .updateRemainingRewardVacation(safe);
    }
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final catId = widget.categoryId;
    final tokens = catId != null && catId.isNotEmpty
        ? ref.watch(
            categoryThemeTokensByIdProvider((
              categoryId: catId,
              categoryKey: 'military',
            )),
          )
        : ref.watch(categoryThemeTokensByKeyProvider('military'));

    return Padding(
      padding:
          EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: Container(
        key: const Key('military_reward_vacation_edit_sheet'),
        decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
        ),
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.lg,
          AppSpacing.md,
          AppSpacing.lg,
          AppSpacing.lg,
        ),
        child: SafeArea(
          top: false,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 36,
                  height: 4,
                  decoration: BoxDecoration(
                    color: const Color(0xFFE5E7EB),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              Row(
                children: [
                  const Expanded(
                    child: Text(
                      '남은 포상휴가 수정',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        color: AppColors.protoHeading,
                      ),
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(
                      Icons.close_rounded,
                      size: 20,
                      color: Color(0xFF9CA3AF),
                    ),
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(
                      minWidth: AppSpacing.minTouchTarget,
                      minHeight: AppSpacing.minTouchTarget,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.sm),
              Container(
                padding: const EdgeInsets.all(AppSpacing.md),
                decoration: BoxDecoration(
                  color: tokens.cardTintColor,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: tokens.borderColor),
                ),
                child: _MilitaryNumberStepperRow(
                  minusKey: const Key('military_reward_minus_btn'),
                  plusKey: const Key('military_reward_plus_btn'),
                  inputKey: const Key('military_reward_input'),
                  controller: _remainingCtrl,
                  unit: '일',
                  tokens: tokens,
                  onDecrement: () => _setValue(_value - 1),
                  onIncrement: () => _setValue(_value + 1),
                  onChanged: (val) => setState(() => _value = val),
                ),
              ),
              const SizedBox(height: AppSpacing.lg),
              ElevatedButton(
                key: const Key('military_reward_save_btn'),
                onPressed: _handleSave,
                style: ElevatedButton.styleFrom(
                  backgroundColor: tokens.accentColor,
                  foregroundColor: tokens.onAccentColor,
                  elevation: 0,
                  minimumSize: const Size(
                    double.infinity,
                    AppSpacing.minTouchTarget,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                child: const Text(
                  '저장하기',
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 3) 외박/외출 횟수 직접 수정 및 [+ 출타 등록] 빠른 연결 시트
Future<void> showMilitaryOvernightEditSheet(
  BuildContext context,
  WidgetRef ref, {
  String? categoryId,
}) {
  return showAppModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) => _MilitaryOvernightEditSheet(categoryId: categoryId),
  );
}

class _MilitaryOvernightEditSheet extends ConsumerStatefulWidget {
  const _MilitaryOvernightEditSheet({this.categoryId});

  final String? categoryId;

  @override
  ConsumerState<_MilitaryOvernightEditSheet> createState() =>
      _MilitaryOvernightEditSheetState();
}

class _MilitaryOvernightEditSheetState
    extends ConsumerState<_MilitaryOvernightEditSheet> {
  late final TextEditingController _countCtrl;
  late int _count;

  @override
  void initState() {
    super.initState();
    final catId = widget.categoryId;
    final service = catId != null && catId.isNotEmpty
        ? ref.read(militaryServiceByCategoryProvider(catId))
        : ref.read(militaryServiceProvider);
    _count = service.overnightAndOutingCount;
    _countCtrl = TextEditingController(text: '$_count');
  }

  @override
  void dispose() {
    _countCtrl.dispose();
    super.dispose();
  }

  void _setCount(int next) {
    final safe = next.clamp(0, 999);
    setState(() {
      _count = safe;
      _countCtrl.text = '$safe';
    });
  }

  void _handleSave() {
    final safe = (int.tryParse(_countCtrl.text.trim()) ?? _count).clamp(0, 999);
    final catId = widget.categoryId;
    if (catId != null && catId.isNotEmpty) {
      ref
          .read(militaryServiceByCategoryProvider(catId).notifier)
          .updateOvernightAndOutingCount(safe);
    } else {
      ref
          .read(militaryServiceProvider.notifier)
          .updateOvernightAndOutingCount(safe);
    }
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final catId = widget.categoryId;
    final tokens = catId != null && catId.isNotEmpty
        ? ref.watch(
            categoryThemeTokensByIdProvider((
              categoryId: catId,
              categoryKey: 'military',
            )),
          )
        : ref.watch(categoryThemeTokensByKeyProvider('military'));

    return Padding(
      padding:
          EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: Container(
        key: const Key('military_overnight_edit_sheet'),
        decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
        ),
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.lg,
          AppSpacing.md,
          AppSpacing.lg,
          AppSpacing.lg,
        ),
        child: SafeArea(
          top: false,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 36,
                  height: 4,
                  decoration: BoxDecoration(
                    color: const Color(0xFFE5E7EB),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              Row(
                children: [
                  const Expanded(
                    child: Text(
                      '외박 / 외출 횟수 수정',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        color: AppColors.protoHeading,
                      ),
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(
                      Icons.close_rounded,
                      size: 20,
                      color: Color(0xFF9CA3AF),
                    ),
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(
                      minWidth: AppSpacing.minTouchTarget,
                      minHeight: AppSpacing.minTouchTarget,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.sm),
              Container(
                padding: const EdgeInsets.all(AppSpacing.md),
                decoration: BoxDecoration(
                  color: tokens.cardTintColor,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: tokens.borderColor),
                ),
                child: _MilitaryNumberStepperRow(
                  minusKey: const Key('military_overnight_minus_btn'),
                  plusKey: const Key('military_overnight_plus_btn'),
                  inputKey: const Key('military_overnight_input'),
                  controller: _countCtrl,
                  unit: '회',
                  tokens: tokens,
                  onDecrement: () => _setCount(_count - 1),
                  onIncrement: () => _setCount(_count + 1),
                  onChanged: (val) => setState(() => _count = val),
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              OutlinedButton.icon(
                key: const Key('military_overnight_open_leave_modal_btn'),
                onPressed: () {
                  Navigator.of(context).pop();
                  showMilitaryLeaveModal(
                    context,
                    ref,
                    categoryId: widget.categoryId,
                  );
                },
                icon: const Icon(Icons.add_rounded, size: 17),
                label: const Text(
                  '출타 일정으로 등록하기',
                  style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700),
                ),
                style: OutlinedButton.styleFrom(
                  foregroundColor: tokens.accentTextColor,
                  side: BorderSide(color: tokens.borderColor),
                  minimumSize: const Size(
                    double.infinity,
                    AppSpacing.minTouchTarget,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
              ),
              const SizedBox(height: AppSpacing.sm),
              ElevatedButton(
                key: const Key('military_overnight_save_btn'),
                onPressed: _handleSave,
                style: ElevatedButton.styleFrom(
                  backgroundColor: tokens.accentColor,
                  foregroundColor: tokens.onAccentColor,
                  elevation: 0,
                  minimumSize: const Size(
                    double.infinity,
                    AppSpacing.minTouchTarget,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                child: const Text(
                  '저장하기',
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 공용 숫자 증감(- / +) + 직접 입력 컨트롤 (0 이상 음수 방지)
class _MilitaryNumberStepperRow extends StatelessWidget {
  const _MilitaryNumberStepperRow({
    required this.minusKey,
    required this.plusKey,
    required this.inputKey,
    required this.controller,
    required this.unit,
    required this.tokens,
    required this.onDecrement,
    required this.onIncrement,
    required this.onChanged,
  });

  final Key minusKey;
  final Key plusKey;
  final Key inputKey;
  final TextEditingController controller;
  final String unit;
  final CategoryThemeTokens tokens;
  final VoidCallback onDecrement;
  final VoidCallback onIncrement;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        IconButton(
          key: minusKey,
          onPressed: onDecrement,
          constraints: const BoxConstraints(
            minWidth: AppSpacing.minTouchTarget,
            minHeight: AppSpacing.minTouchTarget,
          ),
          style: IconButton.styleFrom(
            backgroundColor: Colors.white,
            foregroundColor: tokens.accentTextColor,
            side: BorderSide(color: tokens.borderColor),
          ),
          icon: const Icon(Icons.remove_rounded, size: 20),
        ),
        const SizedBox(width: AppSpacing.md),
        SizedBox(
          width: 96,
          child: TextField(
            key: inputKey,
            controller: controller,
            textAlign: TextAlign.center,
            keyboardType: TextInputType.number,
            inputFormatters: [
              FilteringTextInputFormatter.digitsOnly,
              LengthLimitingTextInputFormatter(3),
            ],
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w800,
              color: tokens.accentTextColor,
            ),
            onChanged: (raw) {
              final parsed = (int.tryParse(raw.trim()) ?? 0).clamp(0, 999);
              onChanged(parsed);
            },
            decoration: InputDecoration(
              suffixText: unit,
              suffixStyle: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: tokens.accentTextColor.withValues(alpha: 0.8),
              ),
              isDense: true,
              filled: true,
              fillColor: Colors.white,
              contentPadding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.sm,
                vertical: 10,
              ),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide(color: tokens.borderColor),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide(color: tokens.borderColor),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide(color: tokens.accentColor, width: 1.5),
              ),
            ),
          ),
        ),
        const SizedBox(width: AppSpacing.md),
        IconButton(
          key: plusKey,
          onPressed: onIncrement,
          constraints: const BoxConstraints(
            minWidth: AppSpacing.minTouchTarget,
            minHeight: AppSpacing.minTouchTarget,
          ),
          style: IconButton.styleFrom(
            backgroundColor: tokens.borderAndBadgeColor,
            foregroundColor: tokens.accentTextColor,
          ),
          icon: const Icon(Icons.add_rounded, size: 20),
        ),
      ],
    );
  }
}
