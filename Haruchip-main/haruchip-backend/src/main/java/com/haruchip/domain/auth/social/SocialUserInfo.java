package com.haruchip.domain.auth.social;

import com.haruchip.domain.user.entity.AuthProvider;

/** 소셜 플랫폼이 "검증해준" 사용자 정보. providerId 는 플랫폼 내 고유·불변 ID(sub). */
public record SocialUserInfo(
        AuthProvider provider,
        String providerId,
        String email,
        String name,
        String profileImageUrl,
        String appleEncryptedRefreshToken
) {
    public SocialUserInfo(AuthProvider provider, String providerId, String email, String name, String profileImageUrl) {
        this(provider, providerId, email, name, profileImageUrl, null);
    }

    @Override public String toString() { return "SocialUserInfo[redacted]"; }
}
