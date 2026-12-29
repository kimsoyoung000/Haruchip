import 'package:flutter/material.dart';

import '../../../design_system/typography.dart';
import '../../categories/controllers/pet_category_controller.dart';
import '../../categories/widgets/pet_profile_card_widget.dart';
import '../../plan/models/plan_item.dart';
import 'package:haruchip/features/shared/widgets/add_event_bottom_sheet.dart';

/// 대시보드 반려동물 카드 — CLAUDE.md §8 & 고도화 요구사항 §2.6.
class PetDashboardCard extends StatelessWidget {
  const PetDashboardCard({super.key, required this.items});

  final List<PlanItem> items;

  @override
  Widget build(BuildContext context) {
    if (items.isNotEmpty) {
      final first = items.first;
      final careSchedules = items.skip(1).map((item) {
        return PetCareSchedule(
          id: item.id,
          title: item.title,
          type: item.title.contains('사료')
              ? PetCareType.feed
              : (item.title.contains('산책')
                  ? PetCareType.walk
                  : (item.title.contains('병원') || item.title.contains('접종')
                      ? PetCareType.hospital
                      : PetCareType.custom)),
          targetDate: item.date,
        );
      }).toList();

      return PetProfileCardWidget(
        petName: first.title,
        birthOrAdoptionDate: first.date,
        photoUrl: first.photoUrl,
        careSchedules: careSchedules,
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
                  color: Color(0xFFFFE4D1),
                  shape: BoxShape.circle,
                ),
                child: const Text('🐾', style: TextStyle(fontSize: 14)),
              ),
              const SizedBox(width: 9),
              Expanded(
                child: Text(
                  '반려동물 기록',
                  style: AppTypography.cardLabel.copyWith(
                    color: const Color(0xFF191F28),
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              InkWell(
                onTap: () => showAddEventBottomSheet(context, categoryKey: 'pet'),
                borderRadius: BorderRadius.circular(999),
                child: const Padding(
                  padding: EdgeInsets.all(2),
                  child: Icon(
                    Icons.add_circle_outline,
                    size: 19,
                    color: Color(0xFFB0B8C1),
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
                '아직 등록된 반려동물이 없어요',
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
