import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:sign_in_with_apple/sign_in_with_apple.dart';

import '../../../design_system/colors.dart';
import '../../../design_system/typography.dart';
import '../../../models/user/app_user.dart';
import '../../../services/api/haruchip_api.dart';
import '../../../services/auth/auth_service.dart';
import '../../../services/auth/apple_auth_service.dart';
import '../../../services/auth/social_auth_errors.dart';
import '../../../services/storage/user_session.dart';
import '../../categories/providers/category_provider.dart';
import '../../home/screens/main_shell_screen.dart';
import '../models/legal_consent.dart';
import '../providers/legal_consent_provider.dart';
import 'app_permission_screen.dart';
import 'legal_consent_screen.dart';

/// 소셜 로그인 종류. Apple은 iOS에서 제공한다.
enum SocialProvider { kakao, naver, google, apple }

/// 온보딩 플로우의 "로그인" 단계.
///
/// 전체 온보딩 순서(CLAUDE.md §8):
/// 스플래시 → **로그인**(가입 약관 동의 포함) → 권한요청 → 카테고리 선택(다중) → 완료화면 → 메인셸
///
/// 카카오·네이버·구글·Apple SDK 로 토큰을 받아 하루칩 서버(`/api/v1/auth/login/{provider}`)가 검증하고
/// 하루칩 토큰을 발급한다 ([AuthService]). Firebase 는 쓰지 않는다.
/// 로그인은 앱을 재실행해도 유지된다 — 토큰은 보안 저장소에 있고, 앱 시작 시
/// `AuthService.restoreSession()` 이 복원한다.
///
/// 서버 연결이 없거나 로그인이 실패/취소되면 다음 단계로 넘어가지 않는다.
/// [onNext]도 실제 서버 로그인에 성공한 뒤에만 호출한다.
class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key, this.onNext});

  /// 실제 로그인 성공 후 다음 단계로 넘어갈 때 호출된다.
  final VoidCallback? onNext;

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  SocialProvider? _loading;

  bool get _isAnyLoading => _loading != null;

  void _goToNextStep() {
    if (!AuthService.instance.isLoggedIn) return;
    if (widget.onNext != null) {
      widget.onNext!();
      return;
    }
    Navigator.of(context).pushReplacement(
      MaterialPageRoute(builder: (_) => const AppPermissionScreen()),
    );
  }

  /// 로그인 성공 직후: 약관 동의 서버 기록 → 서버에 저장된 내 데이터 불러오기 →
  /// 이미 쓰던 계정(카테고리 있음)이면 홈으로, 새 계정이면 권한 안내 후 카테고리 선택으로.
  Future<void> _afterSignIn(AuthResult result) async {
    ProviderContainer? container;
    try {
      container = ProviderScope.containerOf(context, listen: false);
    } catch (_) {}
    if (container != null) {
      await container.read(legalConsentProvider.notifier).syncConsentToServer();
      // 정보통신망법 제50조: 마케팅 수신 동의 결과(일자)를 가입이 끝난 뒤 한 번 알린다.
      final consent = container.read(legalConsentProvider);
      if (result.isNewUser && consent.marketingAgreed && mounted) {
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(
            SnackBar(
              content: Text(LegalConsentState.formatMarketingConsentToast(
                consent.marketingAgreedAt ?? DateTime.now(),
              )),
              behavior: SnackBarBehavior.floating,
              duration: const Duration(seconds: 3),
            ),
          );
      }
      // 소셜 최초 로그인 시 별도 닉네임 입력 화면으로 강제 이동하지 않고,
      // 자동 배정된 랜덤 닉네임(+4자리 tag)을 조용히 확정해 둔다 (추후 설정에서 자유롭게 변경 가능).
      final currentUser = AuthService.instance.currentUser;
      final api = AuthService.instance.api;
      if (currentUser != null && !currentUser.nicknameConfirmed) {
        final rawNick = currentUser.nickname.trim();
        final assignedNick = (rawNick.isEmpty ||
                rawNick == '하루칩' ||
                rawNick == '하루칩 여행자' || // 예전에 가입한 계정의 기본 닉네임
                rawNick.contains(' '))
            ? generateRandomNickname()
            : rawNick;
        if (api != null) {
          try {
            final patched = await api.patch<Map<String, dynamic>>(
              '/api/users/me',
              data: {'nickname': assignedNick},
            );
            if (patched != null) {
              AuthService.instance.updateCurrentUser(AppUser.fromJson(patched));
            }
          } catch (_) {
            // 서버 반영 실패 시에도 로그인 흐름은 끊지 않고 로컬 닉네임으로 진행한다
            AuthService.instance.updateCurrentUser(
              currentUser.copyWith(
                nickname: assignedNick,
                nicknameConfirmed: true,
              ),
            );
          }
        } else {
          AuthService.instance.updateCurrentUser(
            currentUser.copyWith(
              nickname: assignedNick,
              nicknameConfirmed: true,
            ),
          );
        }
      }
      await container.read(userSessionProvider.notifier).waitUntilReady();
      if (!mounted || AuthService.instance.currentUser?.id != result.user.id) {
        return;
      }
      if (!result.isNewUser &&
          container.read(categoryListProvider).isNotEmpty) {
        Navigator.of(context).pushAndRemoveUntil(
          MaterialPageRoute(builder: (_) => const MainShellScreen()),
          (route) => false,
        );
        return;
      }
    }
    _goToNextStep();
  }

  Future<void> _signIn(SocialProvider provider) async {
    if (_isAnyLoading) return;
    final auth = AuthService.instance;
    if (auth.api == null) {
      _showError('로그인 서버에 연결할 수 없어요. 연결을 확인한 뒤 다시 시도해주세요.');
      return;
    }
    setState(() => _loading = provider);
    try {
      final container = ProviderScope.containerOf(context, listen: false);
      if (!container.read(legalConsentProvider).canProceed) {
        // 계정 생성 전에 명시적으로 동의받는다. 취소하면 로그인 화면에 머문다.
        final agreed = await Navigator.of(context).push<bool>(
          MaterialPageRoute(
              builder: (consentContext) => LegalConsentScreen(
                    onNext: () => Navigator.of(consentContext).pop(true),
                  )),
        );
        if (!mounted || agreed != true) return;
      }
      final c = container.read(legalConsentProvider);
      if (!c.canProceed) return;
      final consent = SignupConsent(
        serviceTermsAgreed: c.serviceTermsAgreed,
        privacyPolicyAgreed: c.privacyPolicyAgreed,
        marketingAgreed: c.marketingAgreed,
      );
      final result = switch (provider) {
        SocialProvider.kakao => await auth.signInWithKakao(consent: consent),
        SocialProvider.naver => await auth.signInWithNaver(consent: consent),
        SocialProvider.google => await auth.signInWithGoogle(consent: consent),
        SocialProvider.apple => await auth.signInWithApple(consent: consent),
      };
      if (!mounted) return;
      debugPrint(
        '[KAKAO_LOGIN_DEBUG] LoginScreen auth succeeded for $provider '
        '(isNewUser=${result.isNewUser}), entering _afterSignIn',
      );
      await _afterSignIn(result);
    } on AuthCancelledException {
      debugPrint('[KAKAO_LOGIN_DEBUG] LoginScreen caught AuthCancelledException ($provider)');
      // 사용자가 로그인 창을 닫음 — 조용히 무시
    } on AuthUnavailableException catch (e) {
      debugPrint('[KAKAO_LOGIN_DEBUG] LoginScreen caught AuthUnavailableException ($provider): ${e.message}');
      _showError(e.message);
    } on ApiException catch (e) {
      debugPrint(
        '[KAKAO_LOGIN_DEBUG] LoginScreen caught ApiException ($provider): '
        'status=${e.status}, code=${e.code}, message=${e.message}',
      );
      if (e.code == 'U003' && mounted) {
        // "이미 계정이 있으신가요?"로 들어왔지만 사실 처음 가입하는 경우 → 약관 동의부터
        _showError('처음 오셨네요! 약관에 동의하면 바로 가입돼요.');
        Navigator.of(context).push(
            MaterialPageRoute(builder: (_) => const LegalConsentScreen()));
        return;
      }
      _showError(e.message);
    } catch (e, st) {
      final extra = e is DioException
          ? ' status=${e.response?.statusCode} type=${e.type} body=${_sanitizeDebugBody(e.response?.data)}'
          : e is PlatformException
              ? ' code=${e.code} message=${e.message} details=${e.details}'
              : '';
      debugPrint(
        '[KAKAO_LOGIN_DEBUG] LoginScreen caught unexpected error ($provider): '
        '${e.runtimeType}: $e$extra\n$st',
      );
      _showError('${_label(provider)} 로그인에 실패했습니다. 잠시 후 다시 시도해주세요.');
    } finally {
      if (mounted) setState(() => _loading = null);
    }
  }

  static String _sanitizeDebugBody(dynamic data) {
    if (data == null) return 'null';
    if (data is Map) {
      final safe = <String, dynamic>{};
      for (final entry in data.entries) {
        final k = entry.key.toString();
        final lower = k.toLowerCase();
        if (lower.contains('token') ||
            lower.contains('secret') ||
            lower.contains('password') ||
            lower.contains('key')) {
          safe[k] = '<redacted>';
        } else {
          safe[k] = entry.value;
        }
      }
      final s = safe.toString();
      return s.length > 400 ? '${s.substring(0, 400)}...' : s;
    }
    final s = data.toString();
    if (s.toLowerCase().contains('token') || s.toLowerCase().contains('secret')) {
      return '<redacted len=${s.length}>';
    }
    return s.length > 400 ? '${s.substring(0, 400)}...' : s;
  }

  void _showError(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  static String _label(SocialProvider p) => switch (p) {
        SocialProvider.kakao => '카카오',
        SocialProvider.naver => '네이버',
        SocialProvider.google => '구글',
        SocialProvider.apple => 'Apple',
      };

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.protoBackground,
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 24, 20, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '하루칩에\n로그인해주세요',
                style: AppTypography.heading1.copyWith(
                  color: AppColors.protoHeading,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                '로그인한 뒤 관심있는 카테고리를 골라주세요.',
                style: AppTypography.bodyMuted.copyWith(
                  color: AppColors.protoSubtitle,
                ),
              ),
              const SizedBox(height: 32),
              _SocialLoginButton(
                key: const Key('login_kakao'),
                label: _loading == SocialProvider.kakao
                    ? '카카오 로그인 중...'
                    : '카카오로 시작하기',
                background: AppColors.kakaoContainer,
                foreground: AppColors.kakaoLabel,
                icon: Icons.chat_bubble_rounded,
                loading: _loading == SocialProvider.kakao,
                onPressed:
                    _isAnyLoading ? null : () => _signIn(SocialProvider.kakao),
              ),
              const SizedBox(height: 12),
              _SocialLoginButton(
                key: const Key('login_naver'),
                label: _loading == SocialProvider.naver
                    ? '네이버 로그인 중...'
                    : '네이버로 시작하기',
                background: AppColors.naverGreen,
                foreground: AppColors.naverLabel,
                letterMark: 'N',
                loading: _loading == SocialProvider.naver,
                onPressed:
                    _isAnyLoading ? null : () => _signIn(SocialProvider.naver),
              ),
              const SizedBox(height: 12),
              _SocialLoginButton(
                key: const Key('login_google'),
                label: _loading == SocialProvider.google
                    ? '구글 로그인 중...'
                    : '구글로 시작하기',
                background: AppColors.googleContainer,
                foreground: AppColors.googleLabel,
                borderColor: AppColors.googleBorder,
                logo: SvgPicture.string(_googleLogo, width: 20, height: 20),
                loading: _loading == SocialProvider.google,
                onPressed:
                    _isAnyLoading ? null : () => _signIn(SocialProvider.google),
              ),
              if (AppleAuthService.supported) ...[
                const SizedBox(height: 12),
                if (_loading == SocialProvider.apple)
                  const _SocialLoginButton(
                    label: 'Apple 로그인 중...',
                    background: Colors.black,
                    foreground: Colors.white,
                    loading: true,
                    onPressed: null,
                  )
                else
                  IgnorePointer(
                    ignoring: _isAnyLoading,
                    child: Opacity(
                      opacity: _isAnyLoading ? 0.6 : 1,
                      child: SignInWithAppleButton(
                        key: const Key('login_apple'),
                        height: 52,
                        style: SignInWithAppleButtonStyle.black,
                        borderRadius: const BorderRadius.all(Radius.circular(16)),
                        onPressed: () => _signIn(SocialProvider.apple),
                      ),
                    ),
                  ),
              ],
              const SizedBox(height: 20),
              Text(
                '로그인하면 하루칩 서버에 계정이 만들어지고, 기기를 바꿔도 데이터가 그대로 이어져요.',
                style: AppTypography.bodyMuted.copyWith(
                  color: AppColors.protoSubtitle,
                  fontSize: 12,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 카카오/네이버/구글 브랜드 가이드 색을 따르는 소셜 로그인 버튼 (높이 52, 라운드 16 — 하루칩 공통 규격)
/// Google 브랜드 가이드의 4색 "G" 로고.
const _googleLogo = '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 48 48">
<path fill="#EA4335" d="M24 9.5c3.54 0 6.71 1.22 9.21 3.6l6.85-6.85C35.9 2.38 30.47 0 24 0 14.62 0 6.51 5.38 2.56 13.22l7.98 6.19C12.43 13.72 17.74 9.5 24 9.5z"/>
<path fill="#4285F4" d="M46.98 24.55c0-1.57-.15-3.09-.38-4.55H24v9.02h12.94c-.58 2.96-2.26 5.48-4.78 7.18l7.73 6c4.51-4.18 7.09-10.36 7.09-17.65z"/>
<path fill="#FBBC05" d="M10.53 28.59c-.48-1.45-.76-2.99-.76-4.59s.27-3.14.76-4.59l-7.98-6.19C.92 16.46 0 20.12 0 24c0 3.88.92 7.54 2.56 10.78l7.97-6.19z"/>
<path fill="#34A853" d="M24 48c6.48 0 11.93-2.13 15.89-5.81l-7.73-6c-2.15 1.45-4.92 2.3-8.16 2.3-6.26 0-11.57-4.22-13.47-9.91l-7.98 6.19C6.51 42.62 14.62 48 24 48z"/>
</svg>''';

class _SocialLoginButton extends StatelessWidget {
  const _SocialLoginButton({
    super.key,
    required this.label,
    required this.background,
    required this.foreground,
    required this.onPressed,
    this.borderColor,
    this.icon,
    this.letterMark,
    this.logo,
    this.loading = false,
  });

  final String label;
  final Color background;
  final Color foreground;
  final Color? borderColor;
  final IconData? icon;
  final String? letterMark;
  final Widget? logo;
  final bool loading;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final Widget leading = loading
        ? SizedBox(
            width: 20,
            height: 20,
            child: CircularProgressIndicator(strokeWidth: 2, color: foreground),
          )
        : logo != null
            ? logo!
            : icon != null
            ? Icon(icon, size: 20, color: foreground)
            : Text(
                letterMark ?? '',
                style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w900,
                    color: foreground,
                    height: 1),
              );
    return SizedBox(
      width: double.infinity,
      height: 52,
      child: ElevatedButton(
        onPressed: onPressed,
        style: ElevatedButton.styleFrom(
          backgroundColor: background,
          foregroundColor: foreground,
          disabledBackgroundColor: background.withValues(alpha: 0.6),
          disabledForegroundColor: foreground,
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: borderColor != null
                ? BorderSide(color: borderColor!, width: 1.2)
                : BorderSide.none,
          ),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            SizedBox(width: 22, child: Center(child: leading)),
            const SizedBox(width: 8),
            Flexible(
              child: Text(
                label,
                overflow: TextOverflow.ellipsis,
                style: AppTypography.button.copyWith(color: foreground),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
