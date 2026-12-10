package com.haruchip.domain.auth.dto;

import jakarta.validation.constraints.Size;

/**
 * POST /api/auth/social/{provider}
 *
 * <ul>
 *   <li>google : idToken 필수 (Flutter {@code account.authentication.idToken})</li>
 *   <li>kakao  : accessToken 필수 (카카오 SDK {@code OAuthToken.accessToken})</li>
 *   <li>naver  : accessToken 필수 (네이버 SDK 로그인 결과의 accessToken)</li>
 * </ul>
 * nickname 은 선택 — 비우면 소셜 프로필 이름을 쓴다.
 * <p>약관 동의(보안 리뷰 M-7): <b>처음 가입하는 경우</b> serviceTermsAgreed·privacyPolicyAgreed 가 true 여야
 * 계정이 만들어진다 (아니면 400 U003). 이미 가입한 사용자의 로그인에는 필요 없다.
 */
public record SocialLoginRequest(
        @Size(max = 8192) String idToken,
        @Size(max = 4096) String accessToken,
        @Size(max = 20) String nickname,
        Boolean serviceTermsAgreed,
        Boolean privacyPolicyAgreed,
        Boolean marketingAgreed,
        @Size(max = 4096) String authorizationCode,
        @Size(max = 128) String nonce
) {
    /** 토큰만 넘기는 기존 호출 호환 */
    public SocialLoginRequest(String idToken, String accessToken, String nickname) {
        this(idToken, accessToken, nickname, null, null, null, null, null);
    }

    public SocialLoginRequest(String idToken, String accessToken, String nickname,
                              Boolean serviceTermsAgreed, Boolean privacyPolicyAgreed, Boolean marketingAgreed) {
        this(idToken, accessToken, nickname, serviceTermsAgreed, privacyPolicyAgreed, marketingAgreed, null, null);
    }

    public boolean hasRequiredConsent() {
        return Boolean.TRUE.equals(serviceTermsAgreed) && Boolean.TRUE.equals(privacyPolicyAgreed);
    }

    @Override
    public String toString() {
        return "SocialLoginRequest[***]";
    }
}
