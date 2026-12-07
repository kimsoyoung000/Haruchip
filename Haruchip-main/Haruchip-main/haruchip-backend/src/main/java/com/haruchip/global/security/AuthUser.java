package com.haruchip.global.security;

/**
 * JWT 에서 꺼낸 "현재 로그인 사용자". 컨트롤러에서
 * {@code @AuthenticationPrincipal AuthUser me} 로 받는다.
 */
public record AuthUser(Long id, String role) {
}
