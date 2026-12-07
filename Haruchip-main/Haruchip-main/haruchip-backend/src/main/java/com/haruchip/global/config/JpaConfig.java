package com.haruchip.global.config;

import org.springframework.context.annotation.Bean;
import org.springframework.context.annotation.Configuration;
import org.springframework.data.auditing.DateTimeProvider;
import org.springframework.data.jpa.repository.config.EnableJpaAuditing;

import java.time.Clock;
import java.time.LocalDateTime;
import java.util.Optional;

/**
 * DB 에 저장하는 모든 시각은 UTC 기준 LocalDateTime 으로 통일한다.
 * (서버 OS 시간대가 KST 여도 created_at 이 UTC 로 찍히도록 감사 시각을 Clock(UTC) 에서 가져온다)
 * 클라이언트로 내려줄 때는 DTO 에서 'Z' 가 붙은 ISO-8601(Instant)로 변환한다.
 */
@Configuration
@EnableJpaAuditing(dateTimeProviderRef = "utcDateTimeProvider")
public class JpaConfig {

    @Bean
    public DateTimeProvider utcDateTimeProvider(Clock clock) {
        return () -> Optional.of(LocalDateTime.now(clock));
    }
}
