package com.haruchip.domain.user.dto;

import com.fasterxml.jackson.annotation.JsonInclude;
import com.haruchip.domain.user.entity.User;

/** 친구 검색 등 "남에게 보여주는" 프로필 — 이메일/가입경로 등 개인정보 제외 (OWASP §9-1). */
@JsonInclude(JsonInclude.Include.NON_NULL)
public record PublicUserResponse(
        String id,
        String nickname,
        String tag,
        String fullHandle,
        String profileImageUrl,
        String avatarIcon
) {
    public static PublicUserResponse from(User u) {
        return from(u, false);
    }

    public static PublicUserResponse from(User u, boolean showPhoto) {
        return new PublicUserResponse(u.getPublicId(), u.getNickname(), u.getTag(),
                u.fullHandle(), showPhoto ? u.getProfileImageUrl() : null, u.getAvatarIcon());
    }
}
