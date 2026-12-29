package com.haruchip.domain.friend.dto;

import com.fasterxml.jackson.annotation.JsonInclude;
import com.haruchip.domain.friend.entity.FriendRelationship;
import com.haruchip.domain.user.dto.PublicUserResponse;

import java.time.Instant;
import java.time.ZoneOffset;
import java.util.Locale;

/** Flutter {@code FriendRelationship.fromJson()} 규격: id, targetUser, status(소문자), alias, createdAt */
@JsonInclude(JsonInclude.Include.NON_NULL)
public record FriendResponse(
        String id,
        PublicUserResponse targetUser,
        String status,
        String alias,
        Instant createdAt,
        Instant remindedAt
) {
    public static FriendResponse from(FriendRelationship r) {
        return new FriendResponse(
                "rel_" + r.getTarget().getPublicId(),
                PublicUserResponse.from(r.getTarget(), r.getStatus() == com.haruchip.domain.friend.entity.FriendStatus.ACCEPTED),
                r.getStatus().name().toLowerCase(Locale.ROOT),
                r.getAlias(),
                r.getCreatedAt() == null ? null : r.getCreatedAt().toInstant(ZoneOffset.UTC),
                r.getRemindedAt() == null ? null : r.getRemindedAt().toInstant(ZoneOffset.UTC));
    }
}
