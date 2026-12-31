import 'package:flutter/material.dart';

import '../../../design_system/app_spacing.dart';
import '../../../design_system/app_touch_target.dart';
import '../../../design_system/app_typography.dart';
import '../../../design_system/colors.dart';
import '../../../shared/widgets/app_modal_bottom_sheet.dart';

/// 캘린더 일정 꾹 누르기(Long Press) 퀵 액션 종류
enum EventQuickAction {
  move,
  copy,
  duplicate,
  delete,
}

/// 퀵 액션 시트 상단에 표시할 일정 요약 정보 (개인 + 모임 캘린더 공용)
class EventQuickActionSummary {
  const EventQuickActionSummary({
    required this.title,
    required this.dateLabel,
    required this.timeLabel,
    required this.accentColor,
    this.badgeLabel,
    this.canMove = true,
    this.canCopy = true,
    this.canDuplicate = true,
    this.canDelete = true,
    this.moveDisabledReason,
    this.deleteDisabledReason,
  });

  final String title;
  final String dateLabel;
  final String timeLabel;
  final Color accentColor;
  final String? badgeLabel;
  final bool canMove;
  final bool canCopy;
  final bool canDuplicate;
  final bool canDelete;
  final String? moveDisabledReason;
  final String? deleteDisabledReason;
}

/// 하루칩 스타일(순백 카드 · 1px 얇은 테두리 · 컴팩트 여백 · 48dp 터치 영역)의
/// 일정 꾹 누르기(Long Press) 퀵 액션 바텀시트를 띄운다.
Future<EventQuickAction?> showEventQuickActionSheet(
  BuildContext context, {
  required EventQuickActionSummary summary,
}) {
  return showAppModalBottomSheet<EventQuickAction>(
    context: context,
    backgroundColor: Colors.transparent,
    isScrollControlled: true,
    builder: (ctx) => _EventQuickActionSheet(summary: summary),
  );
}

class _EventQuickActionSheet extends StatelessWidget {
  const _EventQuickActionSheet({required this.summary});

  final EventQuickActionSummary summary;

  void _showDisabledNotice(BuildContext context, String message) {
    final messenger = ScaffoldMessenger.maybeOf(context);
    messenger?.hideCurrentSnackBar();
    messenger?.showSnackBar(
      SnackBar(
        content: Text(message),
        behavior: SnackBarBehavior.floating,
        duration: const Duration(seconds: 2),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        color: AppColors.cleanCanvasBg,
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.lg,
            AppSpacing.sm,
            AppSpacing.lg,
            AppSpacing.lg,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // 드래그 핸들
              Center(
                child: Container(
                  width: 36,
                  height: 4,
                  margin: const EdgeInsets.only(bottom: AppSpacing.md),
                  decoration: BoxDecoration(
                    color: AppColors.border,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),

              // 1. 선택한 일정 요약 카드 (순백 + 1px 테두리 + 좌측 컬러 바)
              Container(
                key: const Key('event_quick_action_summary_card'),
                padding: const EdgeInsets.all(AppSpacing.md),
                decoration: BoxDecoration(
                  color: AppColors.cleanWhiteBg,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: AppColors.border, width: 1),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: 3.5,
                      height: 42,
                      margin: const EdgeInsets.only(top: 2),
                      decoration: BoxDecoration(
                        color: summary.accentColor,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                    const SizedBox(width: AppSpacing.md),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Wrap(
                            crossAxisAlignment: WrapCrossAlignment.center,
                            spacing: AppSpacing.xs + 2,
                            runSpacing: AppSpacing.xs,
                            children: [
                              Text(
                                summary.title,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: AppTypography.cardTitle.copyWith(
                                  color: AppColors.protoHeading,
                                ),
                              ),
                              if (summary.badgeLabel != null &&
                                  summary.badgeLabel!.isNotEmpty)
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 6,
                                    vertical: 2,
                                  ),
                                  decoration: BoxDecoration(
                                    color: AppColors.surfaceMuted,
                                    borderRadius: BorderRadius.circular(6),
                                  ),
                                  child: Text(
                                    summary.badgeLabel!,
                                    style: AppTypography.micro.copyWith(
                                      fontWeight: FontWeight.w600,
                                      color: AppColors.protoCardText,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                          const SizedBox(height: AppSpacing.xs),
                          Text(
                            summary.dateLabel,
                            style: AppTypography.label.copyWith(
                              color: AppColors.protoSubtitle,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            summary.timeLabel,
                            style: AppTypography.label.copyWith(
                              color: AppColors.protoCardText,
                            ),
                          ),
                        ],
                      ),
                    ),
                    AppTouchTarget(
                      tooltip: '닫기',
                      onTap: () => dismissBottomSheetSafely(context),
                      child: const Icon(
                        Icons.close_rounded,
                        size: 20,
                        color: AppColors.protoSubtitle,
                      ),
                    ),
                  ],
                ),
              ),

              const SizedBox(height: AppSpacing.md),

              // 2. 4가지 퀵 액션 메뉴 카드 (이동 / 복사 / 복제 / 삭제)
              Container(
                decoration: BoxDecoration(
                  color: AppColors.cleanWhiteBg,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: AppColors.border, width: 1),
                ),
                clipBehavior: Clip.antiAlias,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _QuickActionRow(
                      key: const Key('quick_action_move'),
                      label: '이동',
                      subtitle: summary.canMove
                          ? '다른 날짜로 일정 옮기기'
                          : (summary.moveDisabledReason ?? '이동 권한이 없어요'),
                      icon: Icons.drive_file_move_outlined,
                      enabled: summary.canMove,
                      onTap: () {
                        if (!summary.canMove) {
                          _showDisabledNotice(
                            context,
                            summary.moveDisabledReason ??
                                '작성자 또는 방장·부방장만 이동할 수 있어요.',
                          );
                          return;
                        }
                        Navigator.of(context).pop(EventQuickAction.move);
                      },
                    ),
                    const Divider(height: 1, color: AppColors.surfaceMuted),
                    _QuickActionRow(
                      key: const Key('quick_action_copy'),
                      label: '복사',
                      subtitle: '여러 날짜에 한 번에 복사하기',
                      icon: Icons.copy_all_rounded,
                      enabled: summary.canCopy,
                      onTap: () {
                        if (!summary.canCopy) return;
                        Navigator.of(context).pop(EventQuickAction.copy);
                      },
                    ),
                    const Divider(height: 1, color: AppColors.surfaceMuted),
                    _QuickActionRow(
                      key: const Key('quick_action_duplicate'),
                      label: '복제',
                      subtitle: '같은 날짜에 동일한 일정 1개 즉시 복제',
                      icon: Icons.control_point_duplicate_rounded,
                      enabled: summary.canDuplicate,
                      onTap: () {
                        if (!summary.canDuplicate) return;
                        Navigator.of(context).pop(EventQuickAction.duplicate);
                      },
                    ),
                    const Divider(height: 1, color: AppColors.surfaceMuted),
                    _QuickActionRow(
                      key: const Key('quick_action_delete'),
                      label: '삭제',
                      subtitle: summary.canDelete
                          ? '휴지통으로 이동 (15일 이내 복원)'
                          : (summary.deleteDisabledReason ?? '삭제 권한이 없어요'),
                      icon: Icons.delete_outline_rounded,
                      enabled: summary.canDelete,
                      isDanger: true,
                      onTap: () {
                        if (!summary.canDelete) {
                          _showDisabledNotice(
                            context,
                            summary.deleteDisabledReason ??
                                '작성자 또는 방장·부방장만 삭제할 수 있어요.',
                          );
                          return;
                        }
                        Navigator.of(context).pop(EventQuickAction.delete);
                      },
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _QuickActionRow extends StatelessWidget {
  const _QuickActionRow({
    super.key,
    required this.label,
    required this.subtitle,
    required this.icon,
    required this.enabled,
    required this.onTap,
    this.isDanger = false,
  });

  final String label;
  final String subtitle;
  final IconData icon;
  final bool enabled;
  final VoidCallback onTap;
  final bool isDanger;

  @override
  Widget build(BuildContext context) {
    final Color fgColor;
    if (!enabled) {
      fgColor = AppColors.textDisabled;
    } else if (isDanger) {
      fgColor = AppColors.danger;
    } else {
      fgColor = AppColors.protoHeading;
    }

    return InkWell(
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: AppSpacing.minTouchTarget),
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.lg,
            vertical: AppSpacing.sm + 2,
          ),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      label,
                      style: AppTypography.body.copyWith(
                        fontWeight: FontWeight.w600,
                        color: fgColor,
                      ),
                    ),
                    const SizedBox(height: 1),
                    Text(
                      subtitle,
                      style: AppTypography.label.copyWith(
                        color: enabled
                            ? AppColors.protoSubtitle
                            : AppColors.textDisabled,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Icon(icon, size: 20, color: fgColor),
            ],
          ),
        ),
      ),
    );
  }
}
