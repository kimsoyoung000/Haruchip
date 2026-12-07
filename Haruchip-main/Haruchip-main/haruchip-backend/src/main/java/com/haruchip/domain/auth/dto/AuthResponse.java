package com.haruchip.domain.auth.dto;

import com.haruchip.domain.user.dto.AppUserResponse;

/**
 * 로그인/회원가입/토큰 갱신 공통 응답.
 * Flutter 는 accessToken·refreshToken 을 flutter_secure_storage 에 저장한다 (CLAUDE.md §9-7).
 *
 * @param isNewUser true 면 방금 가입한 계정 → 온보딩(약관/카테고리 선택)으로 보낸다
 */
public record AuthResponse(
        String accessToken,
        String refreshToken,
        String tokenType,
        long expiresIn,
        boolean isNewUser,
        AppUserResponse user
) {
}
