package com.haruchip.global.config;

import org.springframework.boot.context.properties.ConfigurationProperties;

/**
 * {@code haruchip.rate-limit.*} — 시도 횟수 제한 (보안 리뷰 H-2, M-2, M-4).
 * 숫자는 "기간(windowSeconds) 안에 허용하는 최대 횟수". 초과하면 429.
 *
 * @param enabled               전체 on/off (기본 on)
 * @param loginPerIp            IP 당 로그인 시도 (1분)
 * @param loginFailuresPerEmail 계정 당 로그인 실패 — 넘으면 15분 잠금
 * @param signupPerIp           IP 당 가입 (1시간)
 * @param socialPerIp           IP 당 소셜 로그인 (1분)
 * @param refreshPerIp          IP 당 토큰 갱신 (1분)
 * @param checkEmailPerIp       IP 당 이메일 중복확인 (1분)
 * @param joinPerUser           사용자 당 초대코드/공유코드 참가 시도 (1분)
 * @param friendRequestPerUser  사용자 당 친구 요청 (1시간)
 * @param searchPerUser         사용자 당 사용자 검색 (1분)
 * @param devicePerUser         사용자 당 기기 토큰 등록 (1시간)
 * @param categoryShareOpsPerUser 사용자 당 카테고리 연동 요청/수락/거절 (1분)
 * @param categoryShareCooldownSeconds 같은 상대·같은 공유방에 연동 요청을 다시 보내기까지 기다리는 시간(초). 0 이면 끔
 * @param uploadsPerDay         사용자 당 하루 업로드 개수
 * @param uploadBytesTotalMb    사용자 당 총 업로드 용량(MB)
 * @param maxJsonBodyKb         JSON 요청 본문 최대 크기(KB)
 */
@ConfigurationProperties(prefix = "haruchip.rate-limit")
public record RateLimitProperties(
        Boolean enabled,
        Integer loginPerIp,
        Integer loginFailuresPerEmail,
        Integer signupPerIp,
        Integer socialPerIp,
        Integer refreshPerIp,
        Integer checkEmailPerIp,
        Integer joinPerUser,
        Integer friendRequestPerUser,
        Integer searchPerUser,
        Integer devicePerUser,
        Integer categoryShareOpsPerUser,
        Integer categoryShareCooldownSeconds,
        Integer uploadsPerDay,
        Integer uploadBytesTotalMb,
        Integer maxJsonBodyKb
) {
    public RateLimitProperties {
        if (enabled == null) enabled = true;
        if (loginPerIp == null) loginPerIp = 20;
        if (loginFailuresPerEmail == null) loginFailuresPerEmail = 5;
        if (signupPerIp == null) signupPerIp = 20;
        if (socialPerIp == null) socialPerIp = 30;
        if (refreshPerIp == null) refreshPerIp = 60;
        if (checkEmailPerIp == null) checkEmailPerIp = 20;
        if (joinPerUser == null) joinPerUser = 10;
        if (friendRequestPerUser == null) friendRequestPerUser = 60;
        if (searchPerUser == null) searchPerUser = 60;
        if (devicePerUser == null) devicePerUser = 30;
        if (categoryShareOpsPerUser == null) categoryShareOpsPerUser = 60;
        if (categoryShareCooldownSeconds == null) categoryShareCooldownSeconds = 30;
        if (uploadsPerDay == null) uploadsPerDay = 50;
        if (uploadBytesTotalMb == null) uploadBytesTotalMb = 500;
        if (maxJsonBodyKb == null) maxJsonBodyKb = 1024;
    }
}
