import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/icons/haruchip_icon_picker.dart';
import '../../../core/icons/haruchip_icon_viewer.dart';
import '../../../core/theme/category_theme_tokens.dart';
import '../../../design_system/app_spacing.dart';
import '../../../design_system/app_typography.dart';
import '../../../shared/widgets/app_modal_bottom_sheet.dart';
import '../../calendar/models/calendar_event.dart';
import '../../calendar/widgets/themed_color_palette_sheet.dart';
import '../../onboarding/models/onboarding_category.dart';
import '../data/category_types.dart';
import '../models/category.dart';
import '../providers/category_provider.dart';

/// 공용 `새 카테고리 추가/연결` 시트 호출 맥락
enum CategoryCreationContext {
  /// 캘린더 일정 추가 중 호출 (`디데이에도 표시` 기본 OFF, 기존 연결/새로 만들기 2탭)
  calendar,

  /// 디데이 대시보드에서 호출 (`디데이에도 표시` 기본 ON)
  ddayDashboard,

  /// 모임 생성/연결 중 호출 (`디데이에도 표시` 기본 OFF, 기존 연결/새로 만들기 2탭)
  groupRoom,
}

/// 공용 `새 카테고리 추가/연결` 시트 반환 모델
@immutable
class UnifiedCategorySheetResult {
  const UnifiedCategorySheetResult({
    required this.category,
    required this.isNewlyCreated,
  });

  final Category category;
  final bool isNewlyCreated;
}

/// 캘린더 · 디데이 대시보드 · 모임 공용 `새 카테고리 추가 / 기존 카테고리 연결` 바텀시트.
///
/// - `calendar` / `groupRoom`: `[기존 카테고리에 연결] | [새 카테고리 만들기]` 2탭 제공
/// - `ddayDashboard`: `새 카테고리 만들기` 바로 표시 (`디데이(대시보드)에도 표시` 기본 ON)
/// - 새 카테고리 만들기:
///   1) 템플릿 선택 vs 직접 만들기(커스텀)
///   2) 아이콘 · 이름(빈 입력 시 인라인 오류 안내) · 6×6 팔레트 색상 · 캘린더 라벨 배경 채우기
///   3) `디데이(대시보드)에도 표시` 토글 (`isDashboardHidden = !showOnDashboard`)
Future<UnifiedCategorySheetResult?> showUnifiedCategoryCreateSheet(
  BuildContext context, {
  required CategoryCreationContext creationContext,
  String? initialCategoryId,
  String? initialName,
  bool startOnCreateTab = false,
}) {
  return showAppModalBottomSheet<UnifiedCategorySheetResult>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (ctx) => _UnifiedCategoryCreateSheet(
      creationContext: creationContext,
      initialCategoryId: initialCategoryId,
      initialName: initialName,
      startOnCreateTab: startOnCreateTab,
    ),
  );
}

class _UnifiedCategoryCreateSheet extends ConsumerStatefulWidget {
  const _UnifiedCategoryCreateSheet({
    required this.creationContext,
    this.initialCategoryId,
    this.initialName,
    this.startOnCreateTab = false,
  });

  final CategoryCreationContext creationContext;
  final String? initialCategoryId;
  final String? initialName;
  final bool startOnCreateTab;

  @override
  ConsumerState<_UnifiedCategoryCreateSheet> createState() =>
      _UnifiedCategoryCreateSheetState();
}

class _UnifiedCategoryCreateSheetState
    extends ConsumerState<_UnifiedCategoryCreateSheet> {
  late final TextEditingController _nameCtrl;
  late int _tabIndex; // 0: 기존 카테고리에 연결, 1: 새 카테고리 만들기
  bool _isCustomMode = true; // false: 템플릿 선택, true: 직접 만들기(커스텀)
  OnboardingCategory? _selectedTemplate;
  late String _selectedHex;
  String _selectedIcon = 'simple_star';
  bool _fillCalendarLabelBg = false;
  late bool _showOnDashboard;
  String? _nameError;

  bool get _supportsLinkTab =>
      widget.creationContext == CategoryCreationContext.calendar ||
      widget.creationContext == CategoryCreationContext.groupRoom;

  List<OnboardingCategory> get _availableTemplates => kCategoryTypes
      .where((t) => !kRemovedDdayCategoryKeys.contains(t.key))
      .toList();

  @override
  void initState() {
    super.initState();
    _nameCtrl = TextEditingController(text: widget.initialName ?? '');
    _selectedHex = kThemedColorPaletteGroups.first.hexColors.first;
    _showOnDashboard =
        widget.creationContext == CategoryCreationContext.ddayDashboard;
    _tabIndex = !_supportsLinkTab || widget.startOnCreateTab ? 1 : 0;
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    super.dispose();
  }

  void _selectTemplate(OnboardingCategory template) {
    final prevTemplateName = _selectedTemplate?.labelKo;
    final currentText = _nameCtrl.text.trim();
    setState(() {
      _isCustomMode = false;
      _selectedTemplate = template;
      _selectedIcon = template.emoji;
      _selectedHex = getCategoryColorHex(template.key);
      _nameError = null;
      if (currentText.isEmpty ||
          (prevTemplateName != null && currentText == prevTemplateName)) {
        _nameCtrl.text = template.labelKo;
      }
    });
  }

  void _selectCustomMode() {
    final prevTemplateName = _selectedTemplate?.labelKo;
    setState(() {
      _isCustomMode = true;
      if (prevTemplateName != null && _nameCtrl.text.trim() == prevTemplateName) {
        _nameCtrl.clear();
      }
      _selectedTemplate = null;
      _nameError = null;
    });
  }

  void _submitCreate() {
    final name = _nameCtrl.text.trim();
    if (name.isEmpty) {
      setState(() => _nameError = '카테고리 이름을 입력해 주세요.');
      return;
    }

    final categoryKey = (!_isCustomMode && _selectedTemplate != null)
        ? _selectedTemplate!.key
        : 'custom_${DateTime.now().millisecondsSinceEpoch}';

    final newCat = ref.read(categoryListProvider.notifier).addCategory(
          categoryKey: categoryKey,
          name: name,
          emoji: _selectedIcon,
          colorHex: _selectedHex,
          fillCalendarLabelBg: _fillCalendarLabelBg,
          isDashboardHidden: !_showOnDashboard,
        );

    Navigator.of(context).pop(
      UnifiedCategorySheetResult(category: newCat, isNewlyCreated: true),
    );
  }

  @override
  Widget build(BuildContext context) {
    final activeCategories = ref
        .watch(categoryListProvider)
        .where(
          (c) => !c.isDeleted && !kRemovedDdayCategoryKeys.contains(c.categoryKey),
        )
        .toList();
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;
    final currentColor = colorFromHex(_selectedHex);
    final tokens = CategoryThemeTokens.fromColor(
      currentColor,
      seedHex: _selectedHex,
    );

    final sheetTitle = switch (widget.creationContext) {
      CategoryCreationContext.groupRoom => '모임 카테고리 연결 · 추가',
      CategoryCreationContext.ddayDashboard => '새 디데이 카테고리 추가',
      CategoryCreationContext.calendar =>
        _tabIndex == 0 ? '기존 카테고리에 연결' : '새 카테고리 추가',
    };

    return Container(
      key: const Key('unified-category-create-sheet'),
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * 0.88,
      ),
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: EdgeInsets.fromLTRB(
            AppSpacing.lg,
            AppSpacing.sm,
            AppSpacing.lg,
            bottomInset + AppSpacing.lg,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // 상단 드래그 핸들
              Center(
                child: Container(
                  width: 36,
                  height: 4,
                  margin: const EdgeInsets.only(bottom: 10),
                  decoration: BoxDecoration(
                    color: const Color(0xFFD1D1D6),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              // 헤더
              Row(
                children: [
                  Expanded(
                    child: Text(
                      sheetTitle,
                      style: AppTypography.sectionTitle.copyWith(fontSize: 17),
                    ),
                  ),
                  SizedBox(
                    width: AppSpacing.minTouchTarget,
                    height: AppSpacing.minTouchTarget,
                    child: IconButton(
                      icon: const Icon(
                        Icons.close_rounded,
                        size: 22,
                        color: Color(0xFF6B7684),
                      ),
                      onPressed: () => dismissBottomSheetSafely(context),
                    ),
                  ),
                ],
              ),

              // 캘린더 / 모임 2탭 전환기
              if (_supportsLinkTab) ...[
                const SizedBox(height: AppSpacing.xs),
                Container(
                  padding: const EdgeInsets.all(3),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF2F4F6),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Row(
                    children: [
                      _buildTopTab(
                        key: const Key('unified-cat-tab-link'),
                        label: '기존 카테고리에 연결',
                        selected: _tabIndex == 0,
                        onTap: () => setState(() => _tabIndex = 0),
                      ),
                      _buildTopTab(
                        key: const Key('unified-cat-tab-create'),
                        label: '새 카테고리 만들기',
                        selected: _tabIndex == 1,
                        onTap: () => setState(() => _tabIndex = 1),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
              ] else
                const SizedBox(height: AppSpacing.sm),

              // 본문
              Flexible(
                child: _tabIndex == 0 && _supportsLinkTab
                    ? _buildLinkExistingTab(activeCategories)
                    : _buildCreateNewTab(currentColor, tokens),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildTopTab({
    required Key key,
    required String label,
    required bool selected,
    required VoidCallback onTap,
  }) {
    return Expanded(
      child: GestureDetector(
        key: key,
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: 38),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: selected ? Colors.white : Colors.transparent,
            borderRadius: BorderRadius.circular(9),
            boxShadow: selected
                ? const [
                    BoxShadow(
                      color: Color(0x12000000),
                      blurRadius: 4,
                      offset: Offset(0, 1),
                    ),
                  ]
                : null,
          ),
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 13,
              fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
              color: selected
                  ? const Color(0xFF191F28)
                  : const Color(0xFF6B7684),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildLinkExistingTab(List<Category> activeCategories) {
    if (activeCategories.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: AppSpacing.xl),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                '연결할 수 있는 카테고리가 아직 없어요.',
                style: AppTypography.body.copyWith(
                  color: const Color(0xFF6B7684),
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              ElevatedButton.icon(
                onPressed: () => setState(() => _tabIndex = 1),
                icon: const Icon(Icons.add_rounded, size: 18),
                label: const Text('새 카테고리 만들기'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF191F28),
                  foregroundColor: Colors.white,
                  elevation: 0,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    }

    return ListView.separated(
      shrinkWrap: true,
      itemCount: activeCategories.length,
      separatorBuilder: (_, __) => const SizedBox(height: AppSpacing.xs),
      itemBuilder: (context, index) {
        final cat = activeCategories[index];
        final catTokens = CategoryThemeTokens.fromCategory(cat);
        final isSelected = widget.initialCategoryId == cat.id;

        return InkWell(
          key: Key('unified-cat-link-item-${cat.id}'),
          onTap: () => Navigator.of(context).pop(
            UnifiedCategorySheetResult(category: cat, isNewlyCreated: false),
          ),
          borderRadius: BorderRadius.circular(14),
          child: Container(
            constraints: const BoxConstraints(
              minHeight: AppSpacing.minTouchTarget,
            ),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: isSelected
                  ? catTokens.cardTintStrongColor
                  : catTokens.cardTintColor,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: isSelected ? catTokens.accentColor : catTokens.borderColor,
                width: isSelected ? 1.5 : 1,
              ),
            ),
            child: Row(
              children: [
                Container(
                  width: 34,
                  height: 34,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: catTokens.iconBadgeBgColor,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: HaruChipIconViewer(
                    iconKey: cat.emoji,
                    size: 20,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        cat.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTypography.body.copyWith(
                          fontWeight: FontWeight.w700,
                          color: const Color(0xFF191F28),
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        cat.isDashboardHidden ? '캘린더 전용 라벨' : '디데이 대시보드 표시 중',
                        style: AppTypography.micro.copyWith(
                          color: catTokens.mutedTextColor,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
                Container(
                  width: 12,
                  height: 12,
                  decoration: BoxDecoration(
                    color: colorFromHex(cat.colorHex),
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: Colors.black.withValues(alpha: 0.12),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Icon(
                  isSelected
                      ? Icons.check_circle_rounded
                      : Icons.chevron_right_rounded,
                  size: 20,
                  color: isSelected
                      ? catTokens.accentColor
                      : const Color(0xFF8B95A1),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildCreateNewTab(Color currentColor, CategoryThemeTokens tokens) {
    final templates = _availableTemplates;

    return SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // ① 생성 방식 선택: 템플릿 선택 vs 직접 만들기(커스텀)
          Text(
            '생성 방식',
            style: AppTypography.caption.copyWith(
              fontWeight: FontWeight.w700,
              color: const Color(0xFF4E5968),
            ),
          ),
          const SizedBox(height: AppSpacing.xs),
          Row(
            children: [
              Expanded(
                child: _buildModeChip(
                  key: const Key('unified-cat-mode-template'),
                  icon: Icons.auto_awesome_mosaic_outlined,
                  label: '템플릿에서 선택',
                  selected: !_isCustomMode,
                  accentColor: tokens.accentColor,
                  onTap: () {
                    if (_selectedTemplate != null) {
                      setState(() => _isCustomMode = false);
                    } else if (templates.isNotEmpty) {
                      _selectTemplate(templates.first);
                    }
                  },
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: _buildModeChip(
                  key: const Key('unified-cat-mode-custom'),
                  icon: Icons.edit_outlined,
                  label: '직접 만들기 (커스텀)',
                  selected: _isCustomMode,
                  accentColor: tokens.accentColor,
                  onTap: _selectCustomMode,
                ),
              ),
            ],
          ),

          if (!_isCustomMode) ...[
            const SizedBox(height: AppSpacing.sm),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final tpl in templates)
                  ChoiceChip(
                    key: Key('unified-cat-tpl-${tpl.key}'),
                    avatar: HaruChipIconViewer(
                      iconKey: tpl.emoji,
                      size: 16,
                    ),
                    label: Text(tpl.labelKo),
                    selected: _selectedTemplate?.key == tpl.key,
                    onSelected: (_) => _selectTemplate(tpl),
                    selectedColor: tokens.cardTintStrongColor,
                    backgroundColor: const Color(0xFFF3F4F6),
                    side: BorderSide(
                      color: _selectedTemplate?.key == tpl.key
                          ? tokens.accentColor
                          : Colors.transparent,
                    ),
                    labelStyle: TextStyle(
                      fontSize: 12,
                      fontWeight: _selectedTemplate?.key == tpl.key
                          ? FontWeight.w800
                          : FontWeight.w600,
                      color: _selectedTemplate?.key == tpl.key
                          ? tokens.accentTextColor
                          : const Color(0xFF333D4B),
                    ),
                    visualDensity: VisualDensity.compact,
                  ),
              ],
            ),
          ],
          const SizedBox(height: AppSpacing.md),

          // ② 아이콘 + 카테고리 이름 입력 (빈 입력 시 인라인 오류 안내)
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              InkWell(
                key: const Key('unified-cat-icon-picker-btn'),
                onTap: () async {
                  final picked = await showHaruChipIconPicker(
                    context,
                    initialIconKey: _selectedIcon,
                    title: '카테고리 아이콘 선택',
                  );
                  if (picked != null && mounted) {
                    setState(() => _selectedIcon = picked);
                  }
                },
                borderRadius: BorderRadius.circular(14),
                child: Container(
                  width: 48,
                  height: 48,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: tokens.cardTintColor,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: tokens.borderColor),
                  ),
                  child: HaruChipIconViewer(
                    iconKey: _selectedIcon,
                    size: 24,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: TextField(
                  key: const Key('unified-cat-name-field'),
                  controller: _nameCtrl,
                  maxLength: 24,
                  onChanged: (_) {
                    if (_nameError != null) {
                      setState(() => _nameError = null);
                    }
                  },
                  decoration: InputDecoration(
                    counterText: '',
                    hintText: '카테고리 이름 입력',
                    errorText: _nameError,
                    hintStyle: const TextStyle(
                      color: Color(0xFF8E8E93),
                      fontSize: 14,
                    ),
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 12,
                    ),
                    filled: true,
                    fillColor: const Color(0xFFF9FAFB),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: const BorderSide(color: Color(0xFFE5E7EB)),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: const BorderSide(color: Color(0xFFE5E7EB)),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide(
                        color: tokens.accentColor,
                        width: 1.5,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),

          // ③ 디데이(대시보드)에도 표시 토글 (isDashboardHidden = !showOnDashboard)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            decoration: BoxDecoration(
              color: const Color(0xFFF9FAFB),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: const Color(0xFFE5E7EB)),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        '디데이(대시보드)에도 표시',
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w700,
                          color: Color(0xFF191F28),
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        _showOnDashboard
                            ? '홈 디데이 카드와 캘린더 모두에 표시돼요'
                            : '캘린더 라벨로만 쓰고 대시보드에는 올리지 않아요',
                        style: AppTypography.micro.copyWith(
                          color: const Color(0xFF6B7684),
                        ),
                      ),
                    ],
                  ),
                ),
                Switch.adaptive(
                  key: const Key('unified-cat-show-dashboard-switch'),
                  value: _showOnDashboard,
                  activeTrackColor: tokens.accentColor,
                  onChanged: (v) => setState(() => _showOnDashboard = v),
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.sm),

          // 캘린더 라벨 배경 채우기 토글
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            decoration: BoxDecoration(
              color: const Color(0xFFF9FAFB),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: const Color(0xFFE5E7EB)),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        '캘린더 라벨 배경 채우기',
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w700,
                          color: Color(0xFF191F28),
                        ),
                      ),
                      const SizedBox(height: 4),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: _fillCalendarLabelBg
                              ? resolveCalendarLabelPastelBg(currentColor)
                              : Colors.transparent,
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              width: 2.5,
                              height: 12,
                              decoration: BoxDecoration(
                                color: currentColor,
                                borderRadius: BorderRadius.circular(1.5),
                              ),
                            ),
                            const SizedBox(width: 4),
                            Text(
                              _fillCalendarLabelBg
                                  ? '파스텔 배경 채움 스타일'
                                  : '투명 + 세로 컬러 바 스타일',
                              style: const TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                                color: kCalendarLabelDarkText,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                Switch.adaptive(
                  key: const Key('unified-cat-fill-bg-switch'),
                  value: _fillCalendarLabelBg,
                  activeTrackColor: tokens.accentColor,
                  onChanged: (v) => setState(() => _fillCalendarLabelBg = v),
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.md),

          // 라벨 색상 (6×6 팔레트)
          Row(
            children: [
              const Text(
                '라벨 색상',
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.bold,
                  color: Color(0xFF191F28),
                ),
              ),
              const Spacer(),
              Container(
                width: 14,
                height: 14,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: currentColor,
                  border: Border.all(
                    color: Colors.black.withValues(alpha: 0.12),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.xs),
          ThemedColorPaletteGrid(
            selectedHex: _selectedHex,
            compact: true,
            onColorSelected: (hex) => setState(() => _selectedHex = hex),
          ),
          const SizedBox(height: AppSpacing.md),

          // 하단 취소 / 추가 버튼
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: () => dismissBottomSheetSafely(context),
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(0, AppSpacing.minTouchTarget),
                    foregroundColor: const Color(0xFF6B7684),
                    side: const BorderSide(color: Color(0xFFE5E7EB)),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  child: const Text(
                    '취소',
                    style: TextStyle(fontWeight: FontWeight.w600),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                flex: 2,
                child: ElevatedButton(
                  key: const Key('unified-cat-submit-btn'),
                  onPressed: _submitCreate,
                  style: ElevatedButton.styleFrom(
                    minimumSize: const Size(0, AppSpacing.minTouchTarget),
                    backgroundColor: tokens.accentColor,
                    foregroundColor: tokens.onAccentColor,
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  child: const Text(
                    '추가',
                    style: TextStyle(fontWeight: FontWeight.w800),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildModeChip({
    required Key key,
    required IconData icon,
    required String label,
    required bool selected,
    required Color accentColor,
    required VoidCallback onTap,
  }) {
    return InkWell(
      key: key,
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        constraints: const BoxConstraints(minHeight: 42),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: BoxDecoration(
          color: selected
              ? accentColor.withValues(alpha: 0.12)
              : const Color(0xFFF4F6F8),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: selected ? accentColor : const Color(0xFFE5E8EB),
            width: selected ? 1.5 : 1,
          ),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              icon,
              size: 16,
              color: selected ? accentColor : const Color(0xFF4E5968),
            ),
            const SizedBox(width: 5),
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: selected ? accentColor : const Color(0xFF333D4B),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
