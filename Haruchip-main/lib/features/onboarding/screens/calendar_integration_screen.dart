import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../design_system/colors.dart';
import '../../../design_system/layout_tokens.dart';
import '../../../design_system/typography.dart';
import '../../calendar/services/external_calendar_connector.dart';
import '../data/calendar_integration_options.dart';
import '../providers/calendar_integration_provider.dart';
import '../widgets/calendar_integration_card.dart';

/// "캘린더 연동 설정" 화면 (구글·네이버 클라우드 OAuth 2.0 연동)
class CalendarIntegrationScreen extends ConsumerWidget {
  const CalendarIntegrationScreen({super.key});

  /// 구글은 실제 권한 동의를 받았을 때만 켜고, 네이버는 로그인 토큰 확인 후 연동한다.
  Future<void> _handleCloudOAuthToggle(
    BuildContext context,
    WidgetRef ref,
    String providerKey,
  ) =>
      toggleExternalCalendar(context, ref, providerKey);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final selectedKeys = ref.watch(calendarIntegrationProvider);

    return Scaffold(
      backgroundColor: AppColors.protoBackground,
      appBar: AppBar(
        backgroundColor: AppColors.protoBackground,
        elevation: 0,
        foregroundColor: AppColors.protoHeading,
        title: Text(
          '캘린더 연동 설정',
          style: AppTypography.cardLabel.copyWith(color: AppColors.protoHeading),
        ),
      ),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: SingleChildScrollView(
                padding: AppLayoutTokens.detailScreenPadding,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '연동할 캘린더를\n선택해 주세요',
                      style: AppTypography.heading1.copyWith(
                        color: AppColors.protoHeading,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      '구글·네이버 클라우드 캘린더는 각 계정 인증 후 하루칩 일정이 단방향으로 전송됩니다.',
                      style: AppTypography.bodyMuted.copyWith(
                        color: AppColors.protoSubtitle,
                      ),
                    ),
                    const SizedBox(height: 16),
                    const _AlwaysOnNotice(),
                    const SizedBox(height: 18),

                    // 클라우드 계정 연동 (외부 캘린더 로그인)
                    const Text(
                      '클라우드 캘린더 연동',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w800,
                        color: AppColors.protoHeading,
                      ),
                    ),
                    const SizedBox(height: 4),
                    const Text(
                      '토글을 켜면 각 서비스 로그인 창이 열리며 계정 인증 후 일정이 연동됩니다.',
                      style: TextStyle(
                        fontSize: 11.5,
                        color: AppColors.protoSubtitle,
                      ),
                    ),
                    const SizedBox(height: 10),
                    for (final option in kCalendarIntegrationOptions) ...[
                      CalendarIntegrationCard(
                        key: Key('calendar_oauth_card_${option.key}'),
                        option: option,
                        selected: selectedKeys.contains(option.key),
                        onTap: () =>
                            _handleCloudOAuthToggle(context, ref, option.key),
                      ),
                      const SizedBox(height: 10),
                    ],
                  ],
                ),
              ),
            ),
            _BottomCta(onPressed: () => Navigator.of(context).pop()),
          ],
        ),
      ),
    );
  }
}

class _AlwaysOnNotice extends StatelessWidget {
  const _AlwaysOnNotice();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: AppColors.protoCardBg,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.protoCardBorder, width: 1.5),
      ),
      child: Row(
        children: [
          const Icon(
            Icons.check_circle_rounded,
            size: 18,
            color: AppColors.protoStepLabel,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              '하루칩 캘린더는 항상 켜져 있어요',
              style: AppTypography.caption.copyWith(
                color: AppColors.protoSubtitle,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _BottomCta extends StatelessWidget {
  const _BottomCta({required this.onPressed});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 16),
      child: SafeArea(
        top: false,
        child: SizedBox(
          width: double.infinity,
          height: 54,
          child: ElevatedButton(
            onPressed: onPressed,
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.protoButtonBg,
              foregroundColor: AppColors.protoButtonText,
              elevation: 0,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
              ),
            ),
            child: Text(
              '확인',
              style: AppTypography.button.copyWith(
                color: AppColors.protoButtonText,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
