import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../services/api/haruchip_api.dart';
import '../../../services/auth/auth_service.dart';

import '../../../services/storage/local_store.dart';
import '../../../services/storage/user_session.dart';
import '../models/legal_consent.dart';

const String _kLegalConsentStorageKey = 'haruchip_legal_consent_v1';

/// 법적 약관 동의 상태 관리 및 DB(로컬 + 하루칩 서버) 법적 로깅 노티파이어
class LegalConsentNotifier extends Notifier<LegalConsentState> {
  static const String storageKey = _kLegalConsentStorageKey;

  @override
  LegalConsentState build() {
    final store = ref.watch(localStoreProvider);
    ref.watch(userSessionProvider.select((s) => s.currentUser?.id));
    final raw = store.readString(_kLegalConsentStorageKey);
    if (raw != null && raw.isNotEmpty) {
      try {
        final decoded = jsonDecode(raw) as Map<String, dynamic>;
        return LegalConsentState.fromJson(decoded);
      } catch (_) {}
    }
    return const LegalConsentState();
  }

  /// 로그아웃·계정 전환 시 이전 계정의 약관 동의 캐시를 즉시 초기화한다.
  Future<void> resetOnSignOut() async {
    final store = ref.read(localStoreProvider);
    await store.remove(_kLegalConsentStorageKey);
    state = const LegalConsentState();
  }

  void toggleAll() {
    final nextVal = !state.allAgreed;
    final now = DateTime.now();
    state = state.copyWith(
      serviceTermsAgreed: nextVal,
      privacyPolicyAgreed: nextVal,
      marketingAgreed: nextVal,
      requiredTermsAgreedAt: nextVal ? now : state.requiredTermsAgreedAt,
      marketingAgreedAt: nextVal ? now : null,
      clearMarketingAgreedAt: !nextVal,
    );
    _persistLocal();
  }

  void toggleServiceTerms() {
    final next = !state.serviceTermsAgreed;
    state = state.copyWith(
      serviceTermsAgreed: next,
      requiredTermsAgreedAt:
          (next && state.privacyPolicyAgreed) ? DateTime.now() : null,
    );
    _persistLocal();
  }

  void togglePrivacyPolicy() {
    final next = !state.privacyPolicyAgreed;
    state = state.copyWith(
      privacyPolicyAgreed: next,
      requiredTermsAgreedAt:
          (next && state.serviceTermsAgreed) ? DateTime.now() : null,
    );
    _persistLocal();
  }

  /// [선택 1] 마케팅 수신 동의 토글 — ON 전환 시 동의 타임스탬프 기록
  DateTime? toggleMarketing() {
    final next = !state.marketingAgreed;
    final agreedAt = next ? DateTime.now() : null;
    state = state.copyWith(
      marketingAgreed: next,
      marketingAgreedAt: agreedAt,
      clearMarketingAgreedAt: !next,
    );
    _persistLocal();
    return agreedAt;
  }

  /// [동의하고 시작하기] 최종 확정 — 기기에 저장하고, 로그인 상태면 서버에도 기록한다.
  /// 약관 화면은 로그인 전에 나오므로 보통은 로그인 직후 [syncConsentToServer] 가 서버 기록을 맡는다.
  Future<DateTime?> commitConsentToDatabase({HaruchipApi? apiOverride}) async {
    if (!state.canProceed) return null;

    final now = DateTime.now();
    final marketingTs =
        state.marketingAgreed ? (state.marketingAgreedAt ?? now) : null;
    state = state.copyWith(
      requiredTermsAgreedAt: state.requiredTermsAgreedAt ?? now,
      marketingAgreedAt: marketingTs,
      clearMarketingAgreedAt: !state.marketingAgreed,
    );
    _persistLocal();

    await syncConsentToServer(apiOverride: apiOverride);
    return marketingTs;
  }

  void _persistLocal() {
    final store = ref.read(localStoreProvider);
    store.writeString(_kLegalConsentStorageKey, jsonEncode(state.toJson()));
  }

  /// 저장된 동의 내용을 서버(`PUT /api/users/me/consent`)에 기록 — 동의 시각은 서버가 남긴다.
  /// 로그인 전이거나 필수 약관 미동의면 아무것도 하지 않는다. 실패해도 앱 흐름은 막지 않는다.
  Future<bool> syncConsentToServer({HaruchipApi? apiOverride}) async {
    if (!state.canProceed) return false;
    final api = apiOverride ?? (AuthService.instance.isLoggedIn ? AuthService.instance.api : null);
    if (api == null) return false;
    try {
      await api.put<Map<String, dynamic>>('/api/users/me/consent', data: {
        'serviceTermsAgreed': state.serviceTermsAgreed,
        'privacyPolicyAgreed': state.privacyPolicyAgreed,
        'marketingAgreed': state.marketingAgreed,
      });
      return true;
    } catch (e) {
      debugPrint('LegalConsent server logging skipped/failed: $e');
      return false;
    }
  }
}

final legalConsentProvider =
    NotifierProvider<LegalConsentNotifier, LegalConsentState>(
  LegalConsentNotifier.new,
);
