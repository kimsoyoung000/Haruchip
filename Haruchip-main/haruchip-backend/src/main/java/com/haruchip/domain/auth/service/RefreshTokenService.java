package com.haruchip.domain.auth.service;

import com.haruchip.domain.auth.entity.RefreshToken;
import com.haruchip.domain.auth.repository.RefreshTokenRepository;
import com.haruchip.domain.user.entity.User;
import com.haruchip.global.config.JwtProperties;
import com.haruchip.global.error.BusinessException;
import com.haruchip.global.error.ErrorCode;
import lombok.RequiredArgsConstructor;
import lombok.extern.slf4j.Slf4j;
import org.springframework.scheduling.annotation.Scheduled;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Propagation;
import org.springframework.transaction.annotation.Transactional;

import java.security.SecureRandom;
import java.time.Clock;
import java.time.LocalDateTime;
import java.util.Base64;

@Slf4j
@Service
@RequiredArgsConstructor
public class RefreshTokenService {

    private static final SecureRandom RANDOM = new SecureRandom();

    /** 사용자당 동시에 살아 있는 refresh 토큰(=로그인 기기) 최대 개수 — 넘으면 가장 오래된 것부터 폐기 (보안 리뷰 M-4) */
    static final int MAX_ACTIVE_PER_USER = 10;

    private final RefreshTokenRepository repository;
    private final RefreshTokenRevoker revoker;
    private final JwtProperties jwtProperties;
    private final Clock clock;

    /** 새 Refresh 토큰 발급. 반환값(원문)은 클라이언트에만 주고 DB 엔 해시만 남긴다. */
    @Transactional
    public String issue(User user) {
        byte[] bytes = new byte[48];
        RANDOM.nextBytes(bytes);
        String raw = Base64.getUrlEncoder().withoutPadding().encodeToString(bytes);
        LocalDateTime now = now();
        var active = repository.findAllByUserIdAndRevokedAtIsNullOrderByCreatedAtAsc(user.getId());
        for (int i = 0; i <= active.size() - MAX_ACTIVE_PER_USER; i++) active.get(i).revoke(now);
        repository.save(RefreshToken.builder()
                .user(user)
                .tokenHash(TokenHasher.sha256Hex(raw))
                .createdAt(now)
                .expiresAt(now.plus(jwtProperties.refreshTokenTtl()))
                .build());
        return raw;
    }

    /**
     * 토큰 교체(rotation). 유효하면 기존 토큰을 폐기하고 사용자 엔티티를 돌려준다.
     * 이미 폐기된 토큰이 다시 들어오면 탈취 가능성 → 그 사용자의 모든 토큰을 폐기한다.
     * (전체 폐기는 예외를 던져도 커밋돼야 하므로 {@link RefreshTokenRevoker} 의 독립 트랜잭션으로 처리)
     */
    @Transactional
    public User consume(String rawToken) {
        if (rawToken == null || rawToken.isBlank()) throw new BusinessException(ErrorCode.INVALID_REFRESH_TOKEN);
        RefreshToken token = repository.findByTokenHashForUpdate(TokenHasher.sha256Hex(rawToken))
                .orElseThrow(() -> new BusinessException(ErrorCode.INVALID_REFRESH_TOKEN));
        LocalDateTime now = now();
        if (token.isRevoked()) {
            log.warn("Refresh token reuse detected. userId={}", token.getUser().getId());
            revoker.revokeAllNow(token.getUser().getId(), now);
            throw new BusinessException(ErrorCode.INVALID_REFRESH_TOKEN);
        }
        if (token.isExpired(now)) throw new BusinessException(ErrorCode.INVALID_REFRESH_TOKEN);
        User user = token.getUser();
        if (user.isDeleted()) throw new BusinessException(ErrorCode.INVALID_REFRESH_TOKEN);
        token.revoke(now);
        return user;
    }

    /**
     * 로그아웃 — 해당 기기 토큰만 폐기. 없는 토큰이어도 성공 처리(멱등).
     * @return 이번 호출로 실제 폐기된 토큰의 사용자 ID (이미 폐기됐거나 없으면 null)
     */
    @Transactional
    public Long revoke(String rawToken) {
        if (rawToken == null || rawToken.isBlank()) return null;
        return repository.findByTokenHashForUpdate(TokenHasher.sha256Hex(rawToken))
                .filter(t -> !t.isRevoked())
                .map(t -> {
                    t.revoke(now());
                    return t.getUser().getId();
                })
                .orElse(null);
    }

    @Transactional(propagation = Propagation.MANDATORY)
    public void revokeAll(Long userId) {
        repository.revokeAllByUserId(userId, now());
    }

    /** 매일 04시(KST) 만료된 지 7일 지난 토큰 행 정리 */
    @Scheduled(cron = "0 0 4 * * *", zone = "Asia/Seoul")
    @Transactional
    public void purgeExpired() {
        int n = repository.deleteExpiredBefore(now().minusDays(7));
        if (n > 0) log.info("Purged {} expired refresh tokens", n);
    }

    private LocalDateTime now() {
        return LocalDateTime.now(clock);
    }
}
