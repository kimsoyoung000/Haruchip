package com.haruchip.domain.group.repository;

import com.haruchip.domain.group.entity.GroupRoom;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Query;
import org.springframework.data.repository.query.Param;

import java.util.List;

public interface GroupRoomRepository extends JpaRepository<GroupRoom, String> {

    /** 내가 멤버인 방 목록 (Firestore where('memberUids', arrayContains: uid)) */
    @Query("""
            select distinct r from GroupRoom r join r.members m
            where m.user.id = :userId and r.deleted = false
            order by r.createdAt desc
            """)
    List<GroupRoom> findAllByMemberUserId(@Param("userId") Long userId);
}
