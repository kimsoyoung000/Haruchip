import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../design_system/typography.dart';
import '../providers/military_provider.dart';
import 'military_setup_dialog.dart';

/// 대시보드 군대(곰신) 카드 — CLAUDE.md §5.3.
///
/// 다른 대시보드 카드들(`pet_dashboard_card.dart`,
/// `exam_dashboard_card.dart`)과 같은 흰 카드+radius 24+아이콘+제목+배지
/// 톤을 따른다. 파라미터 없이 내부에서 `militaryServiceProvider`/
/// `militaryProgressProvider`/`militaryDischargeDdayProvider`/
/// `militaryLeaveDdayProvider`를 직접 watch한다 — 다른 카드들처럼 상위에서
/// 데이터를 넘겨받지 않는 이유는 이 카드가 단일 [MilitaryService] 상태 하나만
/// 다뤄서 별도 리스트 필터링이 필요 없기 때문이다.
///
/// "설정" 아이콘을 누르면 [showMilitarySetupDialog]로 입대일/전역일/다음
/// 휴가일을 입력·수정한다.
class MilitaryDashboardCard extends ConsumerWidget {
  const MilitaryDashboardCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final progress = ref.watch(militaryProgressProvider);
    final dischargeDday = ref.watch(militaryDischargeDdayProvider);
    final leaveDday = ref.watch(militaryLeaveDdayProvider);
    final currentRank = ref.watch(militaryCurrentRankProvider);
    final nextRankDday = ref.watch(militaryNextRankDdayProvider);
    final progressPercent = (progress * 100).round();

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
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Container(
                width: 28,
                height: 28,
                alignment: Alignment.center,
                decoration: const BoxDecoration(
                  color: Color(0xFFE3F0E7),
                  shape: BoxShape.circle,
                ),
                child: const Text('🎖️', style: TextStyle(fontSize: 14)),
              ),
              const SizedBox(width: 9),
              Expanded(
                child: Text(
                  '군대 (곰신)',
                  style: AppTypography.cardLabel.copyWith(
                    color: const Color(0xFF191F28),
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              InkWell(
                onTap: () => showMilitarySetupDialog(context),
                borderRadius: BorderRadius.circular(8),
                child: const Padding(
                  padding: EdgeInsets.all(4),
                  child: Icon(
                    Icons.settings_outlined,
                    size: 18,
                    color: Color(0xFFB0B8C1),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          ClipRRect(
            borderRadius: BorderRadius.circular(999),
            child: LinearProgressIndicator(
              value: progress,
              minHeight: 6,
              backgroundColor: const Color(0xFFF2F4F6),
              valueColor: const AlwaysStoppedAnimation<Color>(
                Color(0xFF256841),
              ),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            '진급률 $progressPercent%',
            style: AppTypography.caption.copyWith(
              color: const Color(0xFF256841),
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: BoxDecoration(
                  color: const Color(0xFFE3F0E7),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  '전역 $dischargeDday',
                  style: AppTypography.caption.copyWith(
                    color: const Color(0xFF256841),
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: BoxDecoration(
                  color: const Color(0xFFF2F4F6),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  nextRankDday == null
                      ? '${currentRank.labelKo} (진급 완료)'
                      : '${currentRank.labelKo} · 다음 진급 $nextRankDday',
                  style: AppTypography.caption.copyWith(
                    color: const Color(0xFF191F28),
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              if (leaveDday != null)
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFFE4EA),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    '휴가까지 $leaveDday',
                    style: AppTypography.caption.copyWith(
                      color: const Color(0xFFC83E62),
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                )
              else
                Text(
                  '휴가일 미설정',
                  style: AppTypography.caption.copyWith(
                    color: const Color(0xFF8B95A1),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
