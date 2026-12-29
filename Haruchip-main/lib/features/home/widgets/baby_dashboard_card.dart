import 'package:flutter/material.dart';

import '../../../design_system/typography.dart';
import '../../categories/widgets/baby_profile_card_widget.dart';
import '../../plan/models/plan_item.dart';
import 'package:haruchip/features/shared/widgets/add_event_bottom_sheet.dart';

/// 대시보드 아기 카드 — CLAUDE.md §5.5 & 고도화 요구사항 §2.5.
class BabyDashboardCard extends StatelessWidget {
  const BabyDashboardCard({super.key, required this.items});

  final List<PlanItem> items;

  @override
  Widget build(BuildContext context) {
    if (items.isNotEmpty) {
      final first = items.first;
      return Column(
        children: [
          BabyProfileCardWidget(
            babyName: first.title,
            birthDate: first.date,
            photoUrl: first.photoUrl,
          ),
        ],
      );
    }

    return Container(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFFE5E8EB), width: 1),
        boxShadow: const [
          BoxShadow(
            color: Color(0x05000000),
            blurRadius: 6,
            offset: Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 28,
                height: 28,
                alignment: Alignment.center,
                decoration: const BoxDecoration(
                  color: Color(0xFFFEF3D1),
                  shape: BoxShape.circle,
                ),
                child: const Text('👶', style: TextStyle(fontSize: 14)),
              ),
              const SizedBox(width: 9),
              Expanded(
                child: Text(
                  '아기 성장 기록',
                  style: AppTypography.cardLabel.copyWith(
                    color: const Color(0xFF191F28),
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              InkWell(
                onTap: () => showAddEventBottomSheet(context, categoryKey: 'baby'),
                borderRadius: BorderRadius.circular(8),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFEF3D1),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    '+ 추가',
                    style: AppTypography.caption.copyWith(
                      color: const Color(0xFF9A6700),
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          const Divider(height: 1, thickness: 1, color: Color(0xFFF2F4F6)),
          Padding(
            padding: const EdgeInsets.only(top: 16, bottom: 4),
            child: Center(
              child: Text(
                '아직 등록된 아기 기록이 없어요',
                style: AppTypography.caption.copyWith(
                  fontSize: 13,
                  color: const Color(0xFF8B95A1),
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
