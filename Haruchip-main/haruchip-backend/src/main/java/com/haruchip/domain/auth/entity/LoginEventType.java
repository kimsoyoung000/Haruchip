package com.haruchip.domain.auth.entity;

/** 로그인 이력 이벤트 종류 */
public enum LoginEventType {
    SIGNUP,        // 이메일 회원가입
    LOGIN,         // 이메일 로그인
    SOCIAL_LOGIN,  // 소셜 로그인 (최초 자동가입 포함 — newUser 로 구분)
    REFRESH,       // 토큰 갱신
    LOGOUT,        // 로그아웃
    WITHDRAW       // 회원 탈퇴
}
