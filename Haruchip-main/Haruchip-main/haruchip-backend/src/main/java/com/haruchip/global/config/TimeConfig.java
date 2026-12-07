package com.haruchip.global.config;

import org.springframework.context.annotation.Bean;
import org.springframework.context.annotation.Configuration;
import org.springframework.scheduling.annotation.EnableScheduling;

import java.time.Clock;

/** 시간 의존 로직(JWT 만료, 초대코드 만료 등)을 테스트에서 고정할 수 있게 Clock 을 빈으로 둔다. */
@Configuration
@EnableScheduling
public class TimeConfig {

    @Bean
    public Clock clock() {
        return Clock.systemUTC();
    }
}
