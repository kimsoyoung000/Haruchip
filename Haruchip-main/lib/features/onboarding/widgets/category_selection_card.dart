import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/icons/haruchip_icon_viewer.dart';
import '../models/onboarding_category.dart';

/// 온보딩 카테고리 선택 카드 (2열 그리드 전용, 하루칩 담백한 단일 선택 톤)
///
/// - 미선택: 순백색(#FFFFFF) 바탕 + 연회색 1px 테두리(#E5E8EB) + 차분한 텍스트(#333D4B)
/// - 선택: 모든 카테고리 동일 톤(#F2F5F9 배경 + 1.5px #1E293B 테두리 + 진한 텍스트 + 은은한 체크)
/// - 긴 라벨(`목표 / 버킷리스트`, `루틴 / 주간 계획표`)도 말줄임(`…`) 없이 한 줄에 깔끔히 표시
class CategorySelectionCard extends StatelessWidget {
  const CategorySelectionCard({
    super.key,
    required this.category,
    required this.selected,
    required this.onTap,
  });

  final OnboardingCategory category;
  final bool selected;
  final VoidCallback onTap;

  // 하루칩 브랜드 CTA(#1E293B)와 어우러지는 담백한 단일 선택 톤
  static const Color _unselectedBg = Color(0xFFFFFFFF);
  static const Color _unselectedBorder = Color(0xFFE5E8EB);
  static const Color _unselectedText = Color(0xFF333D4B);

  static const Color _selectedBg = Color(0xFFF2F5F9);
  static const Color _selectedBorder = Color(0xFF1E293B);
  static const Color _selectedText = Color(0xFF111827);

  void _handleTap() {
    HapticFeedback.lightImpact();
    onTap();
  }

  @override
  Widget build(BuildContext context) {
    final screenWidth = MediaQuery.sizeOf(context).width;
    final isNarrow = screenWidth < 360;
    final horizontalPadding = isNarrow ? 10.0 : 13.0;
    final iconSize = isNarrow ? 18.0 : 20.0;
    final iconTextGap = isNarrow ? 7.0 : 9.0;

    return Semantics(
      button: true,
      selected: selected,
      label: '${category.labelKo} 카테고리',
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: _handleTap,
          borderRadius: BorderRadius.circular(14),
          splashColor: _selectedBorder.withValues(alpha: 0.06),
          highlightColor: _selectedBorder.withValues(alpha: 0.04),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 160),
            curve: Curves.easeOutCubic,
            padding: EdgeInsets.symmetric(
              horizontal: horizontalPadding,
              vertical: 8,
            ),
            decoration: BoxDecoration(
              color: selected ? _selectedBg : _unselectedBg,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: selected ? _selectedBorder : _unselectedBorder,
                width: selected ? 1.5 : 1.0,
              ),
            ),
            child: Row(
              children: [
                HaruChipIconViewer(
                  iconKey: category.emoji,
                  size: iconSize,
                ),
                SizedBox(width: iconTextGap),
                Expanded(
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(
                        category.labelKo,
                        maxLines: 1,
                        softWrap: false,
                        style: TextStyle(
                          fontSize: isNarrow ? 13.0 : 13.5,
                          fontWeight:
                              selected ? FontWeight.w700 : FontWeight.w600,
                          color: selected ? _selectedText : _unselectedText,
                          letterSpacing: -0.3,
                          height: 1.2,
                        ),
                      ),
                    ),
                  ),
                ),
                if (selected) ...[
                  const SizedBox(width: 5),
                  const Icon(
                    Icons.check_rounded,
                    size: 16,
                    color: _selectedBorder,
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
