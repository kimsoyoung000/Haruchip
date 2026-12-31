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
    private final com.haruchip.domain.categoryshare.repository.CategoryShareRequestRepository shareRequests;
    private final com.haruchip.global.ratelimit.RateLimiter rateLimiter;

    /** 공유방 payload 쓰기: 사용자당 분당 상한 (폴링 동기화 여유 포함) */
    static final int MAX_PAYLOAD_WRITES_PER_MINUTE = 120;

    @Transactional
    public SharedRoomResponse join(Long meId, String code, JoinRequest req) {
        userService.getActiveUser(meId);
        code = internalCode(code);
        SharedSyncRoom room = repository.findById(code).orElse(null);
        if (room != null) {
            if (room.getRoomType() != req.type()) throw new BusinessException(ErrorCode.SHARED_ROOM_NOT_FOUND);
            if (room.isMember(meId)) return toResponse(room, false);
            if (room.isBanned(meId)) throw new BusinessException(ErrorCode.SHARED_ROOM_NOT_FOUND);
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
            if (!friendService.areFriends(meId, partnerId) || !friendService.areFriends(partnerId, meId)) {
                throw new BusinessException(ErrorCode.FRIEND_REQUEST_NOT_FOUND);
            }
            if (!PartnerRoomCodes.isPairCode(code, meId, partnerId)) throw new BusinessException(ErrorCode.INVALID_INPUT, "공유방 코드 형식이 올바르지 않습니다.");
            // 상대가 수락한 연동 요청이 있어야만 두 사람 방을 만들 수 있다 (일방적으로 상대를 방에 넣는 것 방지)
            if (!shareRequests.existsAcceptedBetween(code, meId, partnerId)) {
                throw new BusinessException(ErrorCode.CATEGORY_SHARE_NOT_FOUND);
            }
            created.join(partnerId);
        } else if (!code.startsWith("MIL-") || code.length() < militaryMinCodeLength) {
            throw new BusinessException(ErrorCode.INVALID_INPUT, "군대 공유 코드 형식이 올바르지 않습니다.");
        }
        return toResponse(repository.save(created), true);
    }

    public SharedRoomResponse get(Long meId, String code) {
        return toResponse(memberRoom(meId, code), false);
    }

    @Transactional
    public SharedRoomResponse updatePayload(Long meId, String code, PayloadRequest req) {
        if (!rateLimiter.tryAcquire("sharedroom:payload:user:" + meId, MAX_PAYLOAD_WRITES_PER_MINUTE,
                java.time.Duration.ofMinutes(1))) {
            throw new BusinessException(ErrorCode.TOO_MANY_REQUESTS);
        }
        SharedSyncRoom room = memberRoom(meId, code);
        if (req.expectedVersion() != null && !req.expectedVersion().equals(room.getVersion())) {
            throw new BusinessException(ErrorCode.SHARED_ROOM_CONFLICT);
        }
        // 병합 "후" 최종 문서 크기를 검증한다 (조각 여러 번 병합으로 상한을 넘기는 우회 방지)
        Map<String, Object> result;
        if (Boolean.FALSE.equals(req.merge()) || room.getPayload() == null) {
            result = req.payload();
        } else {
            result = new java.util.LinkedHashMap<>(room.getPayload());
            result.putAll(req.payload());
        }
        try {
            if (objectMapper.writeValueAsString(result).length() > MAX_PAYLOAD_CHARS) {
                throw new BusinessException(ErrorCode.PAYLOAD_TOO_LARGE);
            }
        } catch (JsonProcessingException e) {
            throw new BusinessException(ErrorCode.INVALID_INPUT);
        }
        fileReferences.validateNewReferences(meId, room.getPayload(), result);
        room.updatePayload(result, meId);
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
        room.kickAndBan(targetId);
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

    /** 군대 공유 코드: MIL- + 영숫자/하이픈 4~56자 (전체 64자 이하, 저장 컬럼 길이 안) */
    private static final java.util.regex.Pattern MILITARY_CODE = java.util.regex.Pattern.compile("^MIL-[A-Za-z0-9-]{4,56}$");
    private static final java.security.SecureRandom RANDOM = new java.security.SecureRandom();
    private static final String BASE32 = "ABCDEFGHIJKLMNOPQRSTUVWXYZ234567";

    /**
     * 새로 만드는 군대 코드의 최소 길이("MIL-" 포함). 기존 앱이 만드는 MIL-XXXX-XXXX(13자)가 통과하는 값이 기본이고,
     * 앱이 서버 발급 코드(issueMilitaryCode)로 바뀐 뒤 운영에서 36 으로 올린다.
     */
    @org.springframework.beans.factory.annotation.Value("${haruchip.shared-room.military-min-code-length:13}")
    private int militaryMinCodeLength = 13;

    /** 고엔트로피(160비트) 군대 공유 코드를 서버가 발급한다. 총 36자. */
    public String issueMilitaryCode(Long meId) {
        userService.getActiveUser(meId);
        if (!rateLimiter.tryAcquire("sharedroom:milcode:user:" + meId, 20, java.time.Duration.ofHours(1))) {
            throw new BusinessException(ErrorCode.TOO_MANY_REQUESTS);
        }
        StringBuilder sb = new StringBuilder("MIL-");
        for (int i = 0; i < 32; i++) sb.append(BASE32.charAt(RANDOM.nextInt(BASE32.length())));
        return sb.toString();
    }

    private static final java.util.regex.Pattern EXTERNAL_PAIR =
            java.util.regex.Pattern.compile("^(" + PartnerRoomCodes.PREFIX_REGEX + ")_([0-9a-f-]{36})_([0-9a-f-]{36})$");
    private static final java.util.regex.Pattern INTERNAL_PAIR =
            java.util.regex.Pattern.compile("^(" + PartnerRoomCodes.PREFIX_REGEX + ")_([0-9]+)_([0-9]+)$");

    /** 앱이 쓰는 코드(공개 ID) → 저장용 코드(내부 ID). 여행 1건 코드(travel_trip_...)도 허용한다. */
    public String internalCode(String code) {
        if (code.startsWith("MIL-")) {
            if (!MILITARY_CODE.matcher(code).matches()) throw new BusinessException(ErrorCode.INVALID_INPUT, "군대 공유 코드 형식이 올바르지 않습니다.");
            return code;
        }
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
