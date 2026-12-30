package com.haruchip.domain.sharedroom.service;

import com.fasterxml.jackson.core.JsonProcessingException;
import com.fasterxml.jackson.databind.ObjectMapper;
import com.haruchip.domain.friend.service.FriendService;
import com.haruchip.domain.sharedroom.PartnerRoomCodes;
import com.haruchip.domain.sharedroom.dto.SharedRoomDtos.JoinRequest;
import com.haruchip.domain.sharedroom.dto.SharedRoomDtos.PayloadRequest;
import com.haruchip.domain.sharedroom.dto.SharedRoomDtos.SharedRoomResponse;
import com.haruchip.domain.sharedroom.entity.SharedRoomType;
import com.haruchip.domain.sharedroom.entity.SharedSyncRoom;
import com.haruchip.domain.sharedroom.repository.SharedSyncRoomRepository;
import com.haruchip.domain.user.service.UserService;
import com.haruchip.global.error.BusinessException;
import com.haruchip.global.error.ErrorCode;
import lombok.RequiredArgsConstructor;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

import java.time.ZoneOffset;
import java.util.Map;

/**
 * 커플/군대 파트너 공유방 — Firestore category_partner_rooms, military_shared_rooms 대체.
 * Firestore 에는 접근 제어가 없었다(코드만 알면 누구나 읽기/쓰기). 여기서는 멤버만 읽고 쓴다.
 */
@Service
@RequiredArgsConstructor
@Transactional(readOnly = true)
public class SharedRoomService {

    static final int MAX_PAYLOAD_CHARS = 512 * 1024;

    private final SharedSyncRoomRepository repository;
    private final FriendService friendService;
    private final UserService userService;
    private final ObjectMapper objectMapper;
    private final com.haruchip.domain.file.service.SharedFileReferences fileReferences;
    private final com.haruchip.domain.user.service.PublicUserIds publicIds;

    @Transactional
    public SharedRoomResponse join(Long meId, String code, JoinRequest req) {
        userService.getActiveUser(meId);
        code = internalCode(code);
        SharedSyncRoom room = repository.findById(code).orElse(null);
        if (room != null) {
            if (room.getRoomType() != req.type()) throw new BusinessException(ErrorCode.SHARED_ROOM_NOT_FOUND);
            if (room.isMember(meId)) return toResponse(room, false);
            if (room.getRoomType() == SharedRoomType.MILITARY) {
                room.join(meId);   // 공유 코드를 받은 사람만 참가 가능 (코드 = 초대장)
                return toResponse(room, false);
            }
            throw new BusinessException(ErrorCode.SHARED_ROOM_NOT_FOUND);
        }

        SharedSyncRoom created = new SharedSyncRoom(code, req.type(), meId);
        if (req.type() == SharedRoomType.CATEGORY_PARTNER) {
            if (req.partnerUserId() == null) throw new BusinessException(ErrorCode.INVALID_INPUT, "partnerUserId 가 필요합니다.");
            Long partnerId = publicIds.internal(req.partnerUserId());
            if (!friendService.areFriends(meId, partnerId)) throw new BusinessException(ErrorCode.FRIEND_REQUEST_NOT_FOUND);
            if (!PartnerRoomCodes.isPairCode(code, meId, partnerId)) throw new BusinessException(ErrorCode.INVALID_INPUT, "공유방 코드 형식이 올바르지 않습니다.");
            created.join(partnerId);
        } else if (!code.startsWith("MIL-")) {
            throw new BusinessException(ErrorCode.INVALID_INPUT, "군대 공유 코드 형식이 올바르지 않습니다.");
        }
        return toResponse(repository.save(created), true);
    }

    public SharedRoomResponse get(Long meId, String code) {
        return toResponse(memberRoom(meId, code), false);
    }

    @Transactional
    public SharedRoomResponse updatePayload(Long meId, String code, PayloadRequest req) {
        SharedSyncRoom room = memberRoom(meId, code);
        if (req.expectedVersion() != null && !req.expectedVersion().equals(room.getVersion())) {
            throw new BusinessException(ErrorCode.SHARED_ROOM_CONFLICT);
        }
        try {
            if (objectMapper.writeValueAsString(req.payload()).length() > MAX_PAYLOAD_CHARS) {
                throw new BusinessException(ErrorCode.PAYLOAD_TOO_LARGE);
            }
        } catch (JsonProcessingException e) {
            throw new BusinessException(ErrorCode.INVALID_INPUT);
        }
        fileReferences.validateNewReferences(meId, room.getPayload(), req.payload());
        if (Boolean.FALSE.equals(req.merge())) room.updatePayload(req.payload(), meId);
        else room.mergePayload(req.payload(), meId);
        repository.saveAndFlush(room);
        return toResponse(room, false);
    }

    @Transactional
    public void leave(Long meId, String code) {
        memberRoom(meId, code).leave(meId);
    }

    /** 군대 공유방: 만든 사람이 멤버를 내보낸다 (유출된 코드로 들어온 사람 차단, 보안 리뷰 M-8) */
    @Transactional
    public void kick(Long meId, String code, Long targetId) {
        SharedSyncRoom room = memberRoom(meId, code);
        if (!room.isOwner(meId) || meId.equals(targetId)) throw new BusinessException(ErrorCode.ROOM_FORBIDDEN);
        if (!room.isMember(targetId)) throw new BusinessException(ErrorCode.ROOM_MEMBER_NOT_FOUND);
        room.leave(targetId);
    }

    /**
     * 멤버만 접근. 커플/결혼 파트너방은 추가로 "지금도 서로 친구인가"를 확인한다 —
     * 차단·친구 삭제 후에는 즉시 접근 불가 (보안 리뷰 H-1, 이중 방어).
     */
    private SharedSyncRoom memberRoom(Long meId, String code) {
        code = internalCode(code);
        SharedSyncRoom room = repository.findById(code).filter(r -> r.isMember(meId))
                .orElseThrow(() -> new BusinessException(ErrorCode.SHARED_ROOM_NOT_FOUND));
        if (room.getRoomType() == SharedRoomType.CATEGORY_PARTNER
                && room.othersThan(meId).stream().anyMatch(other -> !friendService.areFriends(meId, other))) {
            throw new BusinessException(ErrorCode.SHARED_ROOM_NOT_FOUND);
        }
        return room;
    }

    private static final java.util.regex.Pattern EXTERNAL_PAIR =
            java.util.regex.Pattern.compile("^(" + PartnerRoomCodes.PREFIX_REGEX + ")_([0-9a-f-]{36})_([0-9a-f-]{36})$");
    private static final java.util.regex.Pattern INTERNAL_PAIR =
            java.util.regex.Pattern.compile("^(" + PartnerRoomCodes.PREFIX_REGEX + ")_([0-9]+)_([0-9]+)$");

    /** 앱이 쓰는 코드(공개 ID) → 저장용 코드(내부 ID). 여행 1건 코드(travel_trip_...)도 허용한다. */
    public String internalCode(String code) {
        if (code.startsWith("MIL-")) return code;
        var m = EXTERNAL_PAIR.matcher(code);
        if (!m.matches()) throw new BusinessException(ErrorCode.INVALID_INPUT);
        String internal = m.group(1) + PartnerRoomCodes.pairSuffix(publicIds.internal(m.group(2)), publicIds.internal(m.group(3)));
        if (internal.length() > PartnerRoomCodes.MAX_LENGTH) throw new BusinessException(ErrorCode.INVALID_INPUT);
        return internal;
    }

    /** 저장용 코드(내부 ID) → 앱이 쓰는 코드(공개 ID) */
    public String externalCode(String code) {
        if (code.startsWith("MIL-")) return code;
        var m = INTERNAL_PAIR.matcher(code);
        if (!m.matches()) throw new BusinessException(ErrorCode.INVALID_INPUT);
        String[] ids = java.util.stream.Stream.of(publicIds.external(Long.valueOf(m.group(2))),
                publicIds.external(Long.valueOf(m.group(3)))).sorted().toArray(String[]::new);
        return m.group(1) + "_" + ids[0] + "_" + ids[1];
    }

    private SharedRoomResponse toResponse(SharedSyncRoom r, boolean created) {
        return new SharedRoomResponse(externalCode(r.getRoomCode()), r.getRoomType(),
                r.getPayload() == null ? Map.of() : r.getPayload(), r.getVersion(),
                r.getUpdatedBy() == null ? null : publicIds.external(r.getUpdatedBy()),
                r.getUpdatedAt() == null ? null : r.getUpdatedAt().toInstant(ZoneOffset.UTC), created);
    }
}
