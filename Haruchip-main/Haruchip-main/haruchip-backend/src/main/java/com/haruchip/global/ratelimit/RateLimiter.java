package com.haruchip.global.ratelimit;

import org.springframework.scheduling.annotation.Scheduled;
import org.springframework.stereotype.Component;

import java.time.Clock;
import java.time.Duration;
import java.util.ArrayDeque;
import java.util.Deque;
import java.util.Map;
import java.util.concurrent.ConcurrentHashMap;

/**
 * 메모리 기반 슬라이딩 윈도우 카운터 (보안 리뷰 H-2).
 *
 * <p>서버 1대 기준이다. 서버를 여러 대로 늘리면 Redis 등 공용 저장소 기반으로 바꿔야 한다 (soyung.md 참고).
 * 키 개수가 무한히 늘지 않도록 5분마다 만료된 키를 정리한다.
 */
@Component
public class RateLimiter {

    private final Map<String, Deque<Long>> hits = new ConcurrentHashMap<>();
    private final Clock clock;

    public RateLimiter(Clock clock) {
        this.clock = clock;
    }

    /** 이번 시도를 기록하고, 기간 안 시도 횟수가 limit 이하면 true. */
    public boolean tryAcquire(String key, int limit, Duration window) {
        long now = clock.millis();
        long from = now - window.toMillis();
        Deque<Long> q = hits.computeIfAbsent(key, k -> new ArrayDeque<>());
        synchronized (q) {
            while (!q.isEmpty() && q.peekFirst() < from) q.pollFirst();
            if (q.size() >= limit) return false;
            q.addLast(now);
            return true;
        }
    }

    /** 기록 없이 "이미 limit 만큼 쌓였는가"만 확인 (로그인 실패 잠금용) */
    public boolean isOver(String key, int limit, Duration window) {
        Deque<Long> q = hits.get(key);
        if (q == null) return false;
        long from = clock.millis() - window.toMillis();
        synchronized (q) {
            while (!q.isEmpty() && q.peekFirst() < from) q.pollFirst();
            return q.size() >= limit;
        }
    }

    /** 실패 1회 기록 (잠금 판단은 isOver 로) */
    public void record(String key) {
        Deque<Long> q = hits.computeIfAbsent(key, k -> new ArrayDeque<>());
        synchronized (q) {
            q.addLast(clock.millis());
        }
    }

    public void reset(String key) {
        hits.remove(key);
    }

    /** 다음 시도가 가능해질 때까지 남은 초 (Retry-After 헤더용) */
    public long retryAfterSeconds(String key, Duration window) {
        Deque<Long> q = hits.get(key);
        if (q == null) return 1;
        synchronized (q) {
            Long first = q.peekFirst();
            if (first == null) return 1;
            return Math.max(1, (first + window.toMillis() - clock.millis()) / 1000 + 1);
        }
    }

    @Scheduled(fixedDelay = 300_000)
    public void evictIdle() {
        long cutoff = clock.millis() - Duration.ofDays(1).toMillis();
        hits.entrySet().removeIf(e -> {
            synchronized (e.getValue()) {
                return e.getValue().isEmpty() || e.getValue().peekLast() < cutoff;
            }
        });
    }
}
