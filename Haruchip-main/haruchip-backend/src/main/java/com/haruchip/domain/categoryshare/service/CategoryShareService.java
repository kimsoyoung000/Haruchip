package com.haruchip.domain.categoryshare.service;

import com.fasterxml.jackson.core.JsonProcessingException;
import com.fasterxml.jackson.databind.ObjectMapper;
import com.haruchip.domain.categoryshare.dto.CategoryShareDtos.CreateRequest;
import com.haruchip.domain.categoryshare.dto.CategoryShareDtos.Response;
import com.haruchip.domain.categoryshare.entity.CategoryShareRequest;
import com.haruchip.domain.categoryshare.entity.CategoryShareScope;
import com.haruchip.domain.categoryshare.entity.CategoryShareStatus;
import com.haruchip.domain.categoryshare.repository.CategoryShareRequestRepository;
import com.haruchip.domain.friend.service.FriendService;
import com.haruchip.domain.push.PushMessage;
import com.haruchip.domain.sharedroom.PartnerRoomCodes;
import com.haruchip.domain.sharedroom.service.SharedRoomService;
import com.haruchip.domain.user.dto.PublicUserResponse;
import com.haruchip.domain.user.entity.User;
import com.haruchip.domain.user.repository.UserRepository;
import com.haruchip.domain.user.service.PublicUserIds;
import com.haruchip.domain.user.service.UserService;
import com.haruchip.global.error.BusinessException;
import com.haruchip.global.error.ErrorCode;
import lombok.RequiredArgsConstructor;
import org.springframework.context.ApplicationEventPublisher;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

import java.time.Clock;
import java.time.LocalDateTime;
import java.time.ZoneOffset;
import java.util.List;
import java.util.Set;
import java.util.UUID;

/**
 * 카테고리 연동 요청. 모든 동작은 토큰의 사용자(me) 기준 — 본문의 사용자 ID 는 "상대"로만 쓴다 (§9-1).
 * <ul>
 *   <li>보내기: 친구에게만. 커플·군대·결혼준비는 CATEGORY, 여행은 TRIP(1건)</li>
 *   <li>취소: 보낸 사람만 / 수락·거절: 받은 사람만, 대기 중일 때 한 번만</li>
 * </ul>
 * 수락 후 실제 공유는 앱이 공유방(/api/shared-rooms)에 들어가며 이뤄진다. 서버는 상대 데이터를 지우지 않는다.
 */
@Service
@RequiredArgsConstructor
@Transactional(readOnly = true)
public class CategoryShareService {

    static final Set<String> CATEGORY_KEYS = Set.of("couple", "travel", "military", "wedding");
    static final int MAX_PENDING_OUTGOING = 50;
    static final int MAX_SNAPSHOT_CHARS = 256 * 1024;

    private final CategoryShareRequestRepository repository;
    private final UserRepository userRepository;
    private final UserService userService;
    private final FriendService friendService;
    private final SharedRoomService sharedRoomService;
    private final PublicUserIds publicIds;
    private final ObjectMapper objectMapper;
    private final ApplicationEventPublisher events;
    private final Clock clock;

    public List<Response> list(Long meId) {
        return repository.findAllForUser(meId, CategoryShareStatus.PENDING).stream()
                .filter(r -> !r.getRequester().isDeleted() && !r.getRecipient().isDeleted())
                .map(r -> toResponse(r, meId))
                .toList();
    }

    @Transactional
    public Response create(Long meId, CreateRequest req) {
        User me = userService.getActiveUser(meId);
        Long recipientId = publicIds.internal(req.recipientUserId());
        if (meId.equals(recipientId)) throw new BusinessException(ErrorCode.FRIEND_SELF);
        User recipient = userRepository.findById(recipientId).filter(u -> !u.isDeleted())
                .orElseThrow(() -> new BusinessException(ErrorCode.USER_NOT_FOUND));
        if (!friendService.areFriends(meId, recipientId) || !friendService.areFriends(recipientId, meId)) {
            throw new BusinessException(ErrorCode.CATEGORY_SHARE_NOT_FRIEND);
        }

        String categoryKey = req.categoryKey().strip();
        if (!CATEGORY_KEYS.contains(categoryKey)) {
            throw new BusinessException(ErrorCode.INVALID_INPUT, "연동할 수 없는 카테고리입니다.");
        }
        boolean trip = "travel".equals(categoryKey);
        CategoryShareScope scope = trip ? CategoryShareScope.TRIP : CategoryShareScope.CATEGORY;
        if (req.shareScope() != null && !req.shareScope().isBlank()
                && !scope.name().equalsIgnoreCase(req.shareScope().strip())) {
            throw new BusinessException(ErrorCode.INVALID_INPUT, "여행은 일정 1건(TRIP), 그 외는 카테고리 전체(CATEGORY)만 연동할 수 있습니다.");
        }
        if (trip && (req.targetTripId() == null || req.targetTripId().isBlank())) {
            throw new BusinessException(ErrorCode.INVALID_INPUT, "연동할 여행 일정을 선택해 주세요.");
        }

        // 공유방 코드: 두 사람 쌍 코드여야 하고, 여행은 travel_trip_ 코드만
        String roomCode = sharedRoomService.internalCode(req.sharedRoomCode().strip());
        if (!PartnerRoomCodes.isPairCode(roomCode, meId, recipientId) || PartnerRoomCodes.isTripCode(roomCode) != trip) {
            throw new BusinessException(ErrorCode.INVALID_INPUT, "공유방 코드 형식이 올바르지 않습니다.");
        }
        if (req.snapshotPayload() != null) assertSnapshotSize(req);

        // 같은 요청을 두 번 보내면 기존 대기 요청을 돌려준다 (앱 재시도 안전)
        var duplicate = repository.findFirstByRequesterIdAndRecipientIdAndSharedRoomCodeAndStatus(
                meId, recipientId, roomCode, CategoryShareStatus.PENDING);
        if (duplicate.isPresent()) return toResponse(duplicate.get(), meId);
        if (repository.countByRequesterIdAndStatus(meId, CategoryShareStatus.PENDING) >= MAX_PENDING_OUTGOING) {
            throw new BusinessException(ErrorCode.CATEGORY_SHARE_TOO_MANY);
        }

        CategoryShareRequest saved = repository.saveAndFlush(CategoryShareRequest.builder()
                .id("csr_" + UUID.randomUUID())
                .requester(me)
                .recipient(recipient)
                .categoryKey(categoryKey)
                .shareScope(scope)
                .sourceCategoryId(blankToNull(req.sourceCategoryId()))
                .sourceCategoryName(blankToNull(req.sourceCategoryName()))
                .targetTripId(trip ? req.targetTripId().strip() : null)
                .targetTripTitle(trip ? blankToNull(req.targetTripTitle()) : null)
                .sharedRoomCode(roomCode)
                .snapshotPayload(req.snapshotPayload())
                .build());
        events.publishEvent(new PushMessage(recipientId, "카테고리 연동 요청",
                me.fullHandle() + "님이 " + label(categoryKey) + " 연동을 요청했어요."));
        return toResponse(saved, meId);
    }

    /** 보낸 사람이 취소 */
    @Transactional
    public void cancel(Long meId, String requestId) {
        CategoryShareRequest r = pending(requestId);
        if (!r.getRequester().getId().equals(meId)) throw new BusinessException(ErrorCode.CATEGORY_SHARE_NOT_FOUND);
        r.respond(CategoryShareStatus.CANCELED, now());
        repository.flush();
    }

    /** 받은 사람이 수락 — 그때도 서로 친구여야 한다 */
    @Transactional
    public Response accept(Long meId, String requestId) {
        CategoryShareRequest r = pending(requestId);
        if (!r.getRecipient().getId().equals(meId)) throw new BusinessException(ErrorCode.CATEGORY_SHARE_NOT_FOUND);
        Long requesterId = r.getRequester().getId();
        if (r.getRequester().isDeleted()
                || !friendService.areFriends(meId, requesterId) || !friendService.areFriends(requesterId, meId)) {
            throw new BusinessException(ErrorCode.CATEGORY_SHARE_NOT_FRIEND);
        }
        r.respond(CategoryShareStatus.ACCEPTED, now());
        repository.flush();
        User me = r.getRecipient();
        events.publishEvent(new PushMessage(requesterId, "카테고리 연동 수락",
                me.fullHandle() + "님이 " + label(r.getCategoryKey()) + " 연동을 수락했어요."));
        return toResponse(r, meId);
    }

    /** 받은 사람이 거절 */
    @Transactional
    public void reject(Long meId, String requestId) {
        CategoryShareRequest r = pending(requestId);
        if (!r.getRecipient().getId().equals(meId)) throw new BusinessException(ErrorCode.CATEGORY_SHARE_NOT_FOUND);
        r.respond(CategoryShareStatus.REJECTED, now());
        repository.flush();
    }

    /** 대기 중인 요청만 — 남의 요청·이미 처리된 요청은 모두 404 (존재 여부를 알리지 않는다) */
    private CategoryShareRequest pending(String requestId) {
        if (requestId == null || requestId.length() > 64) throw new BusinessException(ErrorCode.CATEGORY_SHARE_NOT_FOUND);
        return repository.findById(requestId).filter(CategoryShareRequest::isPending)
                .orElseThrow(() -> new BusinessException(ErrorCode.CATEGORY_SHARE_NOT_FOUND));
    }

    private void assertSnapshotSize(CreateRequest req) {
        try {
            if (objectMapper.writeValueAsString(req.snapshotPayload()).length() > MAX_SNAPSHOT_CHARS) {
                throw new BusinessException(ErrorCode.PAYLOAD_TOO_LARGE);
            }
        } catch (JsonProcessingException e) {
            throw new BusinessException(ErrorCode.INVALID_INPUT);
        }
    }

    private Response toResponse(CategoryShareRequest r, Long meId) {
        boolean outgoing = r.getRequester().getId().equals(meId);
        return new Response(
                r.getId(),
                r.getCategoryKey(),
                r.getShareScope().name(),
                r.getSourceCategoryId(),
                r.getSourceCategoryName(),
                r.getTargetTripId(),
                r.getTargetTripTitle(),
                sharedRoomService.externalCode(r.getSharedRoomCode()),
                r.getStatus().name(),
                r.getSnapshotPayload(),
                r.getVersion(),
                PublicUserResponse.from(r.getRequester(), true),
                PublicUserResponse.from(r.getRecipient(), true),
                outgoing ? "outgoing" : "incoming",
                r.getCreatedAt() == null ? null : r.getCreatedAt().toInstant(ZoneOffset.UTC),
                r.getUpdatedAt() == null ? null : r.getUpdatedAt().toInstant(ZoneOffset.UTC),
                r.getRespondedAt() == null ? null : r.getRespondedAt().toInstant(ZoneOffset.UTC));
    }

    private LocalDateTime now() {
        return LocalDateTime.now(clock);
    }

    private static String blankToNull(String s) {
        return s == null || s.isBlank() ? null : s.strip();
    }

    private static String label(String key) {
        return switch (key) {
            case "couple" -> "커플";
            case "travel" -> "여행";
            case "military" -> "군대";
            case "wedding" -> "결혼준비";
            default -> "카테고리";
        };
    }
}
