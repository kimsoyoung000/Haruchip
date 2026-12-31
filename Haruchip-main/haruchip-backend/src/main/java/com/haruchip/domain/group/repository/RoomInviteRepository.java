package com.haruchip.domain.group.repository;

import com.haruchip.domain.group.entity.RoomInvite;
import org.springframework.data.jpa.repository.EntityGraph;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Query;
import org.springframework.data.repository.query.Param;

import java.util.List;
import java.util.Optional;

public interface RoomInviteRepository extends JpaRepository<RoomInvite, String> {

    /** 내가 받았거나 보낸 대기 중 초대 */
    @EntityGraph(attributePaths = {"room", "inviter", "target"})
    @Query("select i from RoomInvite i where i.status = com.haruchip.domain.group.entity.RoomInvite.Status.PENDING "
            + "and (i.target.id = :me or i.inviter.id = :me) and i.room.deleted = false order by i.createdAt desc")
    List<RoomInvite> findPendingForUser(@Param("me") Long me);

    @Query("select i from RoomInvite i where i.room.id = :roomId and i.target.id = :targetId "
            + "and i.status = com.haruchip.domain.group.entity.RoomInvite.Status.PENDING")
    Optional<RoomInvite> findPending(@Param("roomId") String roomId, @Param("targetId") Long targetId);

    @Query("select count(i) from RoomInvite i where i.inviter.id = :me "
            + "and i.status = com.haruchip.domain.group.entity.RoomInvite.Status.PENDING")
    long countPendingByInviter(@Param("me") Long me);
}
