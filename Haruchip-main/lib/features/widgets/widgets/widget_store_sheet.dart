import 'package:flutter/material.dart';

import '../../../design_system/app_spacing.dart';
import '../../../design_system/app_typography.dart';
import '../../../shared/widgets/app_modal_bottom_sheet.dart';

/// 추후 위젯 스토어(유료 위젯 / 유료 테마) 항목 탭 시 노출되는 확장 안내 시트.
///
/// 보안/결제 원칙:
/// - 클라이언트에 결제 검증 키를 하드코딩하지 않고, 추후 StoreKit/Play Billing 결제 후
///   백엔드 서버 영수증 검증 API(`WidgetEntitlementRepository.verifyStorePurchase`)가
///   통과했을 때만 잠금이 해제되도록 연결 포인트를 분리한다.
Future<void> showWidgetStoreComingSoonSheet(
  BuildContext context, {
  required String title,
  required String description,
  String? priceLabel,
  String? sizeLabel,
  String? storeProductId,
}) {
  return showAppModalBottomSheet<void>(
    context: context,
    backgroundColor: Colors.white,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
    ),
    builder: (ctx) => SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.lg,
          AppSpacing.md,
          AppSpacing.lg,
          AppSpacing.xl,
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
                  color: const Color(0xFFD1D5DB),
                  borderRadius: BorderRadius.circular(999),
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            Row(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: const Color(0xFFF3F4F6),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Icon(
                    Icons.lock_outline_rounded,
                    size: 20,
                    color: Color(0xFF1E293B),
                  ),
                ),
                const SizedBox(width: AppSpacing.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        spacing: 6,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(title, style: AppTypography.cardTitle),
                          if (sizeLabel != null)
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: const Color(0xFFF1F5F9),
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Text(
                                sizeLabel,
                                style: AppTypography.micro.copyWith(
                                  fontWeight: FontWeight.w700,
                                  color: const Color(0xFF475569),
                                ),
                              ),
                            ),
                        ],
                      ),
                      if (priceLabel != null)
                        Text(
                          '예정 가격 $priceLabel',
                          style: AppTypography.caption.copyWith(
                            color: const Color(0xFF6B7684),
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.md),
            Text(
              description,
              style: AppTypography.body.copyWith(
                color: const Color(0xFF333D4B),
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(AppSpacing.md),
              decoration: BoxDecoration(
                color: const Color(0xFFF8FAFC),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFFE5E8EB)),
              ),
              child: Text(
                '추후 위젯 스토어에서 구매할 수 있어요.\n현재는 기본 무료 위젯 6종과 4가지 배경 스타일을 바로 사용하실 수 있습니다.',
                style: AppTypography.caption.copyWith(
                  color: const Color(0xFF4E5968),
                  height: 1.5,
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.lg),
            // TODO(billing): 스토어 정식 오픈 시 아래 버튼에서 StoreKit/Play Billing
            // 결제 플로우 실행 후 `widgetEntitlementRepositoryProvider.verifyStorePurchase`
            // (storeProductId: $storeProductId) 서버 영수증 검증을 호출하도록 연결한다.
            SizedBox(
              width: double.infinity,
              height: AppSpacing.minTouchTarget,
              child: ElevatedButton(
                key: const Key('widget-store-sheet-close-btn'),
                onPressed: () => Navigator.of(ctx).pop(),
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF1E293B),
                  foregroundColor: Colors.white,
                  elevation: 0,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                child: const Text(
                  '확인',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}
