import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

import '../../../core/icons/haruchip_icon_picker.dart';
import '../../../core/icons/haruchip_icon_registry.dart';
import '../../../core/icons/haruchip_icon_viewer.dart';
import '../../../design_system/colors.dart';
import '../../../design_system/typography.dart';
import '../../plan/providers/plan_provider.dart';
import '../logic/home_widget_data.dart';
import '../providers/home_widget_provider.dart';

/// 홈 화면 위젯 꾸미기 — 보여줄 D-Day, 아이콘(하루칩 아이콘 또는 사진), 2x2 배경 사진.
/// 고른 내용은 이 기기에만 저장되고, 일정이 바뀌면 위젯이 자동으로 갱신된다 (main.dart 리스너).
class HomeWidgetSettingsScreen extends ConsumerWidget {
  const HomeWidgetSettingsScreen({super.key, this.pickImage});

  /// 테스트용 사진 선택 대체 (기본: 기기 앨범)
  final Future<File?> Function()? pickImage;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(homeWidgetSettingsProvider);
    final snapshot = ref.watch(homeWidgetSnapshotProvider);
    final notifier = ref.read(homeWidgetSettingsProvider.notifier);
    final allUpcoming = upcomingDdayPlans(ref.watch(planListProvider), DateTime.now());

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: AppColors.surface,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 20, color: AppColors.protoHeading),
          onPressed: () => Navigator.of(context).pop(),
        ),
        title: Text('홈 화면 위젯 꾸미기',
            style: AppTypography.cardLabel.copyWith(fontSize: 17, fontWeight: FontWeight.bold, color: AppColors.protoHeading)),
      ),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Center(child: _WidgetPreview(snapshot: snapshot)),
          const SizedBox(height: 8),
          Center(
            child: Text('2x2 위젯 미리보기',
                style: AppTypography.caption.copyWith(color: AppColors.textSecondary)),
          ),
          const SizedBox(height: 24),
          _Section(
            title: '보여줄 D-Day',
            child: Column(
              children: [
                _ChoiceTile(
                  key: const Key('widget-plan-auto'),
                  label: '가장 가까운 D-Day (자동)',
                  trailing: allUpcoming.isEmpty ? null : dDayLabel(allUpcoming.first.date),
                  selected: settings.planId == null,
                  onTap: () => notifier.selectPlan(null),
                ),
                for (final p in allUpcoming)
                  _ChoiceTile(
                    key: Key('widget-plan-${p.id}'),
                    label: p.title.trim().isEmpty ? '이름 없는 일정' : p.title.trim(),
                    trailing: dDayLabel(p.date),
                    selected: settings.planId == p.id,
                    onTap: () => notifier.selectPlan(p.id),
                  ),
                if (allUpcoming.isEmpty)
                  Padding(
                    padding: const EdgeInsets.all(12),
                    child: Text('다가오는 D-Day가 없어요. 일정을 등록하면 위젯에 표시돼요.',
                        style: AppTypography.caption.copyWith(color: AppColors.textSecondary)),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          _Section(
            title: '아이콘',
            child: ListTile(
              key: const Key('widget-icon-tile'),
              leading: HaruChipIconViewer(iconKey: snapshot.iconKey, size: 36, borderRadius: BorderRadius.circular(10)),
              title: Text(HaruChipIconRegistry.labelForKey(snapshot.iconKey), style: AppTypography.body),
              subtitle: Text('하루칩 아이콘이나 내 사진으로 바꿀 수 있어요', style: AppTypography.caption),
              trailing: settings.iconKey == null
                  ? const Icon(Icons.chevron_right_rounded)
                  : TextButton(onPressed: () => notifier.setIcon(null), child: const Text('기본')),
              onTap: () async {
                final picked = await showHaruChipIconPicker(
                  context,
                  initialIconKey: settings.iconKey,
                  title: '위젯 아이콘',
                );
                if (picked != null) await notifier.setIcon(picked);
              },
            ),
          ),
          const SizedBox(height: 16),
          _Section(
            title: '배경 사진 (2x2)',
            child: ListTile(
              key: const Key('widget-photo-tile'),
              leading: Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(color: AppColors.primaryMuted, borderRadius: BorderRadius.circular(10)),
                child: const Icon(Icons.photo_outlined, color: AppColors.primary, size: 20),
              ),
              title: Text(settings.photoKey == null ? '사진 없음 (파스텔 배경)' : '사진 사용 중', style: AppTypography.body),
              subtitle: Text('최애 포카, 커플 사진 등', style: AppTypography.caption),
              trailing: settings.photoKey == null
                  ? const Icon(Icons.add_photo_alternate_outlined)
                  : TextButton(onPressed: () => notifier.setPhoto(null), child: const Text('빼기')),
              onTap: () async {
                final file = await (pickImage ?? _pickFromGallery)();
                if (file == null) return;
                final key = await HaruChipIconSandbox.savePhotoToSandbox(file);
                if (key != null) {
                  await notifier.setPhoto(key);
                } else if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('사진을 불러오지 못했어요. jpg·png 사진을 골라주세요.')),
                  );
                }
              },
            ),
          ),
          const SizedBox(height: 20),
          Text(
            'Android: 홈 화면 빈 곳을 길게 눌러 위젯 → 하루칩을 추가하세요. '
            '2x2(D-Day)와 4x2(다가오는 D-Day 4개) 두 가지가 있어요.\n'
            'iPhone 위젯은 준비 중이에요.',
            style: AppTypography.caption.copyWith(color: AppColors.textSecondary, height: 1.5),
          ),
        ],
      ),
    );
  }

  static Future<File?> _pickFromGallery() async {
    // 위젯 비트맵 메모리 한도를 넘지 않게 앨범에서 고를 때 줄인다
    final x = await ImagePicker().pickImage(source: ImageSource.gallery, maxWidth: 800, maxHeight: 800, imageQuality: 85);
    return x == null ? null : File(x.path);
  }
}

class _WidgetPreview extends StatelessWidget {
  const _WidgetPreview({required this.snapshot});
  final HomeWidgetSnapshot snapshot;

  @override
  Widget build(BuildContext context) {
    final photo = snapshot.photoKey == null ? null : HaruChipIconSandbox.resolveSafeSandboxFileSync(snapshot.photoKey!);
    final main = snapshot.main;
    final onPhoto = photo != null;
    final textColor = onPhoto ? Colors.white : AppColors.textPrimary;
    return Container(
      key: const Key('widget-preview'),
      width: 170,
      height: 170,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: AppColors.primaryMuted,
        borderRadius: BorderRadius.circular(20),
        image: onPhoto ? DecorationImage(image: FileImage(photo), fit: BoxFit.cover) : null,
      ),
      child: Container(
        color: onPhoto ? Colors.black.withValues(alpha: 0.28) : null,
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            HaruChipIconViewer(iconKey: snapshot.iconKey, size: 34, borderRadius: BorderRadius.circular(10)),
            const Spacer(),
            Text(main?.title ?? '등록된 D-Day가 없어요',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTypography.caption.copyWith(color: textColor, fontWeight: FontWeight.w600)),
            const SizedBox(height: 2),
            Text(homeWidgetLabel(main),
                style: AppTypography.heading1.copyWith(color: onPhoto ? Colors.white : AppColors.primary, fontSize: 30)),
          ],
        ),
      ),
    );
  }
}

class _Section extends StatelessWidget {
  const _Section({required this.title, required this.child});
  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 4, bottom: 8),
          child: Text(title, style: AppTypography.cardLabel.copyWith(fontWeight: FontWeight.bold, color: AppColors.protoHeading)),
        ),
        // Material 로 감싸야 ListTile 터치 물결이 카드 배경에 가려지지 않는다
        Material(
          color: AppColors.surface,
          clipBehavior: Clip.antiAlias,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: const BorderSide(color: AppColors.border),
          ),
          child: child,
        ),
      ],
    );
  }
}

class _ChoiceTile extends StatelessWidget {
  const _ChoiceTile({super.key, required this.label, required this.selected, required this.onTap, this.trailing});
  final String label;
  final String? trailing;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      onTap: onTap,
      leading: Icon(selected ? Icons.radio_button_checked_rounded : Icons.radio_button_off_rounded,
          color: selected ? AppColors.primary : AppColors.textSecondary),
      title: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: AppTypography.body),
      trailing: trailing == null
          ? null
          : Text(trailing!, style: AppTypography.cardLabel.copyWith(color: AppColors.primary, fontWeight: FontWeight.bold)),
    );
  }
}
