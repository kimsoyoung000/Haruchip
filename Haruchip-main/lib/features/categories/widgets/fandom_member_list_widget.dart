import 'dart:io';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../../../core/theme/category_theme_repository.dart';
import '../../../core/theme/category_theme_tokens.dart';
import '../../../design_system/app_spacing.dart';
import '../../../design_system/app_touch_target.dart';
import '../../../design_system/app_typography.dart';
import '../../../design_system/colors.dart';
import '../../../design_system/layout_tokens.dart';
import '../../../services/api/protected_image.dart';
import '../../../shared/widgets/app_modal_bottom_sheet.dart';
import '../../shared/widgets/common_date_time_picker.dart';
import '../data/fandom_catalog_repository.dart';
import '../models/fandom_catalog_spec.dart';
import '../models/fandom_profile.dart';

/// 덕질 전역 테마 토큰 동적 게터
CategoryThemeTokens get _fandomTokens =>
    CategoryThemeRegistry.instance.activeTokensForKey('fandom');
Color get _kPastelLavenderBg => _fandomTokens.borderAndBadgeColor;
Color get _kPastelLavenderBorder => _fandomTokens.borderColor;
Color get _kPastelLavenderText => _fandomTokens.accentTextColor;
const Color _kSilverWhiteBg = Color(0xFFF8F9FA);
const Color _kSilverBorder = Color(0xFFE5E7EB);

/// 멤버 추가/수정 시트 공용 진입점
Future<void> showFandomMemberEditSheet(
  BuildContext context, {
  FandomMember? existingMember,
  String? initialName,
  required ValueChanged<FandomMember> onSave,
  VoidCallback? onDelete,
}) {
  return showAppModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (ctx) => _MemberEditSheet(
      member: existingMember,
      initialName: initialName,
      onSave: onSave,
      onDelete: onDelete,
    ),
  );
}

/// 덕질 멤버 프로필 & 생일 D-Day 초슬림 가로 스크롤 목록 위젯 (멤버 검색 + 직접 추가 지원)
class FandomMemberListWidget extends StatefulWidget {
  const FandomMemberListWidget({
    super.key,
    required this.members,
    required this.onMembersChanged,
    this.groupId,
    this.catalogRepository,
    this.themeTokens,
  });

  final List<FandomMember> members;
  final ValueChanged<List<FandomMember>> onMembersChanged;

  /// 현재 연결된 카탈로그 그룹 ID (있으면 멤버 검색 시 카탈로그 추천 연동)
  final String? groupId;

  /// 테스트/DI 주입용 카탈로그 저장소 (미지정 시 전역 레지스트리 사용)
  final FandomCatalogRepository? catalogRepository;

  /// 현재 덕질 카테고리 인스턴스의 3단계 테마 토큰
  final CategoryThemeTokens? themeTokens;

  @override
  State<FandomMemberListWidget> createState() => _FandomMemberListWidgetState();
}

class _FandomMemberListWidgetState extends State<FandomMemberListWidget> {
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';

  FandomCatalogRepository get _repo =>
      widget.catalogRepository ?? FandomCatalogRegistry.instance.repository;

  CategoryThemeTokens get _tokens => widget.themeTokens ?? _fandomTokens;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  List<FandomMember> get _sortedMembers {
    final list = List<FandomMember>.from(widget.members);
    list.sort((a, b) {
      final rankComp = a.biasRank.priority.compareTo(b.biasRank.priority);
      if (rankComp != 0) return rankComp;
      return a.birthDate.compareTo(b.birthDate);
    });
    return list;
  }

  bool _memberMatchesQuery(FandomMember member, String rawQuery) {
    final trimmed = rawQuery.trim();
    if (trimmed.isEmpty) return true;
    final norm = normalizeFandomSearchToken(trimmed);
    if (norm.isEmpty) return true;
    final lower = trimmed.toLowerCase();
    return member.name.toLowerCase().contains(lower) ||
        normalizeFandomSearchToken(member.name).contains(norm) ||
        member.position.toLowerCase().contains(lower);
  }

  void _openAddOrEditMemberSheet({
    FandomMember? existingMember,
    String? initialName,
  }) {
    showFandomMemberEditSheet(
      context,
      existingMember: existingMember,
      initialName: initialName,
      onSave: (savedMember) {
        final list = List<FandomMember>.from(widget.members);
        if (existingMember != null) {
          final idx = list.indexWhere((m) => m.id == existingMember.id);
          if (idx != -1) {
            list[idx] = savedMember;
          }
        } else {
          list.add(savedMember);
          if (widget.groupId != null && widget.groupId!.trim().isNotEmpty) {
            _repo.registerCustomMember(
              widget.groupId!,
              FandomMemberSpec(
                id: savedMember.id,
                nameKo: savedMember.name,
                birthDate: savedMember.birthDate,
                position: savedMember.position,
                emoji: savedMember.emoji,
              ),
            );
          }
        }
        widget.onMembersChanged(list);
        if (_searchQuery.isNotEmpty) {
          setState(() {
            _searchController.clear();
            _searchQuery = '';
          });
        }
      },
      onDelete: existingMember != null
          ? () {
              final list = List<FandomMember>.from(widget.members)
                ..removeWhere((m) => m.id == existingMember.id);
              widget.onMembersChanged(list);
            }
          : null,
    );
  }

  void _addCatalogMember(FandomMemberSpec spec) {
    final list = List<FandomMember>.from(widget.members);
    final newMember = spec.toFandomMember(
      idOverride:
          'member_${spec.id}_${DateTime.now().microsecondsSinceEpoch}',
      biasRank: list.isEmpty ? BiasRank.first : BiasRank.member,
    );
    list.add(newMember);
    widget.onMembersChanged(list);
    setState(() {
      _searchController.clear();
      _searchQuery = '';
    });
  }

  @override
  Widget build(BuildContext context) {
    final tokens = _tokens;
    final badgeBg = tokens.borderAndBadgeColor;
    final badgeBorder = tokens.borderColor;
    final badgeText = tokens.accentTextColor;
    final sorted = _sortedMembers;
    final trimmedQuery = _searchQuery.trim();
    final isSearching = trimmedQuery.isNotEmpty;

    final filteredMembers = isSearching
        ? sorted.where((m) => _memberMatchesQuery(m, trimmedQuery)).toList()
        : sorted;

    // 검색 중일 때 아직 등록되지 않은 카탈로그 멤버 후보 조회
    final existingNormNames = sorted
        .map((m) => normalizeFandomSearchToken(m.name))
        .toSet();
    final catalogSuggestions = isSearching
        ? _repo
            .searchMembers(trimmedQuery, groupId: widget.groupId)
            .where(
              (hit) => !existingNormNames
                  .contains(normalizeFandomSearchToken(hit.member.displayName)),
            )
            .take(6)
            .toList(growable: false)
        : const <({FandomGroupSpec group, FandomMemberSpec member})>[];

    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: AppSpacing.sm,
      ),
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
                padding:
                    const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
                decoration: BoxDecoration(
                  color: badgeBg,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  '${sorted.length}명',
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w700,
                    color: badgeText,
                  ),
                ),
              ),
              const SizedBox(width: 6),
              InkWell(
                key: const Key('fandom_add_member_btn'),
                onTap: () => _openAddOrEditMemberSheet(),
                borderRadius: BorderRadius.circular(8),
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: badgeBg,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.add_rounded,
                        size: 13,
                        color: badgeText,
                      ),
                      const SizedBox(width: 2),
                      Text(
                        '추가',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: badgeText,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),

          // 컴팩트 멤버 검색창 (검색 결과 없으면 즉시 직접 추가 유도)
          SizedBox(
            height: 36,
            child: TextField(
              key: const Key('fandom_member_search_input'),
              controller: _searchController,
              style: AppTypography.label.copyWith(
                color: AppColors.protoHeading,
                fontWeight: FontWeight.w500,
              ),
              decoration: InputDecoration(
                hintText: '멤버 검색 (예: 수빈, 카리나)',
                hintStyle: AppTypography.label.copyWith(
                  color: AppColors.protoSubtitle,
                ),
                prefixIcon: Icon(
                  Icons.search_rounded,
                  size: 16,
                  color: tokens.accentTextColor,
                ),
                prefixIconConstraints: const BoxConstraints(
                  minWidth: 32,
                  minHeight: 32,
                ),
                suffixIcon: isSearching
                    ? IconButton(
                        icon: const Icon(
                          Icons.close_rounded,
                          size: 15,
                          color: AppColors.protoSubtitle,
                        ),
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(
                          minWidth: 32,
                          minHeight: 32,
                        ),
                        onPressed: () {
                          setState(() {
                            _searchController.clear();
                            _searchQuery = '';
                          });
                        },
                      )
                    : null,
                isDense: true,
                filled: true,
                fillColor: _kSilverWhiteBg,
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.sm,
                  vertical: 6,
                ),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(10),
                  borderSide: const BorderSide(color: _kSilverBorder),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(10),
                  borderSide: const BorderSide(color: _kSilverBorder),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(10),
                  borderSide: BorderSide(
                    color: tokens.accentColor,
                    width: 1.2,
                  ),
                ),
              ),
              onChanged: (value) => setState(() => _searchQuery = value),
            ),
          ),
          const SizedBox(height: AppSpacing.sm),

          if (filteredMembers.isEmpty && !isSearching)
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
                  const SizedBox(width: AppSpacing.sm),
                  InkWell(
                    onTap: () => _openAddOrEditMemberSheet(),
                    borderRadius: BorderRadius.circular(8),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 9,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: badgeBg,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: badgeBorder),
                      ),
                      child: Text(
                        '멤버 등록',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: badgeText,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            )
          else if (filteredMembers.isEmpty && isSearching)
            _buildEmptySearchState(
              context,
              query: trimmedQuery,
              tokens: tokens,
              catalogSuggestions: catalogSuggestions,
            )
          else
            SizedBox(
              height: 98,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                clipBehavior: Clip.none,
                itemCount: filteredMembers.length,
                separatorBuilder: (_, __) => const SizedBox(width: 7),
                itemBuilder: (ctx, idx) =>
                    _buildMemberCard(context, filteredMembers[idx]),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildEmptySearchState(
    BuildContext context, {
    required String query,
    required CategoryThemeTokens tokens,
    required List<({FandomGroupSpec group, FandomMemberSpec member})>
        catalogSuggestions,
  }) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: tokens.cardTintColor,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: tokens.borderColor),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (catalogSuggestions.isNotEmpty) ...[
            Text(
              '카탈로그에서 바로 추가',
              style: AppTypography.micro.copyWith(
                fontWeight: FontWeight.w700,
                color: tokens.accentTextColor,
              ),
            ),
            const SizedBox(height: AppSpacing.xs),
            Wrap(
              spacing: AppSpacing.xs,
              runSpacing: AppSpacing.xs,
              children: catalogSuggestions.map((hit) {
                return InkWell(
                  onTap: () => _addCatalogMember(hit.member),
                  borderRadius: BorderRadius.circular(999),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.sm,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.cleanWhiteBg,
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(color: tokens.borderColor),
                    ),
                    child: Text(
                      '+ ${hit.member.emoji} ${hit.member.displayName}',
                      style: AppTypography.label.copyWith(
                        fontWeight: FontWeight.w700,
                        color: AppColors.protoHeading,
                      ),
                    ),
                  ),
                );
              }).toList(),
            ),
            const SizedBox(height: AppSpacing.sm),
          ],
          Text(
            '찾는 그룹/멤버가 없나요?',
            style: AppTypography.label.copyWith(
              color: AppColors.protoSubtitle,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: AppSpacing.xs),
          AppTouchTarget(
            minHeight: 40,
            onTap: () => _openAddOrEditMemberSheet(initialName: query),
            borderRadius: BorderRadius.circular(10),
            child: Container(
              key: const Key('fandom_member_direct_add_btn'),
              width: double.infinity,
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.md,
                vertical: AppSpacing.sm,
              ),
              decoration: BoxDecoration(
                color: tokens.accentColor,
                borderRadius: BorderRadius.circular(10),
              ),
              alignment: Alignment.center,
              child: Text(
                "+ '$query' 직접 추가",
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTypography.label.copyWith(
                  color: tokens.onAccentColor,
                  fontWeight: FontWeight.w700,
                ),
              ),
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

    final tokens = _tokens;
    final (badgeBg, badgeText) = switch (member.biasRank) {
      BiasRank.first => (
          tokens.subTones.milkButter.background,
          tokens.subTones.milkButter.foreground,
        ),
      BiasRank.second => (
          tokens.subTones.milkRose.background,
          tokens.subTones.milkRose.foreground,
        ),
      BiasRank.third => (tokens.borderAndBadgeColor, tokens.accentTextColor),
      BiasRank.member => (const Color(0xFFF1F5F9), const Color(0xFF64748B)),
    };

    return InkWell(
      onTap: () => _openAddOrEditMemberSheet(existingMember: member),
      borderRadius: BorderRadius.circular(13),
      child: Container(
        width: 78,
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
        decoration: BoxDecoration(
          color: isBirthdayToday
              ? tokens.subTones.milkButter.background
              : _kSilverWhiteBg,
          borderRadius: BorderRadius.circular(13),
          border: Border.all(
            color: isBirthdayToday
                ? tokens.subTones.milkButter.dot.withValues(alpha: 0.75)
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
                      ? tokens.subTones.milkButter.dot.withValues(alpha: 0.5)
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
                    ? tokens.subTones.milkButter.foreground
                    : tokens.accentTextColor,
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
    this.initialName,
    required this.onSave,
    this.onDelete,
  });

  final FandomMember? member;
  final String? initialName;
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
    _nameController = TextEditingController(
      text: widget.member?.name ?? widget.initialName ?? '',
    );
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
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.lg,
          AppSpacing.md,
          AppSpacing.lg,
          AppSpacing.xl,
        ),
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
                    style: AppTypography.cardTitle.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  if (widget.onDelete != null)
                    AppTouchTarget(
                      minWidth: 40,
                      minHeight: 40,
                      onTap: () {
                        widget.onDelete!();
                        Navigator.pop(context);
                      },
                      child: Icon(
                        Icons.delete_outline_rounded,
                        color: _fandomTokens.subTones.statusDanger.foreground,
                        size: 20,
                      ),
                    ),
                ],
              ),
              const SizedBox(height: AppSpacing.sm),

              // 1. 순위 선택 (최애/차애/삼애/멤버)
              Text(
                '순위',
                style: AppTypography.label.copyWith(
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
              const SizedBox(height: AppSpacing.md),

              // 2. 동물/기본 이모지 & 사진 선택
              Text(
                '대표 이모지 / 사진',
                style: AppTypography.label.copyWith(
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
              const SizedBox(height: AppSpacing.md),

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
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.md,
                    vertical: 10,
                  ),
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
              const SizedBox(height: AppSpacing.sm),

              // 4. 생일
              InkWell(
                onTap: _showDatePicker,
                borderRadius: BorderRadius.circular(11),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.md,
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
              const SizedBox(height: AppSpacing.md),

              SizedBox(
                width: double.infinity,
                height: 44,
                child: ElevatedButton(
                  key: const Key('fandom_member_save_btn'),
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
                      position: widget.member?.position ?? '',
                      memo: widget.member?.memo ?? '',
                      biasRank: _biasRank,
                    );
                    widget.onSave(member);
                    Navigator.pop(context);
                  },
                  child: const Text(
                    '저장하기',
                    style:
                        TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5),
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
