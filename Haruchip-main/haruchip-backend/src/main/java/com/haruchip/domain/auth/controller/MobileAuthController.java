package com.haruchip.domain.auth.controller;

import com.haruchip.domain.auth.dto.AuthResponse;
import com.haruchip.domain.auth.dto.RefreshRequest;
import com.haruchip.domain.auth.dto.SocialLoginRequest;
import com.haruchip.domain.auth.service.AuthService;
import jakarta.validation.Valid;
import lombok.RequiredArgsConstructor;
import org.springframework.http.ResponseEntity;
import org.springframework.web.bind.annotation.*;

/** 모바일 인증 API v1. 기존 /api/auth 경로와 동일한 서비스·토큰 정책을 사용한다. */
@RestController
@RequestMapping("/api/v1/auth")
@RequiredArgsConstructor
public class MobileAuthController {
    private final AuthService authService;

    @PostMapping("/login/{provider}")
    public AuthResponse login(@PathVariable String provider, @Valid @RequestBody SocialLoginRequest request) {
        return authService.socialLogin(provider, request);
    }

    @PostMapping("/refresh")
    public AuthResponse refresh(@Valid @RequestBody RefreshRequest request) {
        return authService.refresh(request.refreshToken());
    }

    @PostMapping("/logout")
    public ResponseEntity<Void> logout(@Valid @RequestBody RefreshRequest request) {
        authService.logout(request.refreshToken());
        return ResponseEntity.noContent().build();
    }
}
