package com.haruchip.domain.trash.repository;

import com.haruchip.domain.trash.entity.TrashItem;
import org.springframework.data.jpa.repository.JpaRepository;

import java.time.LocalDateTime;
import java.util.List;
import java.util.Optional;

public interface TrashItemRepository extends JpaRepository<TrashItem, String> {

    List<TrashItem> findAllByUserIdOrderByDeletedAtDesc(Long userId);

    Optional<TrashItem> findByIdAndUserId(String id, Long userId);

    /** 보관기간(30일) 지난 항목 — 영구삭제 배치 후보 조회용 (실제 삭제는 정책 확정 후) */
    List<TrashItem> findAllByDeletedAtBefore(LocalDateTime threshold);
}
