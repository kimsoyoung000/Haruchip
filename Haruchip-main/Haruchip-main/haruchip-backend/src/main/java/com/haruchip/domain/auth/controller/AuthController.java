package com.haruchip.domain.auth.controller;

import com.haruchip.domain.auth.dto.AuthResponse;
import com.haruchip.domain.auth.dto.LoginRequest;
import com.haruchip.domain.auth.dto.RefreshRequest;
import com.haruchip.domain.auth.dto.SignupRequest;
import com.haruchip.domain.auth.dto.SocialLoginRequest;
import com.haruchip.domain.auth.service.AuthService;
import jakarta.validation.Valid;
import jakarta.validation.constraints.Email;
import jakarta.validation.constraints.NotBlank;
import lombok.RequiredArgsConstructor;
import org.springframework.http.HttpStatus;
import org.springframework.http.ResponseEntity;
import org.springframework.validation.annotation.Validated;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.bind.annotation.RestController;

import java.util.Map;

/**
 * 인증 API — 전부 비로그인 접근 허용 (SecurityConfig 참고).
 *
 * <pre>
 * POST /api/auth/signup              자체 회원가입          → 201 AuthResponse
 * POST /api/auth/login               이메일 로그인          → 200 AuthResponse
 * POST /api/auth/social/{provider}   google|kakao|naver     → 200 AuthResponse (isNewUser 로 신규 여부)
 * POST /api/auth/refresh             토큰 갱신(rotation)    → 200 AuthResponse
 * POST /api/auth/logout              현재 기기 로그아웃      → 204
 * GET  /api/auth/check-email?email=  이메일 중복 확인        → 200 {"available": true}
 * </pre>
 */
@Validated
@RestController
@RequestMapping("/api/auth")
@RequiredArgsConstructor
public class AuthController {

    private final AuthService authService;

    @PostMapping("/signup")
    public ResponseEntity<AuthResponse> signup(@Valid @RequestBody SignupRequest request) {
        return ResponseEntity.status(HttpStatus.CREATED).body(authService.signup(request));
    }

    @PostMapping("/login")
    public AuthResponse login(@Valid @RequestBody LoginRequest request) {
        return authService.login(request);
    }

    @PostMapping("/social/{provider}")
    public AuthResponse socialLogin(@PathVariable String provider, @Valid @RequestBody SocialLoginRequest request) {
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

    @GetMapping("/check-email")
    public Map<String, Boolean> checkEmail(@RequestParam @NotBlank @Email String email) {
        return Map.of("available", authService.isEmailAvailable(email));
    }
}
