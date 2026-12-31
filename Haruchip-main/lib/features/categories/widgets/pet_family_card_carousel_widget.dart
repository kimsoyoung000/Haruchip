import 'package:flutter/material.dart';

import '../../../core/theme/category_theme_repository.dart';
import '../../../core/theme/category_theme_tokens.dart';
import '../../../design_system/colors.dart';
import '../../../design_system/layout_tokens.dart';
import '../../../design_system/typography.dart';
import '../models/pet_profile.dart';

/// 반려동물 전역 테마 토큰 동적 게터
CategoryThemeTokens get _petTokens =>
    CategoryThemeRegistry.instance.activeTokensForKey('pet');
Color get _kPetButterBg => _petTokens.borderAndBadgeColor;
Color get _kPetButterSoft => _petTokens.cardTintColor;
Color get _kPetButterText => _petTokens.accentTextColor;
Color get _kPetButterBorder => _petTokens.borderColor;

/// 반려동물 패밀리 슬림 카드 가로 스와이프 캐러셀 위젯
class PetFamilyCardCarouselWidget extends StatefulWidget {
  const PetFamilyCardCarouselWidget({
    super.key,
    required this.pets,
    this.onEditPet,
    this.onAddNewPet,
  });

  final List<PetProfile> pets;
  final ValueChanged<PetProfile>? onEditPet;
  final VoidCallback? onAddNewPet;

  @override
  State<PetFamilyCardCarouselWidget> createState() =>
      _PetFamilyCardCarouselWidgetState();
}

class _PetFamilyCardCarouselWidgetState
    extends State<PetFamilyCardCarouselWidget> {
  late PageController _pageController;
  int _currentPage = 0;

  @override
  void initState() {
    super.initState();
    _pageController = PageController(viewportFraction: 0.96);
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (widget.pets.isEmpty) {
      return _buildEmptyCard();
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          height: 112 + MediaQuery.textScalerOf(context).scale(34),
          child: PageView.builder(
            controller: _pageController,
            itemCount: widget.pets.length,
            onPageChanged: (index) => setState(() => _currentPage = index),
            itemBuilder: (context, index) =>
                _buildFamilyCard(widget.pets[index]),
          ),
        ),
        if (widget.pets.length > 1) ...[
          const SizedBox(height: 6),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: List.generate(widget.pets.length, (index) {
              final isSelected = _currentPage == index;
              return AnimatedContainer(
                duration: const Duration(milliseconds: 220),
                margin: const EdgeInsets.symmetric(horizontal: 2.5),
                width: isSelected ? 14 : 5,
                height: 5,
                decoration: BoxDecoration(
                  color: isSelected
                      ? _petTokens.accentColor
                      : const Color(0xFFD1D5DB),
                  borderRadius: BorderRadius.circular(3),
                ),
              );
            }),
          ),
        ],
      ],
    );
  }

  Widget _buildEmptyCard() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 18),
      decoration: BoxDecoration(
        color: AppColors.cleanWhiteBg,
        borderRadius: BorderRadius.circular(18),
        boxShadow: AppLayoutTokens.luxuryCardShadow,
      ),
      child: Column(
        children: [
          const Text('🐾', style: TextStyle(fontSize: 28)),
          const SizedBox(height: 6),
          Text(
            '등록된 반려동물 프로필이 없습니다',
            style: AppTypography.heading2.copyWith(
              fontSize: 14.5,
              color: AppColors.protoHeading,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            '우리 아이의 프로필을 등록하고 기념일을 관리해보세요',
            style: AppTypography.caption.copyWith(
              fontSize: 11.5,
              color: AppColors.protoSubtitle,
            ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 12),
          ElevatedButton.icon(
            onPressed: widget.onAddNewPet,
            icon: const Icon(Icons.add_rounded, size: 16),
            label: const Text(
              '반려동물 등록하기',
              style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
            ),
            style: ElevatedButton.styleFrom(
              backgroundColor: _kPetButterBg,
              foregroundColor: _kPetButterText,
              elevation: 0,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFamilyCard(PetProfile pet) {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 3),
      padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 11),
      decoration: BoxDecoration(
        color: _petTokens.cardTintColor,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: _petTokens.borderColor),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [_petTokens.cardTintColor, _petTokens.cardTintStrongColor],
        ),
        boxShadow: AppLayoutTokens.luxuryCardShadow,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          // 상단 행: 슬림 아바타 + 이름/품종/함께한 일수 + 수정/추가 버튼
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: _kPetButterSoft,
                  border: Border.all(color: _kPetButterBg, width: 1.5),
                ),
                child: ClipOval(
                  child: () {
                    final avatarProvider =
                        getPetAvatarImageProvider(pet.photoUrl);
                    if (avatarProvider == null) {
                      return Center(
                        child: Text(
                          pet.icon,
                          style: const TextStyle(fontSize: 24),
                        ),
                      );
                    }
                    return Image(
                      image: avatarProvider,
                      fit: BoxFit.cover,
                      errorBuilder: (_, __, ___) => Center(
                        child: Text(
                          pet.icon,
                          style: const TextStyle(fontSize: 24),
                        ),
                      ),
                    );
                  }(),
                ),
              ),
              const SizedBox(width: 11),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            pet.name,
                            style: AppTypography.heading2.copyWith(
                              fontSize: 15.5,
                              fontWeight: FontWeight.w800,
                              color: AppColors.protoHeading,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        const SizedBox(width: 6),
                        Flexible(
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 1.5,
                            ),
                            decoration: BoxDecoration(
                              color: AppColors.surfaceMuted,
                              borderRadius: BorderRadius.circular(5),
                            ),
                            child: Text(
                              pet.species.isNotEmpty ? pet.species : '반려동물',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w600,
                                color: AppColors.protoCardText,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 7,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: _kPetButterSoft,
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(
                          color: _kPetButterBorder.withValues(alpha: 0.7),
                        ),
                      ),
                      child: Text(
                        '함께한 지 D+${pet.daysTogether}일째',
                        style: TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w700,
                          color: _kPetButterText,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 6),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  InkWell(
                    onTap: () => widget.onEditPet?.call(pet),
                    borderRadius: BorderRadius.circular(20),
                    child: Container(
                      padding: const EdgeInsets.all(5.5),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        shape: BoxShape.circle,
                        border: Border.all(color: AppColors.border),
                      ),
                      child: const Icon(
                        Icons.edit_rounded,
                        size: 13,
                        color: AppColors.protoSubtitle,
                      ),
                    ),
                  ),
                  const SizedBox(width: 5),
                  InkWell(
                    onTap: widget.onAddNewPet,
                    borderRadius: BorderRadius.circular(20),
                    child: Container(
                      padding: const EdgeInsets.all(5.5),
                      decoration: BoxDecoration(
                        color: _kPetButterBg,
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        Icons.add_rounded,
                        size: 13,
                        color: _kPetButterText,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 8),
          const Divider(height: 1, color: Color(0xFFF3ECE0)),
          const SizedBox(height: 7),

          // 하단 행: 나이 & 생일 D-Day (+ 성격 한 줄)
          Row(
            children: [
              const Icon(
                Icons.cake_outlined,
                size: 12,
                color: AppColors.protoSubtitle,
              ),
              const SizedBox(width: 4),
              Flexible(
                child: Text(
                  pet.formattedAge,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 11,
                    color: AppColors.protoCardText,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              if (pet.nextBirthdayDDayLabel != null) ...[
                const SizedBox(width: 6),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 5.5, vertical: 1.5),
                  decoration: BoxDecoration(
                    color: _petTokens.subTones.milkRose.background,
                    borderRadius: BorderRadius.circular(5),
                  ),
                  child: Text(
                    '생일 ${pet.nextBirthdayDDayLabel}',
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                      color: _petTokens.subTones.milkRose.foreground,
                    ),
                  ),
                ),
              ],
              if (pet.personality.isNotEmpty) ...[
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    pet.personality,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.right,
                    style: const TextStyle(
                      fontSize: 10.5,
                      color: AppColors.protoSubtitle,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}
