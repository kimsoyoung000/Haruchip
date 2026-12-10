package com.haruchip.domain.auth.service;

import com.haruchip.domain.auth.repository.RefreshTokenRepository;
import lombok.RequiredArgsConstructor;
import org.springframework.stereotype.Component;
import org.springframework.transaction.annotation.Propagation;
import org.springframework.transaction.annotation.Transactional;

import java.time.LocalDateTime;

/**
 * 탈취 감지 시 "전체 토큰 폐기"를 독립 트랜잭션으로 즉시 커밋한다.
 *
 * <p>감지 직후 예외(A005)를 던지면 호출한 쪽 트랜잭션이 롤백되는데, 같은 트랜잭션에서 폐기하면
 * 폐기까지 함께 취소된다 (실제 MariaDB 시뮬레이션에서 발견된 버그, 2026-12-01).
 * 별도 빈으로 둔 이유: 같은 클래스 안에서 호출하면 프록시를 거치지 않아 REQUIRES_NEW 가 적용되지 않는다.
 */
@Component
@RequiredArgsConstructor
public class RefreshTokenRevoker {

    private final RefreshTokenRepository repository;

    @Transactional(propagation = Propagation.REQUIRES_NEW)
    public int revokeAllNow(Long userId, LocalDateTime now) {
        return repository.revokeAllByUserId(userId, now);
    }
}
