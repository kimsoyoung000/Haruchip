package com.haruchip.global.security;

import com.haruchip.domain.user.repository.UserRepository;
import lombok.RequiredArgsConstructor;
import org.springframework.stereotype.Component;

import java.time.Clock;
import java.util.Map;
import java.util.concurrent.ConcurrentHashMap;

/**
 * access 토큰의 사용자가 아직 활성(탈퇴 안 함)인지 확인 (보안 리뷰 M-1).
 * 매 요청 DB 조회를 줄이려고 10초 캐시하되, 탈퇴 시 {@link #evict} 로 즉시 무효화한다.
 */
@Component
@RequiredArgsConstructor
public class ActiveUserChecker {

    private static final long TTL_MILLIS = 10_000;

    private final UserRepository userRepository;
    private final Clock clock;
    private final Map<Long, long[]> cache = new ConcurrentHashMap<>(); // [checkedAt, active(1/0)]

    public boolean isActive(Long userId) {
        long now = clock.millis();
        long[] hit = cache.get(userId);
        if (hit != null && now - hit[0] < TTL_MILLIS) return hit[1] == 1;
        boolean active = userRepository.existsByIdAndDeletedFalse(userId);
        cache.put(userId, new long[]{now, active ? 1 : 0});
        if (cache.size() > 50_000) cache.clear();
        return active;
    }

    public void evict(Long userId) {
        cache.remove(userId);
    }
}
