import 'dart:io' show Platform;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'core/theme/app_font_settings_provider.dart';
import 'design_system/colors.dart';
import 'features/calendar/data/room_remote.dart';
import 'features/onboarding/screens/splash_screen.dart';
import 'features/onboarding/screens/login_screen.dart';
import 'features/widgets/logic/home_widget_data.dart';
import 'features/widgets/providers/home_widget_provider.dart';
import 'features/widgets/services/home_widget_sync_service.dart';
import 'models/user/app_user.dart';
import 'services/api/haruchip_api.dart';
import 'services/api/token_store.dart';
import 'services/auth/auth_service.dart';
import 'services/auth/kakao_auth_service.dart';
import 'services/calendar/external_calendar_push_service.dart';
import 'services/calendar/google_calendar_client.dart';
import 'services/storage/item_sync_remote.dart';
import 'services/storage/local_store.dart';
import 'services/storage/user_data_remote.dart';
import 'services/storage/user_scoped_local_store.dart';
import 'services/storage/user_session.dart';

final _appNavigatorKey = GlobalKey<NavigatorState>();

/// 전역 스크롤바 비노출 및 마우스/터치 드래그 제스처 인에이블러
class HaruAppScrollBehavior extends MaterialScrollBehavior {
  const HaruAppScrollBehavior();

  @override
  Set<PointerDeviceKind> get dragDevices => {
        PointerDeviceKind.touch,
        PointerDeviceKind.mouse,
        PointerDeviceKind.trackpad,
        PointerDeviceKind.stylus,
      };

  @override
  ScrollPhysics getScrollPhysics(BuildContext context) {
    return const BouncingScrollPhysics(parent: AlwaysScrollableScrollPhysics());
  }

  @override
  Widget buildScrollbar(
    BuildContext context,
    Widget child,
    ScrollableDetails details,
  ) {
    return child;
  }
}

/// 하루칩 백엔드(Spring Boot + MariaDB)에 연결해 앱을 시작한다. (2026-12-01 Firebase 완전 제거)
///
/// 1. 보안 저장소의 토큰으로 API 클라이언트를 만들고 [AuthService] 에 연결
/// 2. 카카오 SDK 초기화 (키가 주입된 경우에만)
/// 3. 저장된 토큰이 있으면 로그인 상태 복원 (`GET /api/users/me`, 최대 5초 — 서버가 꺼져 있어도 앱은 뜬다)
/// 4. 카테고리/일정/휴지통은 계정별 로컬 캐시 + 서버(`/api/users/me/app-data`) 동기화,
///    모임방은 서버(`/api/rooms`) 주기 동기화
///
/// 서버 주소: `--dart-define=HARUCHIP_API_BASE_URL=...` (없으면 로컬 개발 서버, api_config.dart 참고)
void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // 카테고리/일정/휴지통 로컬 저장소 — Notifier.build()가 동기로 읽을 수
  // 있도록 runApp 전에 미리 로드한다.
  final prefs = await SharedPreferences.getInstance();

  final api = HaruchipApi(tokens: SecureTokenStore());
  AuthService.instance.configure(api, onSessionExpired: () {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (AuthService.instance.isLoggedIn) return;
      _appNavigatorKey.currentState?.pushAndRemoveUntil(
        MaterialPageRoute(builder: (_) => const LoginScreen()), (_) => false,
      );
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }, onAccountDeleted: (uid) async {
    // 다른 계정의 기기 캐시는 유지하고 탈퇴한 계정의 로컬 데이터만 제거한다.
    final keys = prefs.getKeys().where((key) => key.startsWith('u.$uid.')).toList();
    for (final key in keys) {
      await prefs.remove(key);
    }
  });
  // 구글 캘린더 실제 전송 (soyung.md §30) — Android·iOS 에서만. 구글 이벤트 ID 매핑은 이 기기에만 저장.
  if (!kIsWeb && (Platform.isAndroid || Platform.isIOS)) {
    ExternalCalendarPushService.instance.configureGoogle(
      auth: const SdkGoogleCalendarAuth(),
      api: GoogleCalendarApi(),
      eventIds: GoogleEventIdStore(SharedPrefsLocalStore(prefs)),
    );
  }
  try {
    await KakaoAuthService.instance.init();
  } catch (_) {
    // 카카오 키 오류여도 앱은 뜬다 — 카카오 버튼에서 안내
  }
  await AuthService.instance.restoreSession().timeout(const Duration(seconds: 5), onTimeout: () {});

  final container = ProviderContainer(
    overrides: [
      baseLocalStoreProvider.overrideWithValue(SharedPrefsLocalStore(prefs)),
      // 카테고리·일정·휴지통은 항목별 API(`/api/users/me/{categories,schedules,trash}`),
      // 나머지 설정은 `/api/users/me/app-data` 덩어리 저장 (soyung.md §25)
      userDataRemoteProvider.overrideWithValue(ItemSyncUserDataRemote(
        legacy: ApiUserDataRemote(api),
        transport: ApiItemSyncTransport(api),
      )),
      // 카테고리/일정/휴지통은 로그인한 계정별로 분리 저장하고 서버에
      // 동기화한다. 계정이 바뀌면 이 Provider가 새로
      // 만들어져 저장된 데이터로 다시 그려진다.
      localStoreProvider.overrideWith(
        (ref) => UserScopedLocalStore(
          base: ref.watch(baseLocalStoreProvider),
          uid: ref.watch(userSessionProvider.select((s) => s.uid)),
          remote: ref.watch(userDataRemoteProvider),
        ),
      ),
      // 모임방 서버 동기화 (로그인 시, 주기적 새로고침)
      roomRemoteProvider.overrideWithValue(
        ApiRoomRemote(api, authChanges: backendRoomUserChanges()),
      ),
    ],
  );
  // 로그인/로그아웃·앱 시작 시 복원된 세션 모두 같은 경로로 서버 데이터를 불러온다.
  container.read(userSessionProvider.notifier).start(
        AuthService.instance.authStateChanges
            .map((u) => u == null ? null : AuthIdentity.fromAppUser(u)),
      );
  runApp(UncontrolledProviderScope(container: container, child: const HaruChipApp()));
  _startHomeWidgetSync(container);
}

/// 일정·위젯 설정이 바뀔 때마다 Android 홈 화면 위젯을 갱신한다 (soyung.md §26).
/// iOS(WidgetKit)는 아직 없어서 Android 에서만 동작한다. 갱신은 한 번에 하나씩 순서대로.
void _startHomeWidgetSync(ProviderContainer container) {
  if (kIsWeb || !Platform.isAndroid) return;
  final service = HomeWidgetSyncService();
  var chain = Future<void>.value();
  container.listen<HomeWidgetSnapshot>(
    homeWidgetSnapshotProvider,
    (_, next) => chain = chain.then((_) => service.push(next)),
    fireImmediately: true,
  );
}

class HaruChipApp extends ConsumerWidget {
  const HaruChipApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final fontSettings = ref.watch(appFontSettingsProvider);

    return MaterialApp(
      title: '하루칩',
      navigatorKey: _appNavigatorKey,
      debugShowCheckedModeBanner: false,
      scrollBehavior: const HaruAppScrollBehavior(),
      // 폰 글씨 크기 설정 + 앱 내 글자 크기 설정을 합산하되 최대 1.3배까지만 — 그 이상은 레이아웃이 깨진다.
      // (반응형 점검 테스트도 1.3배 기준: test/responsive/)
      builder: (context, child) {
        final mq = MediaQuery.of(context);
        final combinedScale =
            (mq.textScaler.scale(1.0) * fontSettings.fontSize.scale)
                .clamp(0.85, 1.3);
        return MediaQuery(
          data: mq.copyWith(textScaler: TextScaler.linear(combinedScale)),
          child: child!,
        );
      },
      theme: ThemeData(
        useMaterial3: true,
        fontFamily: fontSettings.fontFamily.fontFamily,
        scaffoldBackgroundColor: AppColors.cleanCanvasBg,
        colorScheme: ColorScheme.fromSeed(
          seedColor: AppColors.chipGoldOutline,
          primary: AppColors.chipYellowText,
          surface: AppColors.cleanWhiteBg,
        ),
      ),
      home: const AuthGate(),
    );
  }
}

/// 앱 시작 지점에서 하루칩 로그인 세션을 확인해 스플래시 완료 후 어디로
/// 전환할지 결정한다.
///
/// 모든 유저는 앱 진입 시 브랜드 경험(로고 및 "하루의 소중한 조각들을 담아봐요")
/// 스플래시를 경험하며, 스플래시 종료 시:
/// - 기존 로그인 세션이 유지된 유저 → 즉시 [MainShellScreen]으로 진입
/// - 최초 진입 또는 미인증 유저 → 로그인 화면으로 연결, 인증 성공 전 다음 단계 차단
class AuthGate extends StatelessWidget {
  const AuthGate({super.key});

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<AppUser?>(
      stream: AuthService.instance.authStateChanges,
      initialData: AuthService.instance.currentUser,
      builder: (context, snapshot) {
        final isLoggedIn = snapshot.data != null;
        return SplashScreen(isLoggedIn: isLoggedIn);
      },
    );
  }
}
