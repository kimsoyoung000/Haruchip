package com.haruchip.global.config;

import org.springframework.boot.context.properties.ConfigurationProperties;

import java.util.List;

/** {@code haruchip.cors.allowed-origins} — Flutter Web 개발 서버 등 허용 Origin. */
@ConfigurationProperties(prefix = "haruchip.cors")
public record CorsProperties(List<String> allowedOrigins) {
    public CorsProperties {
        if (allowedOrigins == null) allowedOrigins = List.of();
    }
}
