package com.haruchip.domain.categoryshare.repository;

import com.haruchip.domain.categoryshare.entity.CategoryShareRequest;
import com.haruchip.domain.categoryshare.entity.CategoryShareStatus;
import org.springframework.data.jpa.repository.EntityGraph;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Query;
import org.springframework.data.repository.query.Param;

import java.util.List;
import java.util.Optional;

public interface CategoryShareRequestRepository extends JpaRepository<CategoryShareRequest, String> {

    /** 내가 보냈거나 받은 대기 중 요청 (최신순) */
    @EntityGraph(attributePaths = {"requester", "recipient"})
    @Query("select r from CategoryShareRequest r where r.status = :status "
            + "and (r.requester.id = :me or r.recipient.id = :me) order by r.createdAt desc")
    List<CategoryShareRequest> findAllForUser(@Param("me") Long me, @Param("status") CategoryShareStatus status);

    /**
     * 대기 중 요청 + (내가 보낸 것 중) 아직 확인(ack)하지 않은 최근 ACCEPTED 요청.
     * 수락 결과를 요청자가 폴링으로 받아 자동 연결하게 한다.
     */
    @EntityGraph(attributePaths = {"requester", "recipient"})
    @Query("select r from CategoryShareRequest r where "
            + "(r.status = com.haruchip.domain.categoryshare.entity.CategoryShareStatus.PENDING "
            + "  and (r.requester.id = :me or r.recipient.id = :me)) "
            + "or (r.status = com.haruchip.domain.categoryshare.entity.CategoryShareStatus.ACCEPTED "
            + "  and r.requester.id = :me and r.ackedAt is null and r.respondedAt > :since) "
            + "order by r.createdAt desc")
    List<CategoryShareRequest> findPendingAndUnackedAccepted(@Param("me") Long me,
                                                             @Param("since") java.time.LocalDateTime since);

    /** 두 사람 사이에 이 공유방 코드로 수락된 요청이 있는가 (공유방 생성 전 검증) */
    @Query("select count(r) > 0 from CategoryShareRequest r where r.sharedRoomCode = :code "
            + "and r.status = com.haruchip.domain.categoryshare.entity.CategoryShareStatus.ACCEPTED "
            + "and ((r.requester.id = :a and r.recipient.id = :b) or (r.requester.id = :b and r.recipient.id = :a))")
    boolean existsAcceptedBetween(@Param("code") String code, @Param("a") Long a, @Param("b") Long b);

    long countByRequesterIdAndStatus(Long requesterId, CategoryShareStatus status);

    Optional<CategoryShareRequest> findFirstByRequesterIdAndRecipientIdAndSharedRoomCodeAndStatus(
            Long requesterId, Long recipientId, String sharedRoomCode, CategoryShareStatus status);

    /** 두 사람 사이의 대기 중 요청 (친구 삭제·차단 시 취소용) */
    @Query("select r from CategoryShareRequest r where r.status = com.haruchip.domain.categoryshare.entity.CategoryShareStatus.PENDING "
            + "and ((r.requester.id = :a and r.recipient.id = :b) or (r.requester.id = :b and r.recipient.id = :a))")
    List<CategoryShareRequest> findPendingBetween(@Param("a") Long a, @Param("b") Long b);
}
