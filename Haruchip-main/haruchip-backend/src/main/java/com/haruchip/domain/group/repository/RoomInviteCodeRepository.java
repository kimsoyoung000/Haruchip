package com.haruchip.domain.group.repository;

import com.haruchip.domain.group.entity.RoomInviteCode;
import org.springframework.data.jpa.repository.JpaRepository;

public interface RoomInviteCodeRepository extends JpaRepository<RoomInviteCode, String> {
}
