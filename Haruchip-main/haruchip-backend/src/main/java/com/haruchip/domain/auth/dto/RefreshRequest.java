package com.haruchip.domain.auth.dto;

import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.Size;

/** /api/auth/refresh, /api/auth/logout 공용 */
public record RefreshRequest(@NotBlank @Size(max = 512) String refreshToken) {
    @Override
    public String toString() {
        return "RefreshRequest[***]";
    }
}
