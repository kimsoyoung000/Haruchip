package com.haruchip.domain.push.repository;

import com.haruchip.domain.push.entity.DeviceToken;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.transaction.annotation.Transactional;

import java.util.List;
import java.util.Optional;

public interface DeviceTokenRepository extends JpaRepository<DeviceToken, Long> {

    Optional<DeviceToken> findByToken(String token);

    List<DeviceToken> findAllByUserId(Long userId);

    List<DeviceToken> findAllByUserIdOrderByIdAsc(Long userId);

    @Transactional
    void deleteByToken(String token);

    @Transactional
    void deleteByUserIdAndToken(Long userId, String token);
}
