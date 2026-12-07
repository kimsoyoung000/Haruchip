package com.haruchip.domain.auth.repository;

import com.haruchip.domain.auth.entity.LoginHistory;
import org.springframework.data.jpa.repository.JpaRepository;

import java.util.List;

public interface LoginHistoryRepository extends JpaRepository<LoginHistory, Long> {

    List<LoginHistory> findTop20ByUserIdOrderByCreatedAtDescIdDesc(Long userId);
}
