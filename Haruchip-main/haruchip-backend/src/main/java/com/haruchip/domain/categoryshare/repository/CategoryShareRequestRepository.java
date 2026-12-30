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

    long countByRequesterIdAndStatus(Long requesterId, CategoryShareStatus status);

    Optional<CategoryShareRequest> findFirstByRequesterIdAndRecipientIdAndSharedRoomCodeAndStatus(
            Long requesterId, Long recipientId, String sharedRoomCode, CategoryShareStatus status);

    /** 두 사람 사이의 대기 중 요청 (친구 삭제·차단 시 취소용) */
    @Query("select r from CategoryShareRequest r where r.status = com.haruchip.domain.categoryshare.entity.CategoryShareStatus.PENDING "
            + "and ((r.requester.id = :a and r.recipient.id = :b) or (r.requester.id = :b and r.recipient.id = :a))")
    List<CategoryShareRequest> findPendingBetween(@Param("a") Long a, @Param("b") Long b);
}
