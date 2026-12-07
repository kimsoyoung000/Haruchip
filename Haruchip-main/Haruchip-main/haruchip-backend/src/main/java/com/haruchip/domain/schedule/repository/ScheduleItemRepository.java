package com.haruchip.domain.schedule.repository;

import com.haruchip.domain.schedule.entity.ScheduleItem;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Query;
import org.springframework.data.repository.query.Param;

import java.time.LocalDateTime;
import java.util.List;
import java.util.Optional;

public interface ScheduleItemRepository extends JpaRepository<ScheduleItem, String> {

    /** 캘린더 월 보기: [from, to) 기간과 겹치는 일정 (여러 날 일정 포함) */
    @Query("""
            select s from ScheduleItem s
            where s.user.id = :userId and s.deleted = false
              and s.startAt < :to and s.endAt >= :from
            order by s.startAt
            """)
    List<ScheduleItem> findOverlapping(@Param("userId") Long userId,
                                       @Param("from") LocalDateTime from,
                                       @Param("to") LocalDateTime to);

    List<ScheduleItem> findAllByUserIdAndCategoryIdAndDeletedFalse(Long userId, String categoryId);

    List<ScheduleItem> findAllByUserIdAndDeletedFalseOrderByStartAtAscIdAsc(Long userId);

    Optional<ScheduleItem> findByIdAndUserId(String id, Long userId);
}
