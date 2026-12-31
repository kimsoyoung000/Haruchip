package com.haruchip.global.config;

import org.springframework.boot.context.properties.ConfigurationProperties;

/**
 * {@code haruchip.retention.*} — 보관 기간이 지난 데이터 영구 삭제 (soyung.md §29, 팀 결정 §22).
 *
 * <p>영구 삭제는 "실제로 실행하기 전 사람 확인"(CLAUDE.md ⑤) 대상이라 <b>기본은 꺼짐</b>.
 * 운영에서 켜려면 환경변수 {@code HARUCHIP_RETENTION_ENABLED=true}.
 *
 * @param enabled                매일 자동 삭제 on/off (기본 off)
 * @param withdrawnUserDays      탈퇴 후 계정·데이터 영구 삭제까지 (기본 15일)
 * @param loginHistoryDays       로그인 기록 보관 (기본 30일)
 * @param trashDays              휴지통 보관 (기본 15일 — 앱 TrashItem.retentionDays 와 같은 값)
 */
@ConfigurationProperties(prefix = "haruchip.retention")
public record RetentionProperties(
        Boolean enabled,
        Integer withdrawnUserDays,
        Integer loginHistoryDays,
        Integer trashDays
) {
    public RetentionProperties {
        if (enabled == null) enabled = false;
        if (withdrawnUserDays == null) withdrawnUserDays = 15;
        if (loginHistoryDays == null) loginHistoryDays = 30;
        if (trashDays == null) trashDays = 15;
        if (withdrawnUserDays < 1 || loginHistoryDays < 1 || trashDays < 1) {
            throw new IllegalArgumentException("haruchip.retention.*-days 는 1 이상이어야 합니다");
        }
    }
}
