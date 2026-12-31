import '../../../services/api/protected_image.dart';
import 'package:flutter/material.dart';

import '../../../core/theme/category_theme_repository.dart';
import '../../../core/utils/safe_image_widget.dart';
import '../../../design_system/colors.dart';
import '../../../design_system/typography.dart';
import '../models/birthday_profile.dart';
import 'custom_avatar_builder_widget.dart';

/// 생일 카테고리 2열 프로필 네모 카드 위젯
class BirthdayGridCardWidget extends StatelessWidget {
  const BirthdayGridCardWidget({
    super.key,
    required this.friend,
    this.onTap,
  });

  final BirthdayProfile friend;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = CategoryThemeRegistry.instance.activeTokensForKey('birthday');
    final dDay = friend.dDay();
    final dDayLabel = friend.dDayLabel();
    final isToday = dDay == 0;
    final isSoon = dDay > 0 && dDay <= 30;

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(20),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 16),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: isToday ? tokens.accentColor : tokens.borderColor.withValues(alpha: 0.7),
          ),
          boxShadow: [
            BoxShadow(
              color: isToday
                  ? tokens.accentColor.withValues(alpha: 0.12)
                  : Colors.black.withValues(alpha: 0.04),
              blurRadius: 10,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            // 1. 프로필 영역 (사진 / 이모지 / 2D 커스텀 아바타)
            _buildAvatar(context),
            const SizedBox(height: 10),

            // 2. 별명 (이름)
            Text(
              friend.name,
              style: AppTypography.heading2.copyWith(
                color: AppColors.protoHeading,
                fontWeight: FontWeight.w800,
                fontSize: 15,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 3),

            // 3. 생년월일
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                friend.formattedBirthDate(),
                maxLines: 1,
                softWrap: false,
                style: TextStyle(
                  fontSize: 12,
                  color: Colors.grey[600],
                  fontWeight: FontWeight.w500,
                ),
                textAlign: TextAlign.center,
              ),
            ),
            const SizedBox(height: 10),

            // 4. [ D-Day ] 뱃지 (당일 지나면 D-365 자동 롤링)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
              decoration: BoxDecoration(
                color: isToday
                    ? tokens.accentColor
                    : isSoon
                        ? tokens.borderAndBadgeColor
                        : const Color(0xFFF8FAFC),
                borderRadius: BorderRadius.circular(20),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.03),
                    blurRadius: 8,
                    offset: const Offset(0, 2),
                  ),
                ],
              ),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  isToday ? '🎂 오늘 D-Day!' : dDayLabel,
                  maxLines: 1,
                  softWrap: false,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                    color: isToday
                        ? tokens.onAccentColor
                        : isSoon
                            ? tokens.accentTextColor
                            : const Color(0xFF475569),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildAvatar(BuildContext context) {
    final tokens = CategoryThemeRegistry.instance.activeTokensForKey('birthday');
    if (friend.avatarType == BirthdayAvatarType.photo &&
        friend.photoUrl != null &&
        friend.photoUrl!.isNotEmpty) {
      ImageProvider? imageProvider;
      if (friend.photoUrl!.startsWith('data:image')) {
        imageProvider = cachedMemoryImageForDataUri(friend.photoUrl!);
      } else {
        imageProvider = protectedNetworkImage(friend.photoUrl!);
      }

      return Container(
        width: 68,
        height: 68,
        decoration: BoxDecoration(
          color: tokens.cardTintColor,
          shape: BoxShape.circle,
          border: Border.all(color: tokens.borderColor, width: 2),
          image: imageProvider != null
              ? DecorationImage(
                  image: imageProvider,
                  fit: BoxFit.cover,
                  onError: (_, __) {},
                )
              : null,
        ),
        child: imageProvider == null
            ? Icon(Icons.person, size: 36, color: tokens.accentTextColor)
            : null,
      );
    }

    if (friend.avatarType == BirthdayAvatarType.customAvatar &&
        friend.avatarConfig != null) {
      return CustomAvatarRendererWidget(
        config: friend.avatarConfig!,
        size: 68,
        showBorder: true,
      );
    }

    // Default: Emoji
    return Container(
      width: 68,
      height: 68,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: tokens.iconBadgeBgColor,
        shape: BoxShape.circle,
      ),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(
          friend.emoji ?? '🎂',
          style: const TextStyle(fontSize: 34),
        ),
      ),
    );
  }
}
