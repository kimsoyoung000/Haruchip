import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../design_system/colors.dart';
import '../../services/storage/local_store.dart';
import '../../shared/widgets/app_modal_bottom_sheet.dart';

/// 앱 전역 글꼴 종류 프리셋
///
/// `assets/fonts/`에 커스텀 TTF/OTF가 등록되어 있으면 [fontFamily]가 1순위로 적용되고,
/// 미등록 환경에서도 Android/iOS 내장 [fontFamilyFallback] 및 스타일 특성으로 즉시 차이를 반영한다.
enum AppFontFamilyOption {
  system(
    labelKo: '기본 시스템',
    fontFamily: null,
    fontFamilyFallback: <String>[],
    letterSpacingDelta: 0.0,
    fontWeightDelta: 0,
  ),
  pretendard(
    labelKo: '프리텐다드',
    fontFamily: 'Pretendard',
    fontFamilyFallback: <String>['sans-serif', 'Noto Sans KR', 'Apple SD Gothic Neo'],
    letterSpacingDelta: -0.35,
    fontWeightDelta: 0,
  ),
  nanumSquareRound(
    labelKo: '나눔스퀘어라운드',
    fontFamily: 'NanumSquareRound',
    fontFamilyFallback: <String>['sans-serif-light', 'Apple SD Gothic Neo'],
    letterSpacingDelta: 0.25,
    fontWeightDelta: 0,
  ),
  maruBuri(
    labelKo: '마루부리',
    fontFamily: 'MaruBuri',
    fontFamilyFallback: <String>['serif', 'Noto Serif KR', 'AppleMyungjo'],
    letterSpacingDelta: 0.15,
    fontWeightDelta: 0,
  ),
  cookieRun(
    labelKo: '쿠키런',
    fontFamily: 'CookieRun',
    fontFamilyFallback: <String>['casual', 'cursive', 'sans-serif-medium'],
    letterSpacingDelta: 0.35,
    fontWeightDelta: 1,
  ),
  gmarketSans(
    labelKo: '지마켓산스',
    fontFamily: 'GmarketSans',
    fontFamilyFallback: <String>['sans-serif-condensed', 'sans-serif-medium'],
    letterSpacingDelta: -0.25,
    fontWeightDelta: 1,
  );

  const AppFontFamilyOption({
    required this.labelKo,
    required this.fontFamily,
    required this.fontFamilyFallback,
    required this.letterSpacingDelta,
    required this.fontWeightDelta,
  });

  final String labelKo;
  final String? fontFamily;
  final List<String> fontFamilyFallback;
  final double letterSpacingDelta;
  final int fontWeightDelta;

  /// 이 글꼴 프리셋이 적용된 [TextStyle]을 반환한다.
  TextStyle applyToTextStyle(TextStyle style) {
    final currentWeightIndex = style.fontWeight != null
        ? FontWeight.values.indexOf(style.fontWeight!)
        : -1;
    final nextWeight = (currentWeightIndex >= 0 && fontWeightDelta != 0)
        ? FontWeight.values[
            (currentWeightIndex + fontWeightDelta)
                .clamp(0, FontWeight.values.length - 1)]
        : style.fontWeight;
    return style.copyWith(
      fontFamily: fontFamily ?? style.fontFamily,
      fontFamilyFallback:
          fontFamilyFallback.isNotEmpty ? fontFamilyFallback : style.fontFamilyFallback,
      letterSpacing: letterSpacingDelta != 0.0
          ? (style.letterSpacing ?? 0.0) + letterSpacingDelta
          : style.letterSpacing,
      fontWeight: nextWeight,
    );
  }

  /// 앱 전역 [ThemeData]의 `textTheme` · `primaryTextTheme` 전체에 선택 글꼴을 반영한다.
  ThemeData applyToTheme(ThemeData base) {
    TextTheme patchTextTheme(TextTheme tt) {
      return tt.copyWith(
        displayLarge: tt.displayLarge != null ? applyToTextStyle(tt.displayLarge!) : null,
        displayMedium: tt.displayMedium != null ? applyToTextStyle(tt.displayMedium!) : null,
        displaySmall: tt.displaySmall != null ? applyToTextStyle(tt.displaySmall!) : null,
        headlineLarge: tt.headlineLarge != null ? applyToTextStyle(tt.headlineLarge!) : null,
        headlineMedium: tt.headlineMedium != null ? applyToTextStyle(tt.headlineMedium!) : null,
        headlineSmall: tt.headlineSmall != null ? applyToTextStyle(tt.headlineSmall!) : null,
        titleLarge: tt.titleLarge != null ? applyToTextStyle(tt.titleLarge!) : null,
        titleMedium: tt.titleMedium != null ? applyToTextStyle(tt.titleMedium!) : null,
        titleSmall: tt.titleSmall != null ? applyToTextStyle(tt.titleSmall!) : null,
        bodyLarge: tt.bodyLarge != null ? applyToTextStyle(tt.bodyLarge!) : null,
        bodyMedium: tt.bodyMedium != null ? applyToTextStyle(tt.bodyMedium!) : null,
        bodySmall: tt.bodySmall != null ? applyToTextStyle(tt.bodySmall!) : null,
        labelLarge: tt.labelLarge != null ? applyToTextStyle(tt.labelLarge!) : null,
        labelMedium: tt.labelMedium != null ? applyToTextStyle(tt.labelMedium!) : null,
        labelSmall: tt.labelSmall != null ? applyToTextStyle(tt.labelSmall!) : null,
      );
    }

    final patchedTextTheme = patchTextTheme(base.textTheme);
    final patchedPrimaryTextTheme = patchTextTheme(base.primaryTextTheme);
    return base.copyWith(
      textTheme: patchedTextTheme,
      primaryTextTheme: patchedPrimaryTextTheme,
    );
  }

  static AppFontFamilyOption fromName(String? name) {
    for (final opt in values) {
      if (opt.name == name) return opt;
    }
    return AppFontFamilyOption.system;
  }
}

/// 앱 전역 글자 크기 배율 프리셋
enum AppFontSizeOption {
  small(labelKo: '작게', scale: 0.90),
  normal(labelKo: '보통', scale: 1.0),
  large(labelKo: '크게', scale: 1.10),
  extraLarge(labelKo: '아주 크게', scale: 1.20);

  const AppFontSizeOption({
    required this.labelKo,
    required this.scale,
  });

  final String labelKo;
  final double scale;

  static AppFontSizeOption fromName(String? name) {
    for (final opt in values) {
      if (opt.name == name) return opt;
    }
    return AppFontSizeOption.normal;
  }
}

/// 앱 전역 폰트 설정 상태 ([프로필 & 설정] > [앱 환경설정] 관리)
@immutable
class AppFontSettings {
  const AppFontSettings({
    this.fontFamily = AppFontFamilyOption.system,
    this.fontSize = AppFontSizeOption.normal,
  });

  final AppFontFamilyOption fontFamily;
  final AppFontSizeOption fontSize;

  AppFontSettings copyWith({
    AppFontFamilyOption? fontFamily,
    AppFontSizeOption? fontSize,
  }) {
    return AppFontSettings(
      fontFamily: fontFamily ?? this.fontFamily,
      fontSize: fontSize ?? this.fontSize,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'fontFamily': fontFamily.name,
        'fontSize': fontSize.name,
      };

  factory AppFontSettings.fromJson(Map<String, dynamic> json) {
    return AppFontSettings(
      fontFamily: AppFontFamilyOption.fromName(json['fontFamily'] as String?),
      fontSize: AppFontSizeOption.fromName(json['fontSize'] as String?),
    );
  }
}

class AppFontSettingsNotifier extends Notifier<AppFontSettings> {
  @override
  AppFontSettings build() {
    final store = ref.watch(localStoreProvider);
    listenSelf((_, next) {
      store.writeString(
        LocalStoreKeys.appFontSettings,
        jsonEncode(next.toJson()),
      );
    });

    final raw = store.readString(LocalStoreKeys.appFontSettings);
    if (raw != null && raw.isNotEmpty) {
      try {
        final map = jsonDecode(raw);
        if (map is Map<String, dynamic>) {
          return AppFontSettings.fromJson(map);
        }
      } catch (_) {}
    }
    return const AppFontSettings();
  }

  void setFontFamily(AppFontFamilyOption option) {
    state = state.copyWith(fontFamily: option);
  }

  void setFontSize(AppFontSizeOption option) {
    state = state.copyWith(fontSize: option);
  }
}

final appFontSettingsProvider =
    NotifierProvider<AppFontSettingsNotifier, AppFontSettings>(
  AppFontSettingsNotifier.new,
);

/// [프로필 & 설정] > [앱 환경설정] > [글꼴 및 글자 크기 설정] 바텀시트
Future<void> showAppFontSettingsSheet(BuildContext context) {
  return showAppModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) => const _AppFontSettingsSheet(),
  );
}

class _AppFontSettingsSheet extends ConsumerWidget {
  const _AppFontSettingsSheet();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(appFontSettingsProvider);
    final notifier = ref.read(appFontSettingsProvider.notifier);

    return Container(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * 0.80,
      ),
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 10, 20, 20),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 36,
                    height: 4,
                    margin: const EdgeInsets.only(bottom: 12),
                    decoration: BoxDecoration(
                      color: const Color(0xFFD1D5DB),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                Row(
                  children: [
                    const Text(
                      '글꼴 및 글자 크기 설정',
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                        color: AppColors.protoHeading,
                      ),
                    ),
                    const Spacer(),
                    IconButton(
                      icon: const Icon(
                        Icons.close_rounded,
                        size: 22,
                        color: AppColors.protoSubtitle,
                      ),
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(
                        minWidth: 32,
                        minHeight: 32,
                      ),
                      onPressed: () => Navigator.of(context).pop(),
                    ),
                  ],
                ),
                const SizedBox(height: 10),

                // 실시간 미리보기 카드
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: AppColors.cleanCanvasBg,
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '하루의 소중한 조각들을 담아봐요',
                        style: settings.fontFamily.applyToTextStyle(
                          const TextStyle(
                            fontSize: 15.5,
                            fontWeight: FontWeight.w800,
                            color: AppColors.protoHeading,
                          ),
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '선택한 글꼴과 크기가 칩 데이, 캘린더, 모임 화면에 일관되게 적용됩니다.',
                        style: settings.fontFamily.applyToTextStyle(
                          const TextStyle(
                            fontSize: 12.5,
                            color: AppColors.protoSubtitle,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 18),

                // 1. 글꼴 종류 선택
                const Text(
                  '글꼴 스타일',
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w800,
                    color: AppColors.protoHeading,
                  ),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: AppFontFamilyOption.values.map((opt) {
                    final isSelected = settings.fontFamily == opt;
                    return InkWell(
                      onTap: () => notifier.setFontFamily(opt),
                      borderRadius: BorderRadius.circular(12),
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 140),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 10,
                        ),
                        decoration: BoxDecoration(
                          color: isSelected
                              ? AppColors.chipYellowBg
                              : AppColors.surfaceMuted,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: isSelected
                                ? AppColors.chipGoldOutline
                                : Colors.transparent,
                            width: 1.5,
                          ),
                        ),
                        child: Text(
                          opt.labelKo,
                          style: opt.applyToTextStyle(
                            TextStyle(
                              fontSize: 13.5,
                              fontWeight:
                                  isSelected ? FontWeight.w800 : FontWeight.w600,
                              color: isSelected
                                  ? AppColors.chipYellowText
                                  : AppColors.protoCardText,
                            ),
                          ),
                        ),
                      ),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 18),

                // 2. 글자 크기 선택
                const Text(
                  '글자 크기',
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w800,
                    color: AppColors.protoHeading,
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  children: AppFontSizeOption.values.map((opt) {
                    final isSelected = settings.fontSize == opt;
                    return Expanded(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 3),
                        child: InkWell(
                          onTap: () => notifier.setFontSize(opt),
                          borderRadius: BorderRadius.circular(12),
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 140),
                            padding: const EdgeInsets.symmetric(vertical: 10),
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: isSelected
                                  ? AppColors.chipYellowBg
                                  : AppColors.surfaceMuted,
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: isSelected
                                    ? AppColors.chipGoldOutline
                                    : Colors.transparent,
                                width: 1.5,
                              ),
                            ),
                            child: Text(
                              opt.labelKo,
                              style: TextStyle(
                                fontSize: 12.5,
                                fontWeight: isSelected
                                    ? FontWeight.w800
                                    : FontWeight.w600,
                                color: isSelected
                                    ? AppColors.chipYellowText
                                    : AppColors.protoCardText,
                              ),
                            ),
                          ),
                        ),
                      ),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 18),

                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    onPressed: () => Navigator.of(context).pop(),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.chipYellowBg,
                      foregroundColor: AppColors.chipYellowText,
                      elevation: 0,
                      padding: const EdgeInsets.symmetric(vertical: 13),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    child: const Text(
                      '적용 완료',
                      style: TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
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
