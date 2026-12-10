package com.haruchip.domain.category.repository;

import com.haruchip.domain.category.entity.Category;
import org.springframework.data.jpa.repository.JpaRepository;

import java.util.List;
import java.util.Optional;

public interface CategoryRepository extends JpaRepository<Category, String> {

    List<Category> findAllByUserIdAndDeletedFalseOrderByCreatedAtAsc(Long userId);

    List<Category> findAllByUserIdAndDeletedTrue(Long userId);

    /** 항목별 동기화 — 휴지통에 있는 것(isDeleted)까지 앱 목록 그대로 */
    List<Category> findAllByUserIdOrderByCreatedAtAscIdAsc(Long userId);

    Optional<Category> findByIdAndUserId(String id, Long userId);
}
