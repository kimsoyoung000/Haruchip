package com.haruchip.domain.user.service;

import com.haruchip.domain.friend.repository.FriendRelationshipRepository;
import com.haruchip.domain.group.entity.GroupMember;
import com.haruchip.domain.group.entity.GroupRoom;
import com.haruchip.domain.group.repository.GroupRoomRepository;
import com.haruchip.domain.group.repository.RoomAvailabilityRepository;
import com.haruchip.domain.sharedroom.PartnerRoomCodes;
import com.haruchip.domain.sharedroom.entity.SharedRoomType;
import com.haruchip.domain.sharedroom.repository.SharedSyncRoomRepository;
import lombok.RequiredArgsConstructor;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Propagation;
import org.springframework.transaction.annotation.Transactional;

import java.time.LocalDateTime;
import java.util.Comparator;

/**
 * 회원 탈퇴 시 다른 사람과 공유하던 공간에서 탈퇴자를 정리한다 (보안 리뷰 M-1).
 *
 * <ul>
 *   <li>모임방: 일반 멤버면 방에서 제거. 방장이면 가장 먼저 들어온 멤버에게 방장 위임, 남은 사람이 없으면 방 삭제
 *       <b>(⚠️ 임시 정책 — 팀 확인 필요, soyung.md §14)</b></li>
 *   <li>커플/결혼 파트너방: 친구였던 상대와의 방에서 제거</li>
 * </ul>
 * 계정 행·앱 데이터의 영구 파기는 정책 확정 전이라 하지 않는다 (CLAUDE.md ⑤).
 */
@Service
@RequiredArgsConstructor
public class AccountCleanupService {

    private final GroupRoomRepository roomRepository;
    private final RoomAvailabilityRepository availabilityRepository;
    private final FriendRelationshipRepository friendRepository;
    private final SharedSyncRoomRepository sharedRoomRepository;

    @Transactional(propagation = Propagation.MANDATORY)
    public void detachFromSharedSpaces(Long userId, LocalDateTime now) {
        for (GroupRoom room : roomRepository.findAllByMemberUserId(userId)) {
            if (room.isHost(userId)) {
                room.getMembers().stream()
                        .filter(m -> !m.getUser().getId().equals(userId) && !m.getUser().isDeleted())
                        .min(Comparator.comparing(GroupMember::getId))
                        .ifPresentOrElse(room::transferHost, () -> room.softDelete(now));
            }
            room.removeMember(userId);
            availabilityRepository.findByRoomIdAndUserId(room.getId(), userId).ifPresent(availabilityRepository::delete);
        }
        friendRepository.findAllByOwnerId(userId).forEach(rel ->
                sharedRoomRepository.findAllByRoomTypeAndRoomCodeEndingWith(
                                SharedRoomType.CATEGORY_PARTNER, PartnerRoomCodes.pairSuffix(userId, rel.getTarget().getId()))
                        .forEach(r -> r.leave(userId)));
    }
}
