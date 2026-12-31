package com.haruchip.domain.group.service;

import com.haruchip.domain.friend.service.FriendService;
import com.haruchip.domain.group.dto.RoomDtos.InviteResponse;
import com.haruchip.domain.group.dto.RoomDtos.MemberProfile;
import com.haruchip.domain.group.entity.GroupRole;
import com.haruchip.domain.group.entity.GroupRoom;
import com.haruchip.domain.group.entity.RoomInvite;
import com.haruchip.domain.group.repository.GroupRoomRepository;
import com.haruchip.domain.group.repository.RoomInviteRepository;
import com.haruchip.domain.push.PushMessage;
import com.haruchip.domain.user.dto.PublicUserResponse;
import com.haruchip.domain.user.entity.User;
import com.haruchip.domain.user.repository.UserRepository;
import com.haruchip.domain.user.service.PublicUserIds;
import com.haruchip.domain.user.service.UserService;
import com.haruchip.global.error.BusinessException;
import com.haruchip.global.error.ErrorCode;
import com.haruchip.global.ratelimit.RateLimiter;
import lombok.RequiredArgsConstructor;
import org.springframework.context.ApplicationEventPublisher;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

import java.time.Clock;
import java.time.Duration;
import java.time.LocalDateTime;
import java.time.ZoneOffset;
import java.util.List;
import java.util.UUID;

/**
 * 모임 초대 정식 API — 방장/부방장 → 친구 1명.
 * 초대는 "양방향 친구"에게만, 같은 사람에게 대기 중 초대는 1건만, 수락·거절은 받은 사람만 한 번.
 * 남의 초대·이미 처리된 초대는 모두 404 (존재 여부를 알리지 않는다).
 */
@Service
@RequiredArgsConstructor
@Transactional(readOnly = true)
public class RoomInviteService {

    static final int MAX_PENDING_PER_INVITER = 50;
    static final int MAX_INVITES_PER_HOUR = 60;
    static final int MAX_MEMBERS = 50;

    private final RoomInviteRepository invites;
    private final GroupRoomRepository rooms;
    private final UserRepository users;
    private final UserService userService;
    private final FriendService friendService;
    private final PublicUserIds publicIds;
    private final RateLimiter rateLimiter;
    private final RoomService roomService;
    private final com.haruchip.domain.group.repository.RoomInviteCodeRepository codeRepository;
    private final ApplicationEventPublisher events;
    private final Clock clock;

    public List<InviteResponse> list(Long meId) {
        return invites.findPendingForUser(meId).stream()
                .filter(i -> !i.getInviter().isDeleted() && !i.getTarget().isDeleted())
                .map(i -> toResponse(i, meId)).toList();
    }

    /** 여러 명을 한 번에 초대 — 하나라도 실패하면 전부 취소(원자적) */
    @Transactional
    public List<InviteResponse> inviteAll(Long meId, String roomId, List<String> targetPublicIds) {
        if (targetPublicIds.isEmpty()) throw new BusinessException(ErrorCode.INVALID_INPUT, "초대할 친구를 지정해 주세요.");
        return targetPublicIds.stream().map(t -> invite(meId, roomId, t)).toList();
    }

    @Transactional
    public InviteResponse invite(Long meId, String roomId, String targetPublicId) {
        GroupRoom room = managedRoom(meId, roomId);
        // 초대받은 사람이 코드로 합류할 수 있도록, 방 코드가 없거나 만료됐으면 새로 발급해 둔다
        if (!hasValidCode(room)) roomService.reissueCode(meId, roomId);
        Long targetId = publicIds.internal(targetPublicId);
        if (meId.equals(targetId)) throw new BusinessException(ErrorCode.FRIEND_SELF);
        User target = users.findById(targetId).filter(u -> !u.isDeleted())
                .orElseThrow(() -> new BusinessException(ErrorCode.USER_NOT_FOUND));
        if (!friendService.areFriends(meId, targetId) || !friendService.areFriends(targetId, meId)) {
            throw new BusinessException(ErrorCode.FRIEND_REQUEST_NOT_FOUND);
        }
        if (room.isMember(targetId)) throw new BusinessException(ErrorCode.INVALID_INPUT, "이미 방에 있는 친구예요.");
        var existing = invites.findPending(roomId, targetId);
        if (existing.isPresent()) return toResponse(existing.get(), meId);   // 재시도 안전
        if (invites.countPendingByInviter(meId) >= MAX_PENDING_PER_INVITER
                || !rateLimiter.tryAcquire("roominvite:user:" + meId, MAX_INVITES_PER_HOUR, Duration.ofHours(1))) {
            throw new BusinessException(ErrorCode.TOO_MANY_REQUESTS);
        }
        User me = userService.getActiveUser(meId);
        RoomInvite saved = invites.saveAndFlush(new RoomInvite("ri_" + UUID.randomUUID(), room, me, target));
        events.publishEvent(new PushMessage(targetId, "모임 초대",
                me.fullHandle() + "님이 '" + room.getTitle() + "' 모임에 초대했어요."));
        return toResponse(saved, meId);
    }

    /** 방장/부방장이 대기 중 초대 취소 (targetUid = 공개 ID) */
    @Transactional
    public void cancel(Long meId, String roomId, String targetPublicId) {
        managedRoom(meId, roomId);
        Long targetId = publicIds.internal(targetPublicId);
        RoomInvite i = invites.findPending(roomId, targetId)
                .orElseThrow(() -> new BusinessException(ErrorCode.ROOM_NOT_FOUND));
        i.respond(RoomInvite.Status.CANCELED, now());
        invites.flush();
    }

    @Transactional
    public String accept(Long meId, String inviteId, MemberProfile p) {
        RoomInvite i = pendingFor(meId, inviteId);
        GroupRoom room = i.getRoom();
        Long inviterId = i.getInviter().getId();
        if (room.isDeleted() || i.getInviter().isDeleted()
                || !friendService.areFriends(meId, inviterId) || !friendService.areFriends(inviterId, meId)) {
            throw new BusinessException(ErrorCode.ROOM_NOT_FOUND);
        }
        if (!room.isMember(meId)) {
            if (room.getMembers().size() >= MAX_MEMBERS) throw new BusinessException(ErrorCode.INVALID_INPUT, "방 인원이 가득 찼어요.");
            room.unban(meId);   // 방장이 직접 초대했으므로 이전 강퇴 기록은 해제
            room.addMember(userService.getActiveUser(meId), p.name().strip(), p.icon(), p.colorHex(), GroupRole.MEMBER, null);
        }
        i.respond(RoomInvite.Status.ACCEPTED, now());
        invites.flush();
        events.publishEvent(new PushMessage(inviterId, "모임 초대 수락",
                i.getTarget().fullHandle() + "님이 '" + room.getTitle() + "' 모임에 참여했어요."));
        return room.getId();
    }

    @Transactional
    public void reject(Long meId, String inviteId) {
        RoomInvite i = pendingFor(meId, inviteId);
        i.respond(RoomInvite.Status.REJECTED, now());
        invites.flush();
    }

    private RoomInvite pendingFor(Long meId, String inviteId) {
        if (inviteId == null || inviteId.length() > 64) throw new BusinessException(ErrorCode.ROOM_NOT_FOUND);
        return invites.findById(inviteId)
                .filter(RoomInvite::isPending)
                .filter(i -> i.getTarget().getId().equals(meId))
                .orElseThrow(() -> new BusinessException(ErrorCode.ROOM_NOT_FOUND));
    }

    private GroupRoom managedRoom(Long meId, String roomId) {
        GroupRoom room = rooms.findById(roomId)
                .filter(r -> !r.isDeleted() && r.isMember(meId))
                .orElseThrow(() -> new BusinessException(ErrorCode.ROOM_NOT_FOUND));
        boolean manager = room.findMember(meId).map(m -> m.getRole().canManageRoom()).orElse(false);
        if (!manager) throw new BusinessException(ErrorCode.ROOM_FORBIDDEN);
        return room;
    }

    private boolean hasValidCode(GroupRoom room) {
        return room.getInviteCode() != null && codeRepository.findById(room.getInviteCode())
                .map(c -> c.isValidFor(room.getId(), now())).orElse(false);
    }

    private InviteResponse toResponse(RoomInvite i, Long meId) {
        boolean incoming = !i.getInviter().getId().equals(meId);
        GroupRoom room = i.getRoom();
        String code = incoming && i.isPending() && hasValidCode(room) ? room.getInviteCode() : null;
        return new InviteResponse(i.getId(), room.getId(), room.getTitle(), room.getTitle(), room.getCategoryTag(),
                i.getInviter().getNickname(), i.getInviter().getPublicId(), code, i.getStatus().name(),
                incoming ? "incoming" : "outgoing",
                PublicUserResponse.from(i.getInviter(), true), PublicUserResponse.from(i.getTarget(), true),
                i.getCreatedAt() == null ? null : i.getCreatedAt().toInstant(ZoneOffset.UTC));
    }

    private LocalDateTime now() {
        return LocalDateTime.now(clock);
    }
}
