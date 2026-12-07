package com.haruchip.domain.group.repository;

import com.haruchip.domain.group.entity.RoomComment;
import org.springframework.data.jpa.repository.JpaRepository;

import java.util.List;

public interface RoomCommentRepository extends JpaRepository<RoomComment, String> {

    List<RoomComment> findAllByRoomIdOrderByCreatedAtAsc(String roomId);

    /** 방 응답에 싣는 최근 댓글 (응답 크기 상한, 보안 리뷰 M-4) */
    List<RoomComment> findTop200ByRoomIdOrderByCreatedAtDesc(String roomId);
}
