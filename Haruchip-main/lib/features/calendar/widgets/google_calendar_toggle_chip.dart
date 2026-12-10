import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../design_system/colors.dart';
import '../../onboarding/providers/calendar_integration_provider.dart';
import '../services/external_calendar_connector.dart';

/// 캘린더 달력 왼쪽 아래의 "구글 캘린더 연동" 켜기/끄기 칩 (soyung.md §31).
///
/// 설정의 토글과 같은 동작([toggleExternalCalendar]): 켤 때는 구글 권한 동의가 실제로 성공해야 켜지고,
/// 끄면 바로 꺼진다. 달력 왼쪽 아래(날짜 제목 줄)에 "구글" + 상태 점으로 작게 표시하고, 접근성 라벨·툴팁으로 상태를 알린다.
class GoogleCalendarToggleChip extends ConsumerStatefulWidget {
  const GoogleCalendarToggleChip({super.key, this.showLabel = false});

  /// true 면 "G" 대신 "구글" 글자로 (달력 아래처럼 자리가 있을 때)
  final bool showLabel;

  @override
  ConsumerState<GoogleCalendarToggleChip> createState() => _GoogleCalendarToggleChipState();
}

class _GoogleCalendarToggleChipState extends ConsumerState<GoogleCalendarToggleChip> {
  bool _busy = false;

  Future<void> _onTap() async {
    if (_busy) return; // 권한 화면이 떠 있는 동안 중복 탭 방지
    setState(() => _busy = true);
    try {
      await toggleExternalCalendar(context, ref, 'google');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final on = ref.watch(calendarIntegrationProvider.select((s) => s.contains('google')));
    final label = on ? '구글 캘린더 연동 켜짐. 누르면 끕니다' : '구글 캘린더 연동 꺼짐. 누르면 켭니다';
    return Semantics(
      button: true,
      toggled: on,
      label: label,
      excludeSemantics: true,
      child: Tooltip(
        message: on ? '구글 캘린더 연동 끄기' : '구글 캘린더 연동 켜기',
        child: InkWell(
          key: const Key('calendar_google_toggle_chip'),
          onTap: _onTap,
          borderRadius: BorderRadius.circular(14),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 160),
            height: 28,
            padding: const EdgeInsets.symmetric(horizontal: 8),
            decoration: BoxDecoration(
              color: on ? AppColors.googleBlue.withValues(alpha: 0.10) : AppColors.surfaceMuted,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: on ? AppColors.googleBlue : AppColors.googleBorder),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (_busy)
                  const SizedBox(
                    width: 10,
                    height: 10,
                    child: CircularProgressIndicator(strokeWidth: 1.6, color: AppColors.googleBlue),
                  )
                else
                  Container(
                    width: 7,
                    height: 7,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: on ? AppColors.googleBlue : AppColors.textSecondary,
                    ),
                  ),
                const SizedBox(width: 5),
                Text(
                  widget.showLabel ? '구글' : 'G',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                    height: 1.0,
                    color: on ? AppColors.googleBlue : AppColors.textSecondary,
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
