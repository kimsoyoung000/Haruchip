package com.haruchip.domain.user.repository;

import com.haruchip.domain.user.entity.AuthProvider;
import com.haruchip.domain.user.entity.User;
import org.springframework.data.jpa.repository.JpaRepository;

import java.util.List;
import java.util.Optional;

public interface UserRepository extends JpaRepository<User, Long> {

    Optional<User> findByPublicId(String publicId);

    /** 업로드 쿼터 검사·기록을 사용자별로 직렬화하기 위한 행 잠금 */
    @org.springframework.data.jpa.repository.Lock(jakarta.persistence.LockModeType.PESSIMISTIC_WRITE)
    @org.springframework.data.jpa.repository.Query("select u from User u where u.id = :id")
    Optional<User> findByIdForUpdate(@org.springframework.data.repository.query.Param("id") Long id);

    Optional<User> findByProviderAndProviderId(AuthProvider provider, String providerId);

    boolean existsByProviderAndProviderId(AuthProvider provider, String providerId);

    boolean existsByNicknameAndTag(String nickname, String tag);

    boolean existsByIdAndDeletedFalse(Long id);

    /** 친구 찾기: '닉네임#태그' 정확히 일치 (Firestore where('fullHandle', ==)) */
    Optional<User> findByNicknameAndTagAndDeletedFalse(String nickname, String tag);

    /** 친구 찾기: 닉네임 접두사 검색 (Firestore nickname >= prefix < prefix) */
    List<User> findTop20ByNicknameStartingWithAndDeletedFalseOrderByNicknameAsc(String prefix);

    Optional<User> findByLegacyFirebaseUid(String legacyFirebaseUid);
}
