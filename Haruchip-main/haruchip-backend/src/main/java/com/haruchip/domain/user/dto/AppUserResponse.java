package com.haruchip.domain.user.dto;

import com.fasterxml.jackson.annotation.JsonInclude;
import com.haruchip.domain.user.entity.User;

import java.time.Instant;
import java.time.LocalDateTime;
import java.time.ZoneOffset;

/**
 * Flutter {@code AppUser.toJson()/fromJson()} 키 규격과 100% 동일한 응답.
 * (id 는 Dart 쪽이 String 이므로 문자열로 내려준다. uid/photoUrl 은 하위호환 별칭)
 * 시각은 '2026-12-01T09:00:00Z' 형태(UTC) — Dart DateTime.parse 가 UTC 로 정확히 해석한다.
 */
@JsonInclude(JsonInclude.Include.NON_NULL)
public record AppUserResponse(
        String id,
        String uid,
        String email,
        String provider,
        String nickname,
        String tag,
        String fullHandle,
        String profileImageUrl,
        String photoUrl,
        String avatarIcon,
        Instant marketingAgreedAt,
        boolean isDeleted,
        Instant createdAt,
        Boolean requiredTermsAgreed,
        Boolean nicknameConfirmed
) {
    public static AppUserResponse from(User u) {
        String id = u.getPublicId();
        return new AppUserResponse(
                id, id,
                u.getEmail() == null ? "" : u.getEmail(),
                u.getProvider().toClient(),
                u.getNickname(),
                u.getTag(),
                u.fullHandle(),
                u.getProfileImageUrl(),
                u.getProfileImageUrl(),
                u.getAvatarIcon(),
                utc(u.getMarketingAgreedAt()),
                u.isDeleted(),
                utc(u.getCreatedAt()),
                u.getRequiredTermsAgreedAt() != null,
                u.isNicknameConfirmed()
        );
    }

    private static Instant utc(LocalDateTime t) {
        return t == null ? null : t.toInstant(ZoneOffset.UTC);
    }
}
