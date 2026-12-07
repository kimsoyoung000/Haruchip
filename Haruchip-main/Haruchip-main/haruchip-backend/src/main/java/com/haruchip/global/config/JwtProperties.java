package com.haruchip.global.config;

import org.springframework.boot.context.properties.ConfigurationProperties;
import org.springframework.validation.annotation.Validated;

import jakarta.validation.constraints.NotBlank;
import java.time.Duration;

/**
 * {@code haruchip.jwt.*} — 시크릿은 반드시 환경변수(JWT_SECRET)로 주입한다 (CLAUDE.md §3).
 *
 * @param secret              HS256 서명 키. Base64 로 인코딩된 32바이트(256bit) 이상
 * @param issuer              토큰 발급자(iss)
 * @param accessTokenTtl      Access 토큰 유효기간 (기본 30분)
 * @param refreshTokenTtl     Refresh 토큰 유효기간 (기본 14일)
 */
@Validated
@ConfigurationProperties(prefix = "haruchip.jwt")
public record JwtProperties(
        @NotBlank String secret,
        @NotBlank String issuer,
        Duration accessTokenTtl,
        Duration refreshTokenTtl
) {
    public JwtProperties {
        if (accessTokenTtl == null) accessTokenTtl = Duration.ofMinutes(30);
        if (refreshTokenTtl == null) refreshTokenTtl = Duration.ofDays(14);
    }
}
