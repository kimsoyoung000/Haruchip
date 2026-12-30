package com.haruchip.domain.categoryshare.dto;

import com.fasterxml.jackson.annotation.JsonInclude;
import com.haruchip.domain.user.dto.PublicUserResponse;
import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.Size;

import java.time.Instant;
import java.util.Map;

/** Flutter {@code CategoryShareRequest.fromJson()} 규격 */
public final class CategoryShareDtos {

    private CategoryShareDtos() {
    }

    public record CreateRequest(
            @NotBlank @Size(max = 64) String recipientUserId,
            @NotBlank @Size(max = 32) String categoryKey,
            @Size(max = 16) String shareScope,
            @Size(max = 64) String sourceCategoryId,
            @Size(max = 50) String sourceCategoryName,
            @Size(max = 64) String targetTripId,
            @Size(max = 200) String targetTripTitle,
            @NotBlank @Size(max = 200) String sharedRoomCode,
            Map<String, Object> snapshotPayload
    ) {
    }

    @JsonInclude(JsonInclude.Include.NON_NULL)
    public record Response(
            String id,
            String categoryKey,
            String shareScope,
            String sourceCategoryId,
            String sourceCategoryName,
            String targetTripId,
            String targetTripTitle,
            String sharedRoomCode,
            String status,
            Map<String, Object> snapshotPayload,
            Long version,
            PublicUserResponse fromUser,
            PublicUserResponse toUser,
            String direction,
            Instant createdAt,
            Instant updatedAt,
            Instant respondedAt
    ) {
    }
}
