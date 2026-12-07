package com.haruchip.domain.friend.dto;

import jakarta.validation.constraints.Size;

/** PUT /api/friends/{targetUserId}/alias — 빈 값이면 별명 해제 */
public record AliasBody(@Size(max = 20) String alias) {
}
