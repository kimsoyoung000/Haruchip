package com.haruchip.domain.group.repository;

import com.haruchip.domain.group.entity.RoomSharedEvent;
import org.springframework.data.jpa.repository.JpaRepository;

import java.util.List;

public interface RoomSharedEventRepository extends JpaRepository<RoomSharedEvent, String> {

    List<RoomSharedEvent> findAllByRoomIdAndDeletedFalseOrderByDateAsc(String roomId);

    /** 방 응답에 싣는 일정 (응답 크기 상한, 보안 리뷰 M-4) */
    List<RoomSharedEvent> findTop500ByRoomIdAndDeletedFalseOrderByDateAsc(String roomId);
}
