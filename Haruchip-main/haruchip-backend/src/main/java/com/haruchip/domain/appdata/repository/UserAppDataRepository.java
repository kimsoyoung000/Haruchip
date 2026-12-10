package com.haruchip.domain.appdata.repository;

import com.haruchip.domain.appdata.entity.UserAppData;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Modifying;
import org.springframework.data.jpa.repository.Query;
import org.springframework.data.repository.query.Param;

import java.util.List;
import java.util.Optional;

public interface UserAppDataRepository extends JpaRepository<UserAppData, Long> {

    List<UserAppData> findAllByUserId(Long userId);

    Optional<UserAppData> findByUserIdAndDataKey(Long userId, String dataKey);

    @Modifying
    @Query("delete from UserAppData d where d.user.id = :userId and d.dataKey = :key")
    int deleteByUserIdAndDataKey(@Param("userId") Long userId, @Param("key") String key);
}
