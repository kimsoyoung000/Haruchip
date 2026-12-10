package com.haruchip.domain.group.repository;

import com.haruchip.domain.group.entity.RoomAvailability;
import org.springframework.data.jpa.repository.JpaRepository;

import java.util.List;
import java.util.Optional;

public interface RoomAvailabilityRepository extends JpaRepository<RoomAvailability, Long> {

    List<RoomAvailability> findAllByRoomId(String roomId);

    Optional<RoomAvailability> findByRoomIdAndUserId(String roomId, Long userId);
}
