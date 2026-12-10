package com.haruchip.global.config;

import com.fasterxml.jackson.databind.ObjectMapper;
import com.haruchip.global.ratelimit.RateLimitFilter;
import com.haruchip.global.ratelimit.RateLimiter;
import com.haruchip.global.ratelimit.RequestSizeLimitFilter;
import com.haruchip.global.security.ActiveUserChecker;
import com.haruchip.global.security.JwtAuthenticationFilter;
import com.haruchip.global.security.JwtTokenProvider;
import com.haruchip.global.security.RestAuthenticationEntryPoint;
import lombok.RequiredArgsConstructor;
import org.springframework.context.annotation.Bean;
import org.springframework.context.annotation.Configuration;
import org.springframework.http.HttpMethod;
import org.springframework.security.config.annotation.web.builders.HttpSecurity;
import org.springframework.security.config.annotation.web.configurers.AbstractHttpConfigurer;
import org.springframework.security.config.http.SessionCreationPolicy;
import org.springframework.security.crypto.bcrypt.BCryptPasswordEncoder;
import org.springframework.security.crypto.password.PasswordEncoder;
import org.springframework.security.web.SecurityFilterChain;
import org.springframework.security.web.authentication.UsernamePasswordAuthenticationFilter;
import org.springframework.web.cors.CorsConfiguration;
import org.springframework.web.cors.CorsConfigurationSource;
import org.springframework.web.cors.UrlBasedCorsConfigurationSource;

import java.util.List;

/**
 * Stateless JWT 보안 설정.
 * Firestore Security Rules 의 "기본 거부 + 본인만 접근" 원칙을 그대로 옮긴다 (CLAUDE.md §9-1).
 */
@Configuration
@RequiredArgsConstructor
public class SecurityConfig {

    private final JwtTokenProvider tokenProvider;
    private final RestAuthenticationEntryPoint entryPoint;
    private final CorsProperties corsProperties;
    private final ActiveUserChecker activeUserChecker;
    private final RateLimiter rateLimiter;
    private final RateLimitProperties rateLimitProperties;
    private final ObjectMapper objectMapper;

    @Bean
    public SecurityFilterChain securityFilterChain(HttpSecurity http) throws Exception {
        http
                .csrf(AbstractHttpConfigurer::disable)          // 쿠키 세션을 쓰지 않는 순수 토큰 API
                .formLogin(AbstractHttpConfigurer::disable)
                .httpBasic(AbstractHttpConfigurer::disable)
                .cors(c -> c.configurationSource(corsConfigurationSource()))
                .sessionManagement(s -> s.sessionCreationPolicy(SessionCreationPolicy.STATELESS))
                .exceptionHandling(e -> e.authenticationEntryPoint(entryPoint).accessDeniedHandler(entryPoint))
                .authorizeHttpRequests(auth -> auth
                        .requestMatchers(HttpMethod.POST,
                                "/api/auth/signup",
                                "/api/auth/login",
                                "/api/auth/social/*",
                                "/api/auth/refresh",
                                "/api/auth/logout",
                                "/api/v1/auth/login/*",
                                "/api/v1/auth/refresh",
                                "/api/v1/auth/logout").permitAll()
                        .requestMatchers(HttpMethod.GET, "/api/auth/check-email", "/api/health").permitAll()
                        // 업로드 이미지 조회는 공개 (이미지 위젯이 인증 헤더를 못 붙임 — 파일명은 추측 불가능한 UUID)
                        .requestMatchers("/error").permitAll()
                        .anyRequest().authenticated())               // 그 외는 전부 기본 거부
                .addFilterBefore(new JwtAuthenticationFilter(tokenProvider, activeUserChecker),
                        UsernamePasswordAuthenticationFilter.class)
                // 본문 크기 상한은 인증보다 먼저, 시도 횟수 제한은 인증 뒤(사용자 기준 키를 쓰려고)
                .addFilterBefore(new RequestSizeLimitFilter(rateLimitProperties.maxJsonBodyKb() * 1024L, objectMapper),
                        JwtAuthenticationFilter.class)
                .addFilterAfter(new RateLimitFilter(rateLimiter, rateLimitProperties, objectMapper),
                        JwtAuthenticationFilter.class);
        return http.build();
    }

    @Bean
    public PasswordEncoder passwordEncoder() {
        return new BCryptPasswordEncoder();
    }

    private CorsConfigurationSource corsConfigurationSource() {
        CorsConfiguration config = new CorsConfiguration();
        config.setAllowedOriginPatterns(corsProperties.allowedOrigins());
        config.setAllowedMethods(List.of("GET", "POST", "PUT", "PATCH", "DELETE", "OPTIONS"));
        config.setAllowedHeaders(List.of("Authorization", "Content-Type"));
        config.setMaxAge(3600L);
        UrlBasedCorsConfigurationSource source = new UrlBasedCorsConfigurationSource();
        source.registerCorsConfiguration("/api/**", config);
        return source;
    }
}
