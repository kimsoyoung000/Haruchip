package com.haruchip;

import org.springframework.boot.SpringApplication;
import org.springframework.boot.autoconfigure.SpringBootApplication;
import org.springframework.boot.autoconfigure.security.servlet.UserDetailsServiceAutoConfiguration;
import org.springframework.boot.context.properties.ConfigurationPropertiesScan;

import java.util.TimeZone;

// JWT 만 쓰므로 Spring 기본 계정(로그에 임시 비밀번호 출력)은 만들지 않는다
@SpringBootApplication(exclude = UserDetailsServiceAutoConfiguration.class)
@ConfigurationPropertiesScan
public class HaruchipApplication {

    public static void main(String[] args) {
        // 서버 OS 시간대(KST 등)와 무관하게 JVM·JDBC·DB 저장 시각을 UTC 로 통일한다.
        // (이게 없으면 JDBC 드라이버가 UTC LocalDateTime 을 KST 로 오인해 DB 에 9시간 빠진 값이 저장됨 — 2026-12-01 발견)
        TimeZone.setDefault(TimeZone.getTimeZone("UTC"));
        SpringApplication.run(HaruchipApplication.class, args);
    }
}
