import 'dart:async';
import 'dart:developer' as developer;

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../models/user/app_user.dart';
import 'local_store.dart';
import 'user_data_remote.dart';
import 'user_scoped_local_store.dart';

/// 로그인한 사용자 인증 식별 브리지 (하루칩 서버 세션/테스트 주입 → `AppUser` 변환용).
class AuthIdentity {
  const AuthIdentity({
    required this.uid,
    this.name,
    this.email,
    this.provider,
    this.profileImageUrl,
    this.createdAt,
    this.serverUser,
  });

  /// 서버가 내려준 사용자로 만든다 — 닉네임·태그 등 서버 값을 그대로 쓴다.
  factory AuthIdentity.fromAppUser(AppUser user) => AuthIdentity(
        uid: user.id,
        name: user.nickname,
        email: user.email,
        provider: user.provider,
        profileImageUrl: user.profileImageUrl,
        createdAt: user.createdAt,
        serverUser: user,
      );

  /// 서버 응답 원본 (있으면 [toAppUser] 가 그대로 돌려준다)
  final AppUser? serverUser;

  final String uid;
  final String? name;
  final String? email;
  final String? provider;
  final String? profileImageUrl;
  final DateTime? createdAt;

  /// 단일 표준 `AppUser` 모델로 변환
  AppUser toAppUser({
    String? tag,
    DateTime? marketingAgreedAt,
  }) {
    final server = serverUser;
    if (server != null) return server;
    final trimmedName = name?.trim();
    return AppUser(
      id: uid,
      email: email ?? '',
      provider: provider ?? 'local',
      nickname: (trimmedName != null && trimmedName.isNotEmpty)
          ? trimmedName
          : '하루칩 여행자',
      tag: (tag != null && isValidBattleTag(tag)) ? tag : generateBattleTag(),
      profileImageUrl: profileImageUrl,
      marketingAgreedAt: marketingAgreedAt,
      isDeleted: false,
      createdAt: createdAt ?? DateTime.now(),
    );
  }
}

/// 현재 데이터가 어느 계정 기준인지. [currentUser] / [uid]가 null이면 게스트(기기 로컬).
class UserSession {
  const UserSession({
    this.uid,
    this.currentUser,
    this.ready = true,
  });

  final String? uid;

  /// 로그인된 단일 표준 사용자 모델 (`AppUser`)
  final AppUser? currentUser;

  /// 로그인 직후 서버 데이터를 불러오는 동안 false.
  final bool ready;

  String? get resolvedUid => currentUser?.id ?? uid;
}

/// 기기 로컬 저장소(계정 구분 없는 원본). 앱은 `main()`에서 SharedPreferences로 override.
final baseLocalStoreProvider = Provider<LocalStore>((ref) => InMemoryLocalStore());

/// 원격 저장소. 로그인 전/테스트에서는 null → 서버 동기화 없이 로컬만 동작.
final userDataRemoteProvider = Provider<UserDataRemote?>((ref) => null);

final userSessionProvider =
    NotifierProvider<UserSessionNotifier, UserSession>(UserSessionNotifier.new);

/// 로그인 상태 변화에 따라 "데이터를 어느 계정 기준으로 읽고 쓸지"를 바꾼다.
///
/// 로그인 → 서버(`/api/users/me/app-data`)에서 저장된 데이터를 내려받아 계정별 로컬
/// 캐시에 채운 뒤 [state]를 바꾼다. 이 값을 보는 [localStoreProvider]가 새로 만들어지면서
/// 카테고리·일정·휴지통 Provider가 저장된 데이터로 다시 그려진다.
/// 로그아웃 → 게스트 범위로 돌아가 이전 계정 데이터가 화면에 남지 않는다.
class UserSessionNotifier extends Notifier<UserSession> {
  StreamSubscription<AuthIdentity?>? _sub;
  int _generation = 0;
  Completer<void> _ready = Completer<void>()..complete();

  @override
  UserSession build() {
    ref.onDispose(() => _sub?.cancel());
    return const UserSession();
  }

  /// 로그인 상태 스트림을 구독한다 (앱: AuthService.authStateChanges, 테스트: 직접 주입).
  void start(Stream<AuthIdentity?> authChanges) {
    _sub?.cancel();
    _sub = authChanges.listen(onAuthChanged);
  }

  /// 진행 중인 로그인 데이터 불러오기가 끝날 때까지 기다린다.
  Future<void> waitUntilReady({Duration timeout = const Duration(seconds: 10)}) =>
      _ready.future.timeout(timeout, onTimeout: () {});

  Future<void> onAuthChanged(AuthIdentity? user) async {
    final gen = ++_generation;
    if (user == null) {
      _complete();
      state = const UserSession();
      return;
    }
    if (state.uid == user.uid && state.ready) {
      // 같은 계정의 프로필 갱신(닉네임 변경 등)은 데이터 재다운로드 없이 사용자 정보만 바꾼다
      state = UserSession(uid: user.uid, currentUser: user.toAppUser());
      return;
    }
    // TODO(TEMP_DEV_LOGIN): 출시 전 삭제 — 시작
    if (kDebugMode && user.provider == 'dev_local') {
      state = UserSession(uid: user.uid, currentUser: user.toAppUser());
      _complete();
      return;
    }
    // TODO(TEMP_DEV_LOGIN): 출시 전 삭제 — 끝
    _ready = Completer<void>();
    final base = ref.read(baseLocalStoreProvider);
    final remote = ref.read(userDataRemoteProvider);
    final hadLocalCacheBeforeHydrate = LocalStoreKeys.all.any(
      (k) => base.readString(UserScopedLocalStore.scopedKey(user.uid, k)) != null,
    );
    // 이미 로컬 캐시가 있는 계정은 즉시 화면을 보여주고, 캐시가 비어 있는 최초/원격 로딩 시에만
    // 스켈레톤 상태를 알린다 (기존 uid는 유지해 localStoreProvider 조기 재생성을 방지).
    if (remote != null && !hadLocalCacheBeforeHydrate) {
      state = UserSession(
        uid: state.uid,
        currentUser: state.currentUser,
        ready: false,
      );
    }
    var hydrated = true;
    try {
      await _hydrate(user);
    } catch (e) {
      hydrated = false;
      developer.log('hydrate failed: $e', name: 'Haruchip.UserSession');
    }
    if (gen != _generation) {
      _complete();
      return; // 그 사이 다른 로그인/로그아웃이 있었다
    }
    // 서버에서 못 불러왔는데(오프라인 등) 이 기기에 이 계정의 캐시도 없으면, 빈 상태로
    // 계정 범위에 들어가 서버의 기존 데이터를 덮어쓸 수 있다 → 게스트 범위로 둔다.
    final hasCache = LocalStoreKeys.all.any(
      (k) => base.readString(UserScopedLocalStore.scopedKey(user.uid, k)) != null,
    );
    state = (hydrated || hasCache)
        ? UserSession(uid: user.uid, currentUser: user.toAppUser(), ready: true)
        : const UserSession(ready: true);
    _complete();
  }

  void _complete() {
    if (!_ready.isCompleted) _ready.complete();
  }

  Future<void> _hydrate(AuthIdentity user) async {
    final remote = ref.read(userDataRemoteProvider);
    if (remote == null) return;
    final base = ref.read(baseLocalStoreProvider);

    await remote.ensureUserDoc(
      uid: user.uid,
      name: user.name,
      email: user.email,
      provider: user.provider,
    );
    final saved = await remote.loadAll(user.uid);

    if (saved.isNotEmpty) {
      // 기존 계정(다른 기기에서 쓰던 데이터 포함): 서버 값을 이 계정의 로컬 캐시에 채운다.
      for (final key in LocalStoreKeys.all) {
        final value = saved[key];
        final local = UserScopedLocalStore.scopedKey(user.uid, key);
        if (value != null) {
          await base.writeString(local, value);
        } else {
          await base.remove(local);
        }
      }
      return;
    }

    // 서버에 데이터가 없는 새 계정: 로그인 전에 이 기기에서 만든 데이터를 계정으로 옮긴다.
    // (옮긴 뒤 게스트 키는 지워서 다음에 로그인하는 다른 계정이 물려받지 않게 한다.)
    for (final key in LocalStoreKeys.all) {
      final guest = base.readString(key);
      if (guest == null) continue;
      await remote.save(user.uid, key, guest);
      await base.writeString(UserScopedLocalStore.scopedKey(user.uid, key), guest);
      await base.remove(key);
    }
  }
}
