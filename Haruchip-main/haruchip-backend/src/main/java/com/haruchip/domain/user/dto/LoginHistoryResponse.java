package com.haruchip.domain.user.dto;

import com.fasterxml.jackson.annotation.JsonInclude;
import com.haruchip.domain.auth.entity.LoginHistory;

import java.time.Instant;
import java.time.ZoneOffset;

/** GET /api/users/me/login-history 항목 */
@JsonInclude(JsonInclude.Include.NON_NULL)
public record LoginHistoryResponse(
        String eventType,
        String provider,
        boolean success,
        boolean newUser,
        String failureCode,
        String ipAddress,
        String userAgent,
        Instant createdAt
) {
    public static LoginHistoryResponse from(LoginHistory h) {
        return new LoginHistoryResponse(h.getEventType().name(),
                h.getProvider() == null ? null : h.getProvider().toClient(),
                h.isSuccess(), h.isNewUser(), h.getFailureCode(), h.getIpAddress(), h.getUserAgent(),
                h.getCreatedAt().toInstant(ZoneOffset.UTC));
    }
}
