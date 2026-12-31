import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/icons/haruchip_icon_picker.dart';
import '../../../core/icons/haruchip_icon_viewer.dart';
import '../../../core/security/input_sanitizer.dart';
import '../../../design_system/app_spacing.dart';
import '../../../design_system/colors.dart';
import '../../../design_system/typography.dart';
import '../../categories/models/category.dart';
import '../../categories/providers/category_provider.dart';
import '../../categories/widgets/unified_category_create_sheet.dart';
import '../../friends/models/battle_tag_user.dart';
import '../../friends/providers/friend_system_provider.dart';
import '../../shared/widgets/inline_friend_invite_sheet.dart';
import '../models/schedule_room.dart';
import '../providers/schedule_room_provider.dart';

/// 새 모임 만들기 다이얼로그
Future<ScheduleRoom?> showCreateRoomDialog(BuildContext context, [WidgetRef? ref]) {
  return showDialog<ScheduleRoom>(
    context: context,
    builder: (ctx) => const _CreateRoomDialog(),
  );
}

class _CreateRoomDialog extends ConsumerStatefulWidget {
  const _CreateRoomDialog();

  @override
  ConsumerState<_CreateRoomDialog> createState() => _CreateRoomDialogState();
}

class _CreateRoomDialogState extends ConsumerState<_CreateRoomDialog> {
  final _nameController = TextEditingController();
  final _descController = TextEditingController();
  final _nicknameController = TextEditingController(text: '하루');
  final _customCategoryController = TextEditingController();

  String _selectedEmoji = 'simple_chick';
  String _selectedColor = kPreset50PastelColors[0];
  String _selectedCategory = '동창/동문';
  bool _isCustomCategory = false;
  Category? _linkedCategory;
  bool _useCustomRoomProfile = false; // false: 기본 하루칩 프로필, true: 이 모임 전용 프로필
  List<BattleTagUser> _invitedFriends = const [];

  static const List<String> _categories = [
    '동창/동문',
    '스터디',
    '프로젝트',
    '운동',
    '취미',
    '가족',
    '여행',
    '친목',
  ];

  @override
  void dispose() {
    _nameController.dispose();
    _descController.dispose();
    _nicknameController.dispose();
    _customCategoryController.dispose();
    super.dispose();
  }

  bool _submitting = false;

  Future<void> _handleCreate() async {
    if (_submitting) return;
    final name = HaruInputSanitizer.sanitizeText(_nameController.text);
    if (name.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('⚠️ 모임 방 이름을 입력해주세요.')),
      );
      return;
    }

    final rawCategory = _linkedCategory != null
        ? _linkedCategory!.name
        : (_isCustomCategory
            ? (HaruInputSanitizer.sanitizeText(_customCategoryController.text)
                    .isNotEmpty
                ? HaruInputSanitizer.sanitizeText(_customCategoryController.text)
                : '기타 모임')
            : _selectedCategory);
    final resolvedCategory =
        rawCategory.length > 20 ? rawCategory.substring(0, 20) : rawCategory;

    final myBattleProfile = ref.read(friendSystemProvider).myProfile;
    final nickname = _useCustomRoomProfile
        ? (HaruInputSanitizer.sanitizeText(_nicknameController.text).isEmpty
            ? myBattleProfile.nickname
            : HaruInputSanitizer.sanitizeText(_nicknameController.text))
        : myBattleProfile.nickname;
    final profileIcon =
        _useCustomRoomProfile ? _selectedEmoji : myBattleProfile.avatarIcon;

    // 멤버 구분은 계정 uid로 (닉네임은 표시용 이름일 뿐)
    final host = RoomMember(
      uid: ref.read(currentUserProfileProvider).uid,
      name: nickname,
      icon: profileIcon,
      colorHex: _selectedColor,
      isHost: true,
      usesCustomProfile: _useCustomRoomProfile,
    );

    setState(() => _submitting = true);
    try {
      final newRoom = await ref
          .read(scheduleRoomsProvider.notifier)
          .createRoomSynced(
            name: name,
            description: _descController.text.trim().isNotEmpty
                ? _descController.text.trim()
                : null,
            categoryTag: resolvedCategory,
            hostMember: host,
          );
      if (_linkedCategory != null) {
        final cats = ref.read(categoryListProvider);
        final matched = cats.where((c) => c.id == _linkedCategory!.id);
        final target = matched.isNotEmpty ? matched.first : _linkedCategory!;
        final meta = Map<String, dynamic>.from(target.metadata ?? const {});
        meta['linkedRoomId'] = newRoom.id;
        ref
            .read(categoryListProvider.notifier)
            .updateCategory(target.copyWith(metadata: meta));
      }
      if (_invitedFriends.isNotEmpty) {
        ref
            .read(scheduleRoomsProvider.notifier)
            .sendRoomInvitations(newRoom.id, _invitedFriends);
      }
      if (!mounted) return;
      Navigator.of(context).pop(newRoom);
    } catch (e) {
      if (!mounted) return;
      setState(() => _submitting = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            '❌ 방을 만들지 못했어요. 로그인·네트워크·보안 규칙을 확인해주세요. ($e)',
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: Colors.white,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Text(
                    '새 모임 만들기',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTypography.heading2.copyWith(
                      color: AppColors.protoHeading,
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.close, size: 20, color: Colors.grey),
                  onPressed: () => Navigator.of(context).pop(),
                ),
              ],
            ),
            const SizedBox(height: 14),

            // 1. 모임 이름
            const Text(
              '모임 이름',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.bold,
                color: Color(0xFF334155),
              ),
            ),
            const SizedBox(height: 6),
            TextField(
              controller: _nameController,
              maxLength: 50,
              inputFormatters: [HaruInputSanitizer.safeTextInputFormatter],
              decoration: InputDecoration(
                counterText: '',
                hintText: '모임명을 입력해 주세요',
                hintStyle: const TextStyle(
                  fontSize: 13,
                  color: Color(0xFF94A3B8),
                ),
                filled: true,
                fillColor: const Color(0xFFF8FAFC),
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 12,
                ),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: const BorderSide(
                    color: AppColors.chipGoldOutline,
                    width: 1.5,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 14),

            // 2. 모임 분류 (확장된 프리셋 + 직접 입력)
            const Text(
              '모임 분류',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.bold,
                color: Color(0xFF334155),
              ),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final cat in _categories)
                  _buildCategoryChip(
                    label: cat,
                    selected: !_isCustomCategory &&
                        _linkedCategory == null &&
                        _selectedCategory == cat,
                    onTap: () => setState(() {
                      _linkedCategory = null;
                      _isCustomCategory = false;
                      _selectedCategory = cat;
                    }),
                  ),
                _buildCategoryChip(
                  label: '목적 직접선택',
                  selected: _isCustomCategory && _linkedCategory == null,
                  onTap: () => setState(() {
                    _linkedCategory = null;
                    _isCustomCategory = true;
                  }),
                ),
                _buildCategoryChip(
                  label: _linkedCategory != null
                      ? '연결됨: ${_linkedCategory!.name}'
                      : '+ 내 카테고리 연결/추가',
                  selected: _linkedCategory != null,
                  onTap: () async {
                    final res = await showUnifiedCategoryCreateSheet(
                      context,
                      creationContext: CategoryCreationContext.groupRoom,
                      initialCategoryId: _linkedCategory?.id,
                    );
                    if (res != null && mounted) {
                      setState(() {
                        _linkedCategory = res.category;
                        _isCustomCategory = false;
                      });
                    }
                  },
                ),
              ],
            ),
            if (_isCustomCategory) ...[
              const SizedBox(height: 8),
              TextField(
                controller: _customCategoryController,
                maxLength: 20,
                inputFormatters: [HaruInputSanitizer.safeTextInputFormatter],
                autofocus: true,
                decoration: InputDecoration(
                  counterText: '',
                  hintText: '원하는 모임 분류명을 입력해 주세요 (예: 북클럽, 러닝크루)',
                  hintStyle: const TextStyle(
                    fontSize: 12.5,
                    color: Color(0xFF94A3B8),
                  ),
                  filled: true,
                  fillColor: const Color(0xFFFFFBF0),
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                    borderSide: const BorderSide(
                      color: AppColors.chipGoldOutline,
                    ),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                    borderSide: const BorderSide(
                      color: AppColors.chipGoldOutline,
                    ),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                    borderSide: const BorderSide(
                      color: AppColors.chipGoldOutline,
                      width: 1.6,
                    ),
                  ),
                ),
              ),
            ],
            const SizedBox(height: 14),

            // 3. 내 프로필 설정 (기본 하루칩 프로필 vs 이 모임 전용 프로필 멀티 프로필)
            const Text(
              '내 모임 프로필 설정',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.bold,
                color: Color(0xFF334155),
              ),
            ),
            const SizedBox(height: 6),
            Row(
              children: [
                Expanded(
                  child: _buildCategoryChip(
                    label: '기본 하루칩 프로필 사용',
                    selected: !_useCustomRoomProfile,
                    onTap: () => setState(() => _useCustomRoomProfile = false),
                  ),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: _buildCategoryChip(
                    label: '이 모임 전용 프로필 만들기',
                    selected: _useCustomRoomProfile,
                    onTap: () => setState(() => _useCustomRoomProfile = true),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            if (_useCustomRoomProfile)
            Row(
              children: [
                InkWell(
                  onTap: () async {
                    final picked = await showHaruChipIconPicker(
                      context,
                      initialIconKey: _selectedEmoji,
                      title: '모임 프로필 아이콘 선택',
                    );
                    if (picked != null && mounted) {
                      setState(() => _selectedEmoji = picked);
                    }
                  },
                  borderRadius: BorderRadius.circular(12),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: Color(
                        int.parse('0xFF${_selectedColor.replaceAll('#', '')}'),
                      ),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: Colors.black12),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        HaruChipIconViewer(
                          iconKey: _selectedEmoji,
                          size: 24,
                          circular: true,
                        ),
                        const SizedBox(width: 4),
                        const Icon(
                          Icons.keyboard_arrow_down_rounded,
                          size: 16,
                          color: Color(0xFF334155),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: TextField(
                    controller: _nicknameController,
                    maxLength: 20,
                    decoration: InputDecoration(
                      counterText: '',
                      hintText: '내 닉네임 입력',
                      hintStyle: const TextStyle(
                        fontSize: 13,
                        color: Color(0xFF94A3B8),
                      ),
                      filled: true,
                      fillColor: const Color(0xFFF8FAFC),
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 10,
                      ),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),

            // 파스텔 50색 팔레트 프리뷰
            const Text(
              '공유 캘린더 전용 1인 1색상',
              style: TextStyle(fontSize: 11, color: Color(0xFF64748B)),
            ),
            const SizedBox(height: 6),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: kPreset50PastelColors.take(18).map((hex) {
                final isSel = _selectedColor == hex;
                final col = Color(int.parse('0xFF${hex.replaceAll('#', '')}'));
                return GestureDetector(
                  onTap: () => setState(() => _selectedColor = hex),
                  child: Container(
                    width: 28,
                    height: 28,
                    decoration: BoxDecoration(
                      color: col,
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: isSel
                            ? AppColors.chipYellowText
                            : Colors.black12,
                        width: isSel ? 2.2 : 1,
                      ),
                    ),
                    child: isSel
                        ? const Icon(
                            Icons.check,
                            size: 14,
                            color: AppColors.chipYellowText,
                          )
                        : null,
                  ),
                );
              }).toList(),
            ),
            const SizedBox(height: 16),

            // 4. 함께할 친구 인라인 다중 초대 (선택) — 좁은 다이얼로그·1.3x 배율에서 자연 줄바꿈
            SizedBox(
              width: double.infinity,
              child: Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: AppSpacing.sm,
                runSpacing: AppSpacing.xs,
                children: [
                  Text(
                    '함께할 친구 초대 (선택)',
                    style: AppTypography.body.copyWith(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: const Color(0xFF334155),
                    ),
                  ),
                  TextButton.icon(
                    key: const Key('create_room_invite_friends_btn'),
                    onPressed: () async {
                      final picked = await showInlineFriendInviteSheet(
                        context,
                        title: '모임에 초대할 친구 선택',
                        subtitle:
                            '여러 명을 한 번에 선택하거나 닉네임#태그로 새 친구를 추가하세요.',
                        allowMultiSelect: true,
                        initialSelected: _invitedFriends,
                        multiSubmitLabelPrefix: '초대 목록에 담기',
                      );
                      if (picked != null && mounted) {
                        setState(() => _invitedFriends = picked);
                      }
                    },
                    icon: const Icon(Icons.person_add_alt_1_rounded, size: 15),
                    label: Text(
                      _invitedFriends.isEmpty
                          ? '친구 검색 · 추가'
                          : '편집 (${_invitedFriends.length}명)',
                      style: AppTypography.label.copyWith(
                        fontWeight: FontWeight.w800,
                        color: AppColors.chipYellowText,
                      ),
                    ),
                    style: TextButton.styleFrom(
                      foregroundColor: AppColors.chipYellowText,
                      backgroundColor: AppColors.chipYellowBg,
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.sm + 2,
                        vertical: AppSpacing.xs + 2,
                      ),
                      minimumSize: const Size(0, 34),
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(9),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            if (_invitedFriends.isNotEmpty) ...[
              const SizedBox(height: 8),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final f in _invitedFriends)
                    InputChip(
                      label: Text(
                        f.fullHandle,
                        style: const TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          color: AppColors.chipYellowText,
                        ),
                      ),
                      backgroundColor: AppColors.chipYellowBg,
                      deleteIconColor: AppColors.chipYellowText,
                      side: const BorderSide(color: AppColors.chipGoldOutline),
                      visualDensity: VisualDensity.compact,
                      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      onDeleted: () => setState(() {
                        _invitedFriends = _invitedFriends
                            .where((u) => u.uid != f.uid)
                            .toList(growable: false);
                      }),
                    ),
                ],
              ),
            ],
            const SizedBox(height: 20),

            // 생성 버튼 (하루칩 시그니처 웜 파스텔 옐로우 #FFE699 + 다크 브라운 #3A2E1A)
            SizedBox(
              width: double.infinity,
              height: 48,
              child: ElevatedButton(
                onPressed: _handleCreate,
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.chipYellowBg,
                  foregroundColor: AppColors.chipYellowText,
                  overlayColor: const Color(0xFFF7D779),
                  elevation: 0,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                child: const Text(
                  '모임 방 개설하기',
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCategoryChip({
    required String label,
    required bool selected,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 140),
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
        decoration: BoxDecoration(
          color: selected ? AppColors.chipYellowBg : const Color(0xFFF3F4F6),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: selected ? AppColors.chipGoldOutline : Colors.transparent,
            width: 1.4,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 12,
            fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
            color: selected ? AppColors.chipYellowText : const Color(0xFF4B5563),
          ),
        ),
      ),
    );
  }
}
