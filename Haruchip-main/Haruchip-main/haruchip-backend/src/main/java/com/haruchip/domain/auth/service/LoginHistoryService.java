package com.haruchip.domain.auth.service;

import com.haruchip.domain.auth.entity.LoginEventType;
import com.haruchip.domain.auth.entity.LoginHistory;
import com.haruchip.domain.auth.repository.LoginHistoryRepository;
import com.haruchip.domain.user.entity.AuthProvider;
import com.haruchip.global.error.ErrorCode;
import jakarta.servlet.http.HttpServletRequest;
import lombok.RequiredArgsConstructor;
import lombok.extern.slf4j.Slf4j;
import org.springframework.http.HttpHeaders;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Propagation;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.web.context.request.RequestContextHolder;
import org.springframework.web.context.request.ServletRequestAttributes;

import java.time.Clock;
import java.time.LocalDateTime;
import java.util.List;

/**
 * 로그인 이력 기록. 호출한 쪽 트랜잭션이 실패(롤백)해도 기록은 남도록 REQUIRES_NEW 로 저장하고,
 * 기록 저장 자체가 실패해도 로그인 흐름은 막지 않는다.
 */
@Slf4j
@Service
@RequiredArgsConstructor
public class LoginHistoryService {

    private final LoginHistoryRepository repository;
    private final Clock clock;

    @Transactional(propagation = Propagation.REQUIRES_NEW)
    public void success(Long userId, LoginEventType type, AuthProvider provider, boolean newUser) {
        save(LoginHistory.builder().userId(userId).eventType(type).provider(provider)
                .success(true).newUser(newUser));
    }

    @Transactional(propagation = Propagation.REQUIRES_NEW)
    public void failure(Long userId, LoginEventType type, AuthProvider provider, ErrorCode code, String identifier) {
        save(LoginHistory.builder().userId(userId).eventType(type).provider(provider)
                .success(false).failureCode(code.getCode()).maskedIdentifier(maskEmail(identifier)));
    }

    @Transactional(readOnly = true)
    public List<LoginHistory> recent(Long userId) {
        return repository.findTop20ByUserIdOrderByCreatedAtDescIdDesc(userId);
    }

    private void save(LoginHistory.LoginHistoryBuilder builder) {
        try {
            HttpServletRequest req = currentRequest();
            repository.save(builder
                    .ipAddress(req == null ? null : clientIp(req))
                    .userAgent(req == null ? null : req.getHeader(HttpHeaders.USER_AGENT))
                    .createdAt(LocalDateTime.now(clock))
                    .build());
        } catch (RuntimeException e) {
            log.warn("Failed to write login history: {}", e.getClass().getSimpleName());
        }
    }

    private static HttpServletRequest currentRequest() {
        return RequestContextHolder.getRequestAttributes() instanceof ServletRequestAttributes attrs
                ? attrs.getRequest() : null;
    }

    /**
     * 클라이언트 IP — X-Forwarded-For 헤더를 직접 읽지 않는다 (누구나 위조 가능, 보안 리뷰 L-1).
     * 리버스 프록시 뒤에 배포하면 prod 프로필의 server.forward-headers-strategy=native 가
     * 신뢰 프록시(사설망 대역)가 넣은 값만 remoteAddr 에 반영한다.
     */
    private static String clientIp(HttpServletRequest req) {
        String ip = req.getRemoteAddr();
        return ip == null ? null : ip.substring(0, Math.min(45, ip.length()));
    }

    /** soyoung@gmail.com → so****@gmail.com */
    static String maskEmail(String email) {
        if (email == null || email.isBlank()) return null;
        String e = email.strip().toLowerCase();
        int at = e.indexOf('@');
        if (at <= 0) return "****";
        String local = e.substring(0, at);
        String shown = local.substring(0, Math.min(2, local.length()));
        String masked = shown + "****" + e.substring(at);
        return masked.substring(0, Math.min(255, masked.length()));
    }
}
