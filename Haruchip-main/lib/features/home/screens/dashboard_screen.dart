import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/icons/haruchip_icon_viewer.dart';
import '../../../core/theme/category_theme_repository.dart';
import '../../../design_system/app_spacing.dart';
import '../../../design_system/colors.dart';
import '../../../design_system/layout_tokens.dart';
import '../../../design_system/typography.dart';
import '../../../services/storage/user_session.dart';
import '../../../shared/widgets/app_skeleton.dart';
import '../../calendar/providers/schedule_room_provider.dart';
import '../../categories/models/category_model.dart';
import '../../categories/providers/category_provider.dart';
import '../../categories/screens/category_detail_screen.dart';
import '../../categories/screens/couple_category_detail_screen.dart';
import '../../couple/providers/couple_provider.dart';
import '../../friends/providers/friend_system_provider.dart';
import '../../onboarding/providers/dashboard_view_mode_provider.dart';
import '../../plan/models/plan_item.dart';
import '../../plan/providers/plan_provider.dart';
import '../../shared/widgets/smart_delete_confirmation_sheet.dart';
import '../../trash/logic/trash_service.dart';
import '../providers/dashboard_filter_provider.dart';
import '../widgets/category_summary_dashboard_card.dart';
import '../widgets/dashboard_category_filter_sheet.dart';
import '../../../shared/widgets/app_modal_bottom_sheet.dart';

/// 메인 셸의 1번째 탭 "칩 데이(메인 대시보드)" — 화이트 미니멀 요약 허브
///
/// - 상단 가로 카테고리 칩 바 / 뷰 모드 토글 / 순서 편집 버튼 제거 (모두 필터 모달 및 프로필 & 설정 탭으로 이관)
/// - 은은한 오프화이트 배경(#F7F8FA) 위 순백색(#FFFFFF) 1px 보더 카드로 시각 피로도 최소화
class DashboardScreen extends ConsumerStatefulWidget {
  const DashboardScreen({super.key});

  @override
  ConsumerState<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends ConsumerState<DashboardScreen> {
  void _navigateToCategoryDetail(CategoryModel category) {
    if (category.categoryKey == 'couple') {
      Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => CoupleCategoryDetailScreen(category: category),
        ),
      );
    } else {
      Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => CategoryDetailScreen(category: category),
        ),
      );
    }
  }

  void _hideCategoryWithFeedback(CategoryModel category) {
    ref.read(categoryListProvider.notifier).hideCategory(category.id);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          '✨ [${category.name}] 카테고리가 대시보드에서 숨겨졌습니다. (설정 > 숨김 보관함에서 언제든 복구 가능)',
        ),
        behavior: SnackBarBehavior.floating,
        duration: const Duration(seconds: 3),
      ),
    );
  }

  /// 카테고리 삭제 확인 → 파트너/모임 연동 카테고리는 스마트 삭제 체크박스 시트,
  /// 단독 카테고리는 기본 확인 다이얼로그를 거쳐 Soft Delete + 휴지통 이동
  Future<void> _confirmDeleteCategory(CategoryModel category) async {
    final partnerLink =
        ref.read(friendSystemProvider.notifier).resolvePartnerLink(
              categoryKey: category.categoryKey,
              categoryId: category.id,
              categoryMetadata: category.metadata,
            );
    final linkedRoomId =
        (category.metadata?['linkedRoomId'] as String?)?.trim();
    final hasLinkedRoom = linkedRoomId != null &&
        linkedRoomId.isNotEmpty &&
        ref.read(scheduleRoomsProvider).any((r) => r.id == linkedRoomId);

    if (partnerLink != null || hasLinkedRoom) {
      final tokens = ref.read(
        categoryThemeTokensByIdProvider((
          categoryId: category.id,
          categoryKey: category.categoryKey,
        )),
      );
      final targets = <SmartDeleteTarget>[
        SmartDeleteTarget(
          scope: DeleteTargetScope.linkedCategory,
          title: '내 카테고리 (${category.name})',
          subtitle: '대시보드·캘린더에서 숨기고 15일 휴지통으로 이동해요',
          initialSelected: true,
        ),
        if (hasLinkedRoom)
          const SmartDeleteTarget(
            scope: DeleteTargetScope.roomShared,
            title: '연결된 모임 공유 일정',
            subtitle: '이 카테고리와 연결된 모임방 공유 일정도 별도 휴지통으로 이동해요',
            initialSelected: false,
          ),
        if (partnerLink != null)
          SmartDeleteTarget(
            scope: DeleteTargetScope.sharedPartnerOrCompanions,
            title: '상대방(${partnerLink.partner.nickname})에게서도 함께 삭제',
            subtitle: '해제하면 내 것만 삭제(공유 격리)되고 상대방 데이터는 그대로 유지돼요',
            initialSelected: false,
          ),
      ];

      final selection = await showSmartDeleteConfirmationSheet(
        context,
        itemTitle: category.name,
        targets: targets,
        themeTokens: tokens,
      );
      if (selection == null || !mounted) return;

      final myUid = ref.read(friendSystemProvider).myProfile.id;
      final trashService = ref.read(trashServiceProvider);

      if (selection.deleteLinkedCategory) {
        trashService.trashCategory(category);
      }
      if (selection.deleteRoomShared && hasLinkedRoom) {
        final room = ref
            .read(scheduleRoomsProvider)
            .where((r) => r.id == linkedRoomId)
            .firstOrNull;
        if (room != null) {
          final related = room.events
              .where((e) => e.linkedCategoryId == category.id)
              .toList();
          for (final ev in related) {
            trashService.trashRoomEventSeparately(
              roomId: room.id,
              event: ev,
              ownerUserId: myUid,
              detachedFromShared: !selection.deleteForSharedOthers,
            );
          }
        }
      }
      if (selection.deleteForSharedOthers && partnerLink != null) {
        ref.read(friendSystemProvider.notifier).syncSharedCalendarEvent(
              eventId: 'shared-cat-del-${category.id}',
              categoryKey: category.categoryKey,
              categoryId: category.id,
              title: category.name,
              startDate: DateTime.now(),
              sourceType: 'shared_category_delete',
              targetUids: [partnerLink.partner.id],
              targetNames: [partnerLink.partner.nickname],
              explicitRoomId: partnerLink.roomId,
            );
      }

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            selection.deleteForSharedOthers
                ? '카테고리가 휴지통으로 이동되었습니다.'
                : '내 카테고리만 휴지통으로 이동되었어요. (상대방 데이터 유지)',
          ),
          behavior: SnackBarBehavior.floating,
          duration: const Duration(seconds: 3),
        ),
      );
      return;
    }

    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Text(
          '카테고리를 삭제할까요?',
          style: AppTypography.sectionTitle.copyWith(
            fontWeight: FontWeight.w700,
            color: AppColors.protoHeading,
          ),
        ),
        content: Text(
          "'${category.name}' 및 하위 일정이 휴지통으로 이동합니다. 15일 동안 보관되며 언제든 복원할 수 있습니다.",
          style: AppTypography.body.copyWith(
            color: AppColors.protoSubtitle,
          ),
        ),
        actionsOverflowButtonSpacing: AppSpacing.sm,
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            style: TextButton.styleFrom(
              minimumSize: const Size(64, AppSpacing.minTouchTarget),
            ),
            child: Text(
              '취소',
              style: AppTypography.body.copyWith(
                color: const Color(0xFF6B7280),
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          const SizedBox(width: AppSpacing.sm),
          ElevatedButton(
            key: const Key('confirm_move_category_to_trash_btn'),
            onPressed: () {
              ref.read(trashServiceProvider).trashCategory(category);
              Navigator.of(ctx).pop();
              if (!mounted) return;
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  content: Text('카테고리가 휴지통으로 이동되었습니다.'),
                  behavior: SnackBarBehavior.floating,
                  duration: Duration(seconds: 3),
                ),
              );
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFDC2626),
              foregroundColor: Colors.white,
              elevation: 0,
              minimumSize: const Size(88, AppSpacing.minTouchTarget),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
            child: Text(
              '휴지통으로 이동',
              style: AppTypography.body.copyWith(
                color: Colors.white,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }

  void _showCategoryActionSheet(CategoryModel category) {
    showAppModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Container(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.lg,
          AppSpacing.md,
          AppSpacing.lg,
          AppSpacing.xl,
        ),
        decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
        ),
        child: SafeArea(
          top: false,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 32,
                  height: 4,
                  margin: const EdgeInsets.only(bottom: 14),
                  decoration: BoxDecoration(
                    color: const Color(0xFFE5E7EB),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              Row(
                children: [
                  Container(
                    width: 34,
                    height: 34,
                    alignment: Alignment.center,
                    decoration: const BoxDecoration(
                      color: Color(0xFFF3F4F6),
                      shape: BoxShape.circle,
                    ),
                    child: HaruChipIconViewer(
                      iconKey: category.icon,
                      size: 20,
                      circular: true,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          category.name,
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.bold,
                            color: AppColors.protoHeading,
                          ),
                        ),
                        Text(
                          '카테고리 카드 관리 옵션',
                          style: AppTypography.caption.copyWith(
                            color: AppColors.protoSubtitle,
                            fontSize: 11,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              ListTile(
                leading: const Icon(
                  Icons.arrow_forward_ios_rounded,
                  size: 16,
                  color: Color(0xFF007AFF),
                ),
                title: const Text(
                  '카테고리 상세 보기',
                  style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13.5),
                ),
                contentPadding: EdgeInsets.zero,
                dense: true,
                visualDensity: VisualDensity.compact,
                onTap: () {
                  Navigator.of(ctx).pop();
                  _navigateToCategoryDetail(category);
                },
              ),
              const Divider(height: 10, color: Color(0xFFF3F4F6)),
              ListTile(
                leading: const Icon(
                  Icons.sort_rounded,
                  size: 16,
                  color: Color(0xFF8B5CF6),
                ),
                title: const Text(
                  '카테고리 순서 편집',
                  style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13.5),
                ),
                contentPadding: EdgeInsets.zero,
                dense: true,
                visualDensity: VisualDensity.compact,
                onTap: () {
                  Navigator.of(ctx).pop();
                  showCategoryOrderEditSheet(context);
                },
              ),
              const Divider(height: 10, color: Color(0xFFF3F4F6)),
              ListTile(
                leading: const Icon(
                  Icons.visibility_off_outlined,
                  size: 16,
                  color: Color(0xFF6B7280),
                ),
                title: const Text(
                  '대시보드에서 숨기기',
                  style: TextStyle(
                    fontWeight: FontWeight.w600,
                    fontSize: 13.5,
                    color: AppColors.protoHeading,
                  ),
                ),
                subtitle: const Text(
                  '데이터는 100% 영구 보존되며, 홈에서만 감춰집니다.',
                  style: TextStyle(fontSize: 10.5, color: Color(0xFF9CA3AF)),
                ),
                contentPadding: EdgeInsets.zero,
                dense: true,
                visualDensity: VisualDensity.compact,
                onTap: () {
                  Navigator.of(ctx).pop();
                  _hideCategoryWithFeedback(category);
                },
              ),
              const Divider(height: 10, color: Color(0xFFF3F4F6)),
              ListTile(
                key: Key('category_sheet_delete_${category.id}'),
                leading: const Icon(
                  Icons.delete_outline_rounded,
                  size: 17,
                  color: Color(0xFFDC2626),
                ),
                title: const Text(
                  '카테고리 삭제',
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 13.5,
                    color: Color(0xFFDC2626),
                  ),
                ),
                subtitle: const Text(
                  '휴지통으로 이동하며 15일 동안 언제든 복원할 수 있습니다.',
                  style: TextStyle(fontSize: 10.5, color: Color(0xFF9CA3AF)),
                ),
                contentPadding: EdgeInsets.zero,
                dense: true,
                visualDensity: VisualDensity.compact,
                onTap: () {
                  Navigator.of(ctx).pop();
                  _confirmDeleteCategory(category);
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isSessionReady = ref.watch(userSessionProvider.select((s) => s.ready));
    final viewMode = ref.watch(resolvedDashboardViewModeProvider);
    final visibleCategories = ref.watch(visibleCategoriesProvider);
    final selectedKeys = ref.watch(dashboardCategoryFilterProvider);

    final displayedCategories = selectedKeys.isEmpty
        ? visibleCategories
        : visibleCategories
            .where((c) => selectedKeys.contains(c.categoryKey))
            .toList();

    final isBoxGrid = viewMode == 'box' || viewMode == 'grid';
    final gridCardHeight =
        CategorySummaryDashboardCard.scaledGridCardHeight(context);

    return Scaffold(
      backgroundColor: const Color(0xFFF7F8FA),
      body: SafeArea(
        child: (!isSessionReady && displayedCategories.isEmpty)
            ? DashboardSkeleton(isGrid: isBoxGrid)
            : SingleChildScrollView(
                padding: AppLayoutTokens.dashboardScreenPadding,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // 화이트 미니멀 카테고리 요약 카드 (그리드 모드 텍스트 배율 보정 높이 / 리스트 모드 콘텐츠 맞춤 높이)
              if (isBoxGrid) ...[
                GridView.builder(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 2,
                    mainAxisSpacing: AppLayoutTokens.cardVerticalGap,
                    crossAxisSpacing: AppLayoutTokens.cardVerticalGap,
                    mainAxisExtent: gridCardHeight,
                  ),
                  itemCount: displayedCategories.length,
                  itemBuilder: (context, index) {
                    final category = displayedCategories[index];
                    final items = ref.watch(
                      planItemsForCategoryProvider((
                        categoryId: category.id,
                        categoryKey: category.categoryKey,
                      )),
                    );
                    final countUpItems = items
                        .where((i) => i.displayMode == DdayDisplayMode.daysCount)
                        .toList();
                    final countDownItems = items
                        .where((i) => i.displayMode != DdayDisplayMode.daysCount)
                        .toList();

                    String? customCountUp;
                    if (category.categoryKey == 'couple') {
                      final coupleDays = ref.watch(
                        totalDaysTogetherByCategoryProvider(category.id),
                      );
                      customCountUp = '함께한 지 $coupleDays일째';
                    }

                    return CategorySummaryDashboardCard(
                      key: ValueKey(category.id),
                      category: category,
                      countUpItems: countUpItems,
                      countDownItems: countDownItems,
                      customCountUpText: customCountUp,
                      isEditMode: false,
                      isWideList: false,
                      onTap: () => _navigateToCategoryDetail(category),
                      onLongPress: () => _showCategoryActionSheet(category),
                      onHide: () => _hideCategoryWithFeedback(category),
                      onDelete: () => _confirmDeleteCategory(category),
                    );
                  },
                ),
              ] else ...[
                Column(
                  children: [
                    for (int i = 0; i < displayedCategories.length; i++) ...[
                      Builder(builder: (context) {
                        final category = displayedCategories[i];
                        final items = ref.watch(
                          planItemsForCategoryProvider((
                            categoryId: category.id,
                            categoryKey: category.categoryKey,
                          )),
                        );
                        final countUpItems = items
                            .where((item) =>
                                item.displayMode == DdayDisplayMode.daysCount)
                            .toList();
                        final countDownItems = items
                            .where((item) =>
                                item.displayMode != DdayDisplayMode.daysCount)
                            .toList();

                        String? customCountUp;
                        if (category.categoryKey == 'couple') {
                          final coupleDays = ref.watch(
                            totalDaysTogetherByCategoryProvider(category.id),
                          );
                          customCountUp = '함께한 지 $coupleDays일째';
                        }

                        return CategorySummaryDashboardCard(
                          key: ValueKey(category.id),
                          category: category,
                          countUpItems: countUpItems,
                          countDownItems: countDownItems,
                          customCountUpText: customCountUp,
                          isEditMode: false,
                          isWideList: true,
                          onTap: () => _navigateToCategoryDetail(category),
                          onLongPress: () => _showCategoryActionSheet(category),
                          onHide: () => _hideCategoryWithFeedback(category),
                          onDelete: () => _confirmDeleteCategory(category),
                        );
                      }),
                      if (i < displayedCategories.length - 1)
                        const SizedBox(height: AppLayoutTokens.cardVerticalGap),
                    ],
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
