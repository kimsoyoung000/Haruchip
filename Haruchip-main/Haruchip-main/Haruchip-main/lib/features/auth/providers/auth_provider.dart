import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../models/user/app_user.dart';
import '../../../services/api/haruchip_api.dart';
import '../../../services/auth/auth_service.dart';

/// 로그인 상태 스트림 (하루칩 백엔드 세션 기준, Firebase 제거)
final authStateChangesProvider = StreamProvider<AppUser?>((ref) {
  return AuthService.instance.authStateChanges;
});

/// 현재 로그인 사용자 (비로그인/게스트면 null)
final currentUserProvider = Provider<AppUser?>((ref) {
  final asyncUser = ref.watch(authStateChangesProvider);
  return asyncUser.valueOrNull ?? AuthService.instance.currentUser;
});

/// 인증 서비스 인스턴스 Provider
final authServiceProvider = Provider<AuthService>((ref) {
  return AuthService.instance;
});

/// 백엔드 API 클라이언트. 앱은 main() 에서 연결, 테스트/비로그인 개발 환경에서는 null → 기기 로컬로만 동작.
final haruchipApiProvider = Provider<HaruchipApi?>((ref) => AuthService.instance.api);
