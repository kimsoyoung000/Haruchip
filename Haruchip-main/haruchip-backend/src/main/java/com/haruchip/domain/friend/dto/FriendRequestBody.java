package com.haruchip.domain.friend.dto;

import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.Pattern;

/** POST /api/friends/requests — 대상 사용자 ID (서버 사용자 ID 문자열) */
public record FriendRequestBody(@NotBlank @Pattern(regexp = com.haruchip.domain.user.service.PublicUserIds.PATTERN) String targetUserId) {
}
