import '../../../services/api/protected_image.dart';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../../../core/theme/category_theme_repository.dart';
import '../../../core/theme/category_theme_tokens.dart';
import '../../../design_system/colors.dart';
import '../../../design_system/layout_tokens.dart';
import '../../shared/widgets/common_date_time_picker.dart';
import '../models/fandom_profile.dart';
import '../../../shared/widgets/app_modal_bottom_sheet.dart';

/// 덕질 전역 테마 토큰 동적 게터
CategoryThemeTokens get _fandomTokens =>
    CategoryThemeRegistry.instance.activeTokensForKey('fandom');
Color get _kPastelLavenderBg => _fandomTokens.borderAndBadgeColor;
Color get _kPastelLavenderBorder => _fandomTokens.borderColor;
Color get _kPastelLavenderText => _fandomTokens.accentTextColor;
Color get _kSoftGoldHighlightBg => _fandomTokens.subTones.milkButter.background;
Color get _kSoftGoldHighlightBorder => _fandomTokens.subTones.milkButter.dot;
const Color _kSilverWhiteBg = Color(0xFFF8F9FA);
const Color _kSilverBorder = Color(0xFFE5E7EB);

/// 덕질 멤버 프로필 & 생일 D-Day 초슬림 가로 스크롤 목록 위젯
class FandomMemberListWidget extends StatelessWidget {
  const FandomMemberListWidget({
    super.key,
    required this.members,
    required this.onMembersChanged,
  });

  final List<FandomMember> members;
  final ValueChanged<List<FandomMember>> onMembersChanged;

  List<FandomMember> get _sortedMembers {
    final list = List<FandomMember>.from(members);
    list.sort((a, b) {
      final rankComp = a.biasRank.priority.compareTo(b.biasRank.priority);
      if (rankComp != 0) return rankComp;
      return a.birthDate.compareTo(b.birthDate);
    });
    return list;
  }

  void _showAddOrEditMemberDialog(
    BuildContext context, {
    FandomMember? existingMember,
  }) {
    showAppModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => _MemberEditSheet(
        member: existingMember,
        onSave: (savedMember) {
          final list = List<FandomMember>.from(members);
          if (existingMember != null) {
            final idx = list.indexWhere((m) => m.id == existingMember.id);
            if (idx != -1) {
              list[idx] = savedMember;
            }
          } else {
            list.add(savedMember);
          }
          onMembersChanged(list);
        },
        onDelete: existingMember != null
            ? () {
                final list = List<FandomMember>.from(members)
                  ..removeWhere((m) => m.id == existingMember.id);
                onMembersChanged(list);
              }
            : null,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final sorted = _sortedMembers;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: AppColors.cleanWhiteBg,
        borderRadius: BorderRadius.circular(16),
        boxShadow: AppLayoutTokens.luxuryCardShadow,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 슬림 헤더 행
          Row(
            children: [
              const Expanded(
                child: Text(
                  '멤버 프로필 & 생일 D-Day',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                    color: AppColors.protoHeading,
                  ),
                ),
              ),
              const SizedBox(width: 6),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
                decoration: BoxDecoration(
                  color: _kPastelLavenderBg,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  '${sorted.length}명',
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w700,
                    color: _kPastelLavenderText,
                  ),
                ),
              ),
              const SizedBox(width: 6),
              InkWell(
                key: const Key('fandom_add_member_btn'),
                onTap: () => _showAddOrEditMemberDialog(context),
                borderRadius: BorderRadius.circular(8),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: _kPastelLavenderBg,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.add_rounded,
                        size: 13,
                        color: _kPastelLavenderText,
                      ),
                      SizedBox(width: 2),
                      Text(
                        '추가',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: _kPastelLavenderText,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),

          if (sorted.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 10),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Text(
                    '등록된 멤버가 없습니다',
                    style: TextStyle(
                      fontSize: 12,
                      color: AppColors.protoSubtitle,
                    ),
                  ),
                  const SizedBox(width: 8),
                  InkWell(
                    onTap: () => _showAddOrEditMemberDialog(context),
                    borderRadius: BorderRadius.circular(8),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 9,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: _kPastelLavenderBg,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: _kPastelLavenderBorder),
                      ),
                      child: Text(
                        '멤버 등록',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: _kPastelLavenderText,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            )
          else
            SizedBox(
              height: 98,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                clipBehavior: Clip.none,
                itemCount: sorted.length,
                separatorBuilder: (_, __) => const SizedBox(width: 7),
                itemBuilder: (ctx, idx) => _buildMemberCard(context, sorted[idx]),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildMemberCard(BuildContext context, FandomMember member) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    var nextBirthday =
        DateTime(now.year, member.birthDate.month, member.birthDate.day);
    if (nextBirthday.isBefore(today)) {
      nextBirthday =
          DateTime(now.year + 1, member.birthDate.month, member.birthDate.day);
    }
    final daysUntilBirthday = nextBirthday.difference(today).inDays;
    final isBirthdayToday = daysUntilBirthday == 0;

    final (badgeBg, badgeText) = switch (member.biasRank) {
      BiasRank.first => (
          _fandomTokens.subTones.milkButter.background,
          _fandomTokens.subTones.milkButter.foreground,
        ),
      BiasRank.second => (
          _fandomTokens.subTones.milkRose.background,
          _fandomTokens.subTones.milkRose.foreground,
        ),
      BiasRank.third => (_kPastelLavenderBg, _kPastelLavenderText),
      BiasRank.member => (const Color(0xFFF1F5F9), const Color(0xFF64748B)),
    };

    return InkWell(
      onTap: () => _showAddOrEditMemberDialog(context, existingMember: member),
      borderRadius: BorderRadius.circular(13),
      child: Container(
        width: 78,
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
        decoration: BoxDecoration(
          color: isBirthdayToday ? _kSoftGoldHighlightBg : _kSilverWhiteBg,
          borderRadius: BorderRadius.circular(13),
          border: Border.all(
            color: isBirthdayToday
                ? _kSoftGoldHighlightBorder.withValues(alpha: 0.75)
                : _kSilverBorder.withValues(alpha: 0.7),
            width: isBirthdayToday ? 1.4 : 0.9,
          ),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            // 마이크로 순위 칩 (최애/차애/삼애/멤버)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
              decoration: BoxDecoration(
                color: badgeBg,
                borderRadius: BorderRadius.circular(999),
              ),
              child: Text(
                member.biasRank.label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 8.5,
                  fontWeight: FontWeight.w700,
                  color: badgeText,
                  height: 1.1,
                ),
              ),
            ),
            const SizedBox(height: 4),

            // 컴팩트 이모지 / 프로필 아바타 (30dp)
            Container(
              width: 30,
              height: 30,
              decoration: BoxDecoration(
                color: Colors.white,
                shape: BoxShape.circle,
                border: Border.all(
                  color: isBirthdayToday
                      ? _kSoftGoldHighlightBorder.withValues(alpha: 0.5)
                      : _kSilverBorder,
                  width: 0.9,
                ),
              ),
              clipBehavior: Clip.antiAlias,
              child: member.photoUrl != null && member.photoUrl!.isNotEmpty
                  ? (member.photoUrl!.startsWith('http')
                      ? Image(
                          image: protectedNetworkImage(member.photoUrl!),
                          fit: BoxFit.cover,
                          errorBuilder: (_, __, ___) => Center(
                            child: Text(
                              member.emoji,
                              style: const TextStyle(fontSize: 15),
                            ),
                          ),
                        )
                      : Image.file(
                          File(member.photoUrl!),
                          fit: BoxFit.cover,
                          errorBuilder: (_, __, ___) => Center(
                            child: Text(
                              member.emoji,
                              style: const TextStyle(fontSize: 15),
                            ),
                          ),
                        ))
                  : Center(
                      child: Text(
                        member.emoji,
                        style: const TextStyle(fontSize: 15),
                      ),
                    ),
            ),
            const SizedBox(height: 4),

            // 멤버 이름
            Text(
              member.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                color: AppColors.protoHeading,
                height: 1.15,
              ),
            ),
            const SizedBox(height: 1),

            // 생일 D-Day
            Text(
              isBirthdayToday ? '오늘 생일' : 'D-$daysUntilBirthday',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 9.5,
                fontWeight: FontWeight.w700,
                color: isBirthdayToday
                    ? _fandomTokens.subTones.milkButter.foreground
                    : _kPastelLavenderText,
                height: 1.15,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// 심플 멤버 추가/수정 모달: [순위], [동물/기본 이모지/사진], [이름], [생일] 4개 필드만 유지
class _MemberEditSheet extends StatefulWidget {
  const _MemberEditSheet({
    this.member,
    required this.onSave,
    this.onDelete,
  });

  final FandomMember? member;
  final ValueChanged<FandomMember> onSave;
  final VoidCallback? onDelete;

  @override
  State<_MemberEditSheet> createState() => _MemberEditSheetState();
}

class _MemberEditSheetState extends State<_MemberEditSheet> {
  late TextEditingController _nameController;
  late DateTime _birthDate;
  late BiasRank _biasRank;
  late String _emoji;
  String? _photoUrl;
  final ImagePicker _picker = ImagePicker();

  static const List<String> _emojiPresets = [
    '🎤',
    '🐰',
    '🐱',
    '🐶',
    '🐻',
    '🦊',
    '⭐',
  ];

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController(text: widget.member?.name ?? '');
    _birthDate = widget.member?.birthDate ?? DateTime(2000, 1, 1);
    _biasRank = widget.member?.biasRank ?? BiasRank.member;
    _emoji = widget.member?.emoji ?? '🎤';
    _photoUrl = widget.member?.photoUrl;
  }

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  Future<void> _pickPhoto() async {
    try {
      final XFile? file = await _picker.pickImage(
        source: ImageSource.gallery,
        maxWidth: 512,
        maxHeight: 512,
      );
      if (file != null) {
        setState(() => _photoUrl = file.path);
      }
    } catch (_) {}
  }

  Future<void> _showDatePicker() async {
    final picked = await showCommonDatePickerModal(
      context,
      initialDate: _birthDate,
      firstDate: DateTime(1950, 1, 1),
      lastDate: DateTime.now(),
      title: '생일 선택',
    );
    if (picked != null && mounted) {
      setState(() => _birthDate = picked);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: Container(
        decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
        ),
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 18),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    widget.member != null ? '멤버 정보 수정' : '새 멤버 추가',
                    style: const TextStyle(
                      fontSize: 15.5,
                      fontWeight: FontWeight.w800,
                      color: AppColors.protoHeading,
                    ),
                  ),
                  if (widget.onDelete != null)
                    IconButton(
                      icon: Icon(
                        Icons.delete_outline_rounded,
                        color: _fandomTokens.subTones.statusDanger.foreground,
                        size: 19,
                      ),
                      padding: EdgeInsets.zero,
                      constraints:
                          const BoxConstraints(minWidth: 32, minHeight: 32),
                      onPressed: () {
                        widget.onDelete!();
                        Navigator.pop(context);
                      },
                    ),
                ],
              ),
              const SizedBox(height: 10),

              // 1. 순위 선택 (최애/차애/삼애/멤버)
              const Text(
                '순위',
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                  color: AppColors.protoSubtitle,
                ),
              ),
              const SizedBox(height: 6),
              Row(
                children: BiasRank.values.map((rank) {
                  final isSelected = _biasRank == rank;
                  return Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 2.5),
                      child: InkWell(
                        onTap: () => setState(() => _biasRank = rank),
                        borderRadius: BorderRadius.circular(9),
                        child: Container(
                          padding: const EdgeInsets.symmetric(vertical: 7),
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: isSelected
                                ? _kPastelLavenderBg
                                : _kSilverWhiteBg,
                            borderRadius: BorderRadius.circular(9),
                            border: Border.all(
                              color: isSelected
                                  ? _kPastelLavenderText
                                  : _kSilverBorder,
                              width: isSelected ? 1.3 : 1.0,
                            ),
                          ),
                          child: Text(
                            rank.shortLabel,
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: isSelected
                                  ? FontWeight.w800
                                  : FontWeight.w500,
                              color: isSelected
                                  ? _kPastelLavenderText
                                  : AppColors.protoSubtitle,
                            ),
                          ),
                        ),
                      ),
                    ),
                  );
                }).toList(),
              ),
              const SizedBox(height: 12),

              // 2. 동물/기본 이모지 & 사진 선택
              const Text(
                '대표 이모지 / 사진',
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                  color: AppColors.protoSubtitle,
                ),
              ),
              const SizedBox(height: 6),
              Row(
                children: [
                  GestureDetector(
                    onTap: _pickPhoto,
                    child: Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        color: _kPastelLavenderBg,
                        shape: BoxShape.circle,
                        border: Border.all(color: _kPastelLavenderBorder),
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: _photoUrl != null && _photoUrl!.isNotEmpty
                          ? Image.file(File(_photoUrl!), fit: BoxFit.cover)
                          : Center(
                              child: Text(
                                _emoji,
                                style: const TextStyle(fontSize: 20),
                              ),
                            ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Wrap(
                      spacing: 6,
                      runSpacing: 5,
                      children: _emojiPresets.map((e) {
                        final selected = _emoji == e && _photoUrl == null;
                        return InkWell(
                          onTap: () => setState(() {
                            _emoji = e;
                            _photoUrl = null;
                          }),
                          borderRadius: BorderRadius.circular(8),
                          child: Container(
                            padding: const EdgeInsets.all(5),
                            decoration: BoxDecoration(
                              color: selected
                                  ? _kPastelLavenderBg
                                  : _kSilverWhiteBg,
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(
                                color: selected
                                    ? _kPastelLavenderText
                                    : _kSilverBorder,
                              ),
                            ),
                            child: Text(e, style: const TextStyle(fontSize: 15)),
                          ),
                        );
                      }).toList(),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),

              // 3. 이름
              TextField(
                key: const Key('fandom_member_name_input'),
                controller: _nameController,
                style: const TextStyle(fontSize: 13),
                decoration: InputDecoration(
                  labelText: '이름 (예: 카리나, 정국)',
                  labelStyle: const TextStyle(fontSize: 12.5),
                  isDense: true,
                  filled: true,
                  fillColor: _kSilverWhiteBg,
                  contentPadding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(11),
                    borderSide: const BorderSide(color: _kSilverBorder),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(11),
                    borderSide: BorderSide(
                      color: _kPastelLavenderText,
                      width: 1.3,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 8),

              // 4. 생일
              InkWell(
                onTap: _showDatePicker,
                borderRadius: BorderRadius.circular(11),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 11,
                  ),
                  decoration: BoxDecoration(
                    color: _kSilverWhiteBg,
                    borderRadius: BorderRadius.circular(11),
                    border: Border.all(color: _kSilverBorder),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        '생일: ${_birthDate.year}년 ${_birthDate.month}월 ${_birthDate.day}일',
                        style: const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: AppColors.protoHeading,
                        ),
                      ),
                      Icon(
                        Icons.cake_outlined,
                        size: 16,
                        color: _kPastelLavenderText,
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 14),

              SizedBox(
                width: double.infinity,
                height: 44,
                child: ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: _kPastelLavenderBg,
                    foregroundColor: _kPastelLavenderText,
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(11),
                    ),
                  ),
                  onPressed: () {
                    final name = _nameController.text.trim();
                    if (name.isEmpty) return;

                    final member = FandomMember(
                      id: widget.member?.id ??
                          DateTime.now().millisecondsSinceEpoch.toString(),
                      name: name,
                      birthDate: _birthDate,
                      photoUrl: _photoUrl,
                      emoji: _emoji,
                      biasRank: _biasRank,
                    );
                    widget.onSave(member);
                    Navigator.pop(context);
                  },
                  child: const Text(
                    '저장하기',
                    style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
