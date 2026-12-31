package com.haruchip.domain.sharedroom.repository;

import com.haruchip.domain.sharedroom.entity.SharedRoomType;
import com.haruchip.domain.sharedroom.entity.SharedSyncRoom;
import org.springframework.data.jpa.repository.JpaRepository;

import java.util.List;

public interface SharedSyncRoomRepository extends JpaRepository<SharedSyncRoom, String> {

    @org.springframework.data.jpa.repository.Query("select r from SharedSyncRoom r where cast(r.payload as string) like concat('%', :fileName, '%')")
    List<SharedSyncRoom> findReferencingFile(@org.springframework.data.repository.query.Param("fileName") String fileName);

    /**
     * 사용자가 속한 공유방 후보. 방 payload(최대 512KB JSON) 전체를 LIKE 로 훑지 않고 작은 멤버 목록 컬럼만 본다.
     * LIKE 라 "1" 이 "11" 도 잡으므로, 호출자는 반드시 {@code room.isMember(userId)} 로 한 번 더 거른다.
     */
    @org.springframework.data.jpa.repository.Query("select r from SharedSyncRoom r where cast(r.memberUserIds as string) like concat('%', :userId, '%')")
    List<SharedSyncRoom> findMemberRoomCandidates(@org.springframework.data.repository.query.Param("userId") String userId);

    /** 두 사람의 커플/결혼 파트너방 찾기 (코드 끝이 "_{작은ID}_{큰ID}") */
    List<SharedSyncRoom> findAllByRoomTypeAndRoomCodeEndingWith(SharedRoomType type, String suffix);
}
