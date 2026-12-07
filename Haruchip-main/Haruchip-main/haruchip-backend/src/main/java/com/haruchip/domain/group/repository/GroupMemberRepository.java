package com.haruchip.domain.group.repository;

import com.haruchip.domain.group.entity.GroupMember;
import org.springframework.data.jpa.repository.JpaRepository;

import java.util.List;
import java.util.Optional;

public interface GroupMemberRepository extends JpaRepository<GroupMember, Long> {

    List<GroupMember> findAllByRoomId(String roomId);

    Optional<GroupMember> findByRoomIdAndUserId(String roomId, Long userId);

    boolean existsByRoomIdAndUserId(String roomId, Long userId);
}
