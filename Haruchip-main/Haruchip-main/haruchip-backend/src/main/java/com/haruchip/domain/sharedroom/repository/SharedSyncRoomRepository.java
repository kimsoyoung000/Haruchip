package com.haruchip.domain.sharedroom.repository;

import com.haruchip.domain.sharedroom.entity.SharedRoomType;
import com.haruchip.domain.sharedroom.entity.SharedSyncRoom;
import org.springframework.data.jpa.repository.JpaRepository;

import java.util.List;

public interface SharedSyncRoomRepository extends JpaRepository<SharedSyncRoom, String> {

    @org.springframework.data.jpa.repository.Query("select r from SharedSyncRoom r where cast(r.payload as string) like concat('%', :fileName, '%')")
    List<SharedSyncRoom> findReferencingFile(@org.springframework.data.repository.query.Param("fileName") String fileName);

    /** 두 사람의 커플/결혼 파트너방 찾기 (코드 끝이 "_{작은ID}_{큰ID}") */
    List<SharedSyncRoom> findAllByRoomTypeAndRoomCodeEndingWith(SharedRoomType type, String suffix);
}
