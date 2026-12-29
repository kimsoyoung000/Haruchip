import 'package:flutter/material.dart';

import '../../../core/theme/category_theme_tokens.dart';
import '../../../design_system/app_spacing.dart';
import '../../../design_system/app_typography.dart';
import '../../../design_system/colors.dart';
import '../../../shared/widgets/app_modal_bottom_sheet.dart';

/// 연동된 항목 삭제 시 사용자가 개별 선택할 수 있는 삭제 대상 범위.
enum DeleteTargetScope {
  /// 내 개인 캘린더 일정
  personalCalendar,

  /// 연결된 개인 카테고리 항목(결혼 준비·여행·시험·생일 등)
  linkedCategory,

  /// 연결된 모임방 공유 일정
  roomShared,

  /// 상대방(파트너)·동행인의 데이터에서도 함께 삭제 (기본값 항상 해제 — 내 것만 삭제)
  sharedPartnerOrCompanions,
}

/// 삭제 확인 체크박스 시트에 표시할 개별 삭제 범위 항목.
@immutable
class SmartDeleteTarget {
  const SmartDeleteTarget({
    required this.scope,
    required this.title,
    this.subtitle,
    required this.initialSelected,
  });

  final DeleteTargetScope scope;
  final String title;
  final String? subtitle;
  final bool initialSelected;
}

/// 사용자가 체크박스 시트에서 확정한 삭제 범위 선택 결과.
@immutable
class SmartDeleteSelection {
  const SmartDeleteSelection(this.selectedScopes);

  final Set<DeleteTargetScope> selectedScopes;

  bool get deletePersonalCalendar =>
      selectedScopes.contains(DeleteTargetScope.personalCalendar);

  bool get deleteLinkedCategory =>
      selectedScopes.contains(DeleteTargetScope.linkedCategory);

  bool get deleteRoomShared =>
      selectedScopes.contains(DeleteTargetScope.roomShared);

  /// `false`이면 내 것만 삭제(공유 격리 / detach)해 상대방·동행인 데이터를 그대로 유지한다.
  bool get deleteForSharedOthers =>
      selectedScopes.contains(DeleteTargetScope.sharedPartnerOrCompanions);
}

/// 연동된 일정·여행·카테고리 삭제 시 `함께 삭제할 항목 선택` 체크박스 바텀시트를 띄운다.
///
/// - `sharedPartnerOrCompanions` 항목은 항상 기본값 `false`(해제)로 시작하는
///   안전 원칙을 적용해, 실수로 상대방/동행인의 보관함까지 지우지 않도록 보호한다.
/// - 취소 시 `null`, 삭제 확정 시 [SmartDeleteSelection]을 반환한다.
Future<SmartDeleteSelection?> showSmartDeleteConfirmationSheet(
  BuildContext context, {
  required String itemTitle,
  required List<SmartDeleteTarget> targets,
  CategoryThemeTokens? themeTokens,
}) {
  return showAppModalBottomSheet<SmartDeleteSelection>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (ctx) => SmartDeleteConfirmationSheet(
      itemTitle: itemTitle,
      targets: targets,
      themeTokens: themeTokens,
    ),
  );
}

class SmartDeleteConfirmationSheet extends StatefulWidget {
  const SmartDeleteConfirmationSheet({
    super.key,
    required this.itemTitle,
    required this.targets,
    this.themeTokens,
  });

  final String itemTitle;
  final List<SmartDeleteTarget> targets;
  final CategoryThemeTokens? themeTokens;

  @override
  State<SmartDeleteConfirmationSheet> createState() =>
      _SmartDeleteConfirmationSheetState();
}

class _SmartDeleteConfirmationSheetState
    extends State<SmartDeleteConfirmationSheet> {
  late Set<DeleteTargetScope> _selected;

  @override
  void initState() {
    super.initState();
    _selected = {
      for (final t in widget.targets)
        // 안전 원칙: 상대방/동행인 함께 삭제는 명시적 사용자 체크 전까지 항상 기본 해제
        if (t.initialSelected &&
            t.scope != DeleteTargetScope.sharedPartnerOrCompanions)
          t.scope,
    };
  }

  @override
  Widget build(BuildContext context) {
    final tokens = widget.themeTokens;
    final dangerColor =
        tokens?.subTones.statusDanger.foreground ?? const Color(0xFFE11D48);
    final dangerBg =
        tokens?.subTones.statusDanger.background ?? const Color(0xFFFFF1F2);
    final accentColor = tokens?.accentColor ?? const Color(0xFF007AFF);
    final hasSharedOption = widget.targets.any(
      (t) => t.scope == DeleteTargetScope.sharedPartnerOrCompanions,
    );
    final keepingOthersSafe = hasSharedOption &&
        !_selected.contains(DeleteTargetScope.sharedPartnerOrCompanions);

    return Material(
      key: const Key('smart_delete_confirmation_sheet'),
      color: Colors.white,
      borderRadius: const BorderRadius.vertical(top: Radius.circular(22)),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.lg,
            AppSpacing.sm + 2,
            AppSpacing.lg,
            AppSpacing.lg,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 36,
                  height: 4,
                  decoration: BoxDecoration(
                    color: const Color(0xFFD1D1D6),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: dangerBg,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(
                      Icons.delete_outline_rounded,
                      size: 20,
                      color: dangerColor,
                    ),
                  ),
                  const SizedBox(width: AppSpacing.sm + 2),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '함께 삭제할 항목 선택',
                          style: AppTypography.sectionTitle.copyWith(
                            fontSize: 16.5,
                            color: AppColors.protoHeading,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '\'${widget.itemTitle}\'',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTypography.caption.copyWith(
                            color: AppColors.protoSubtitle,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.sm),
              Text(
                '선택한 항목은 각 휴지통으로 이동하며 30일 이내에 개별 복구할 수 있어요.',
                style: AppTypography.caption.copyWith(
                  color: AppColors.protoSubtitle,
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              Material(
                color: const Color(0xFFF8FAFC),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                  side: const BorderSide(color: Color(0xFFE5E7EB)),
                ),
                clipBehavior: Clip.antiAlias,
                child: Column(
                  children: [
                    for (int i = 0; i < widget.targets.length; i++) ...[
                      if (i > 0)
                        const Divider(height: 1, color: Color(0xFFE5E7EB)),
                      _buildCheckboxTile(
                        widget.targets[i],
                        accentColor: accentColor,
                        dangerColor: dangerColor,
                      ),
                    ],
                  ],
                ),
              ),
              if (keepingOthersSafe) ...[
                const SizedBox(height: AppSpacing.sm + 2),
                Container(
                  key: const Key('smart_delete_detach_safety_notice'),
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.md,
                    vertical: AppSpacing.sm,
                  ),
                  decoration: BoxDecoration(
                    color: tokens?.cardTintColor ?? const Color(0xFFF0F9FF),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: tokens?.borderColor ?? const Color(0xFFBAE6FD),
                    ),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        Icons.shield_outlined,
                        size: 15,
                        color: tokens?.accentTextColor ?? const Color(0xFF0369A1),
                      ),
                      const SizedBox(width: AppSpacing.sm),
                      Expanded(
                        child: Text(
                          '내 것만 삭제(공유 격리): 상대방·동행인의 목록과 보관함은 그대로 유지돼요.',
                          style: AppTypography.caption.copyWith(
                            color:
                                tokens?.accentTextColor ?? const Color(0xFF0369A1),
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: AppSpacing.lg),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => Navigator.of(context).pop(),
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size.fromHeight(
                          AppSpacing.minTouchTarget,
                        ),
                        foregroundColor: AppColors.protoHeading,
                        side: const BorderSide(color: Color(0xFFD1D5DB)),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      child: const Text(
                        '취소',
                        style: TextStyle(fontWeight: FontWeight.w600),
                      ),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.sm + 2),
                  Expanded(
                    child: ElevatedButton(
                      key: const Key('smart_delete_confirm_button'),
                      onPressed: _selected.isEmpty
                          ? null
                          : () => Navigator.of(context).pop(
                                SmartDeleteSelection(Set.of(_selected)),
                              ),
                      style: ElevatedButton.styleFrom(
                        minimumSize: const Size.fromHeight(
                          AppSpacing.minTouchTarget,
                        ),
                        backgroundColor: dangerColor,
                        foregroundColor: Colors.white,
                        elevation: 0,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      child: const Text(
                        '선택 항목 삭제',
                        style: TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildCheckboxTile(
    SmartDeleteTarget target, {
    required Color accentColor,
    required Color dangerColor,
  }) {
    final checked = _selected.contains(target.scope);
    final isSharedWarning =
        target.scope == DeleteTargetScope.sharedPartnerOrCompanions;

    return CheckboxListTile(
      key: Key('smart_delete_checkbox_${target.scope.name}'),
      value: checked,
      onChanged: (v) {
        setState(() {
          if (v == true) {
            _selected.add(target.scope);
          } else {
            _selected.remove(target.scope);
          }
        });
      },
      controlAffinity: ListTileControlAffinity.leading,
      dense: true,
      contentPadding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.sm,
        vertical: 2,
      ),
      activeColor: isSharedWarning ? dangerColor : accentColor,
      title: Text(
        target.title,
        style: AppTypography.body.copyWith(
          fontSize: 13.5,
          fontWeight: FontWeight.w600,
          color: isSharedWarning && checked
              ? dangerColor
              : AppColors.protoHeading,
        ),
      ),
      subtitle: target.subtitle != null
          ? Text(
              target.subtitle!,
              style: AppTypography.caption.copyWith(
                color: AppColors.protoSubtitle,
              ),
            )
          : null,
    );
  }
}
