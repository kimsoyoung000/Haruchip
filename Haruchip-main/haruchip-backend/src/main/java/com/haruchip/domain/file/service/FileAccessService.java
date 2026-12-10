package com.haruchip.domain.file.service;

import com.haruchip.domain.file.repository.UploadedFileRepository;
import com.haruchip.domain.friend.entity.FriendStatus;
import com.haruchip.domain.friend.repository.FriendRelationshipRepository;
import com.haruchip.domain.user.repository.UserRepository;
import com.haruchip.global.error.BusinessException;
import com.haruchip.global.error.ErrorCode;
import lombok.RequiredArgsConstructor;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

/** 파일명 자체는 권한이 아니다. 매 요청마다 소유자와 현재 관계를 확인한다. */
@Service
@RequiredArgsConstructor
@Transactional(readOnly = true)
public class FileAccessService {
    private final UploadedFileRepository files;
    private final UserRepository users;
    private final FriendRelationshipRepository friends;
    private final com.haruchip.domain.sharedroom.repository.SharedSyncRoomRepository sharedRooms;
    private final SharedFileReferences references;

    public void requireRead(Long viewer, String fileName) {
        var file = files.findById(fileName).orElseThrow(() -> new BusinessException(ErrorCode.FILE_NOT_FOUND));
        var owner = users.findById(file.getOwnerId()).filter(u -> !u.isDeleted())
                .orElseThrow(() -> new BusinessException(ErrorCode.FILE_NOT_FOUND));
        if (owner.getId().equals(viewer)) return;
        String profile = owner.getProfileImageUrl();
        if (profile != null && profile.endsWith("/api/files/" + fileName)) {
            if (accepted(viewer, owner.getId()) && accepted(owner.getId(), viewer)) return;
            throw new BusinessException(ErrorCode.FILE_NOT_FOUND);
        }
        for (var room : sharedRooms.findReferencingFile(fileName)) {
            if (!room.isMember(viewer)) continue;
            if (room.getRoomType() == com.haruchip.domain.sharedroom.entity.SharedRoomType.CATEGORY_PARTNER
                    && room.getMemberUserIds().stream().anyMatch(other -> !other.equals(viewer)
                    && (!accepted(viewer, other) || !accepted(other, viewer)))) continue;
            if (references.names(room.getPayload()).contains(fileName)) return;
        }
        throw new BusinessException(ErrorCode.FILE_NOT_FOUND);
    }

    private boolean accepted(Long a, Long b) {
        return friends.findByOwnerIdAndTargetId(a, b)
                .map(r -> r.getStatus() == FriendStatus.ACCEPTED).orElse(false);
    }
}
