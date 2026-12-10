package com.haruchip.domain.retention;

import com.haruchip.global.config.RetentionProperties;
import jakarta.persistence.EntityManager;
import lombok.RequiredArgsConstructor;
import lombok.extern.slf4j.Slf4j;
import org.springframework.scheduling.annotation.Scheduled;
import org.springframework.stereotype.Service;
import org.springframework.transaction.PlatformTransactionManager;
import org.springframework.transaction.TransactionDefinition;
import org.springframework.transaction.support.TransactionTemplate;

import java.time.Clock;
import java.time.LocalDateTime;
import java.util.List;

/**
 * 보관 기간이 지난 데이터를 매일 영구 삭제한다 (soyung.md §29, 팀 결정 §22).
 *
 * <ul>
 *   <li>기존 15일 정책으로 이미 탈퇴된 계정 → 보관 기간 경과 후 완전 삭제 ({@link WithdrawnUserPurger}); 신규 탈퇴는 즉시 삭제</li>
 *   <li>{@code loginHistoryDays}(30일) 지난 로그인 기록</li>
 *   <li>휴지통에 들어간 지 {@code trashDays}(30일) 지난 항목 — 휴지통 목록 + 삭제 표시된 카테고리·일정 원본</li>
 * </ul>
 *
 * <p>영구 삭제라 <b>기본은 꺼짐</b> ({@code haruchip.retention.enabled}). 켜기 전에도 {@link #run}을 직접 불러
 * 테스트할 수 있다. 시각 기준은 서버 시각(UTC, {@link Clock})이며 하루 단위라 시차 영향이 작다.
 */
@Slf4j
@Service
@RequiredArgsConstructor
public class RetentionService {

    private final RetentionProperties props;
    private final WithdrawnUserPurger purger;
    private final EntityManager em;
    private final Clock clock;
    private final PlatformTransactionManager txManager;
    private TransactionTemplate readTx;
    private TransactionTemplate writeTx;

    @jakarta.annotation.PostConstruct
    void initTx() {
        readTx = new TransactionTemplate(txManager);
        readTx.setReadOnly(true);
        writeTx = new TransactionTemplate(txManager);
        writeTx.setPropagationBehavior(TransactionDefinition.PROPAGATION_REQUIRES_NEW);
    }

    public record Report(int withdrawnUsersPurged, int withdrawnUsersSkipped, int loginHistories,
                         int trashItems, int deletedCategories, int deletedSchedules) {
    }

    /** 매일 04:30(KST) — 리프레시 토큰 정리(04:00) 뒤 */
    @Scheduled(cron = "0 30 4 * * *", zone = "Asia/Seoul")
    public void scheduled() {
        if (!props.enabled()) return;
        Report r = run(LocalDateTime.now(clock));
        log.info("Retention run: {}", r);
    }

    /** [now] 기준으로 한 번 실행. 사용자 삭제는 1명씩 별도 트랜잭션. */
    public Report run(LocalDateTime now) {
        int purged = 0;
        int skipped = 0;
        for (Long userId : withdrawnBefore(now.minusDays(props.withdrawnUserDays()))) {
            try {
                if (purger.purge(userId) == WithdrawnUserPurger.Result.PURGED) purged++;
                else skipped++;
            } catch (RuntimeException e) {
                skipped++;
                log.error("Retention: failed to purge user {} — will retry next run", userId, e);
            }
        }
        int[] other = purgeOld(now);
        return new Report(purged, skipped, other[0], other[1], other[2], other[3]);
    }

    // run() 안에서 부르므로 @Transactional(자기 호출이라 프록시를 안 탐) 대신 TransactionTemplate 사용
    public List<Long> withdrawnBefore(LocalDateTime threshold) {
        return readTx.execute(s -> em.createQuery("select u.id from User u where u.deleted = true and u.deletedAt < :t", Long.class)
                .setParameter("t", threshold).getResultList());
    }

    public int[] purgeOld(LocalDateTime now) {
        return writeTx.execute(s -> purgeOldInTx(now));
    }

    private int[] purgeOldInTx(LocalDateTime now) {
        LocalDateTime loginCut = now.minusDays(props.loginHistoryDays());
        LocalDateTime trashCut = now.minusDays(props.trashDays());
        int logins = em.createQuery("delete from LoginHistory h where h.createdAt < :t")
                .setParameter("t", loginCut).executeUpdate();
        int trash = em.createQuery("delete from TrashItem t where t.deletedAt < :t")
                .setParameter("t", trashCut).executeUpdate();
        int cats = em.createQuery("delete from Category c where c.deleted = true and c.deletedAt < :t")
                .setParameter("t", trashCut).executeUpdate();
        int plans = em.createQuery("delete from ScheduleItem s where s.deleted = true and s.deletedAt < :t")
                .setParameter("t", trashCut).executeUpdate();
        return new int[]{logins, trash, cats, plans};
    }
}
