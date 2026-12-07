package com.haruchip.domain.user.entity;

import com.haruchip.global.error.BusinessException;
import com.haruchip.global.error.ErrorCode;

import java.util.Locale;

/** 가입 경로. Flutter {@code AppUser.provider} 의 'local' | 'google' | 'kakao' | 'naver' 와 1:1. (애플 로그인은 2026-12-01 제거) */
public enum AuthProvider {
    LOCAL, GOOGLE, KAKAO, NAVER;

    /** 클라이언트에 내려줄 소문자 값 ('google') */
    public String toClient() {
        return name().toLowerCase(Locale.ROOT);
    }

    /** URL path 의 provider 문자열('google')을 enum 으로. 소셜만 허용한다. */
    public static AuthProvider fromSocialPath(String raw) {
        if (raw != null) {
            for (AuthProvider p : values()) {
                if (p != LOCAL && p.name().equalsIgnoreCase(raw.trim())) return p;
            }
        }
        throw new BusinessException(ErrorCode.UNSUPPORTED_PROVIDER);
    }
}
