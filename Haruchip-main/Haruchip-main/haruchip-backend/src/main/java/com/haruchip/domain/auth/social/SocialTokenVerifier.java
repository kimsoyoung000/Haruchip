package com.haruchip.domain.auth.social;

import com.haruchip.domain.auth.dto.SocialLoginRequest;
import com.haruchip.domain.user.entity.AuthProvider;

/**
 * 소셜 토큰 검증기. Firebase 가 대신 해주던 "토큰이 진짜 그 플랫폼에서 우리 앱용으로 발급됐는가"를 서버가 직접 확인한다.
 * 검증 실패 시 {@code BusinessException(SOCIAL_TOKEN_INVALID)} 를 던진다.
 */
public interface SocialTokenVerifier {

    AuthProvider provider();

    SocialUserInfo verify(SocialLoginRequest request);
}
