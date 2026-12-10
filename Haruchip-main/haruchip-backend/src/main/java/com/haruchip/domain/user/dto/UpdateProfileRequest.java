package com.haruchip.domain.user.dto;

import jakarta.validation.constraints.Pattern;
import jakarta.validation.constraints.Size;

/**
 * PATCH /api/users/me — null 인 필드는 바꾸지 않는다. profileImageUrl 을 "" 로 보내면 삭제.
 * tag 를 직접 고르면 (nickname, tag) 가 이미 쓰이는지 확인하고, 쓰이면 409(U004).
 */
public record UpdateProfileRequest(
        @Size(min = 2, max = 10) String nickname,
        @Pattern(regexp = "^[A-Za-z0-9]{4}$", message = "태그는 영문 대문자 또는 숫자 4자리입니다.") String tag,
        @Size(max = 1024) String profileImageUrl,
        @Size(max = 64) String avatarIcon
) {
}
