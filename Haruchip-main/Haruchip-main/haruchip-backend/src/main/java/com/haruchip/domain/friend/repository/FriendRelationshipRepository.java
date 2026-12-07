package com.haruchip.domain.friend.repository;

import com.haruchip.domain.friend.entity.FriendRelationship;
import com.haruchip.domain.friend.entity.FriendStatus;
import org.springframework.data.jpa.repository.EntityGraph;
import org.springframework.data.jpa.repository.JpaRepository;

import java.util.List;
import java.util.Optional;

public interface FriendRelationshipRepository extends JpaRepository<FriendRelationship, Long> {

    @EntityGraph(attributePaths = "target")
    List<FriendRelationship> findAllByOwnerIdAndStatus(Long ownerId, FriendStatus status);

    @EntityGraph(attributePaths = "target")
    List<FriendRelationship> findAllByOwnerId(Long ownerId);

    Optional<FriendRelationship> findByOwnerIdAndTargetId(Long ownerId, Long targetId);
}
