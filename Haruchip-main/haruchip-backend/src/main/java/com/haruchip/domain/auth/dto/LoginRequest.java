package com.haruchip.domain.auth.dto;

import jakarta.validation.constraints.Email;
import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.Size;

public record LoginRequest(
        @NotBlank @Email @Size(max = 255) String email,
        @NotBlank @Size(max = 64) String password
) {
    /** 모바일 키보드 자동완성이 붙이는 앞뒤 공백 제거 (검증 전에 실행됨) */
    public LoginRequest {
        if (email != null) email = email.strip();
    }

    @Override
    public String toString() {
        return "LoginRequest[email=" + email + "]";
    }
}
