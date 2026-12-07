package com.haruchip.domain.sharedroom.dto;

import com.fasterxml.jackson.annotation.JsonInclude;
import com.haruchip.domain.sharedroom.entity.SharedRoomType;
import jakarta.validation.constraints.NotNull;
import jakarta.validation.constraints.Pattern;

import java.time.Instant;
import java.util.Map;

public final class SharedRoomDtos {

    private SharedRoomDtos() {
    }

    public static final String CODE_PATTERN = "^[A-Za-z0-9_:-]{4,128}$";

    /**
     * POST /api/shared-rooms/{code}/join
     * type=CATEGORY_PARTNER 면 partnerUserId(친구) 필수, code 는 "{categoryKey}_{작은ID}_{큰ID}".
     * type=MILITARY 면 공유 코드(MIL-XXXX-XXXX)를 아는 사람이 참가.
     */
    public record JoinRequest(@NotNull SharedRoomType type,
                              @Pattern(regexp = com.haruchip.domain.user.service.PublicUserIds.PATTERN) String partnerUserId) {
    }

    /** PUT /api/shared-rooms/{code}/payload — merge=true(기본)면 최상위 키만 덮어씀 */
    public record PayloadRequest(@NotNull Map<String, Object> payload, Boolean merge, Long expectedVersion) {
    }

    @JsonInclude(JsonInclude.Include.NON_NULL)
    public record SharedRoomResponse(String roomCode, SharedRoomType type, Map<String, Object> payload,
                                     Long version, String updatedBy, Instant updatedAt, boolean created) {
    }
}
