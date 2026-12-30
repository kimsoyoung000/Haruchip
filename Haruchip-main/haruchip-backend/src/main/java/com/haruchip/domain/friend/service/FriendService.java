package com.haruchip.domain.friend.service;

import com.haruchip.domain.categoryshare.entity.CategoryShareStatus;
import com.haruchip.domain.categoryshare.repository.CategoryShareRequestRepository;
import com.haruchip.domain.friend.dto.FriendResponse;
import com.haruchip.domain.push.PushMessage;
import org.springframework.context.ApplicationEventPublisher;
import com.haruchip.domain.friend.entity.FriendRelationship;
import com.haruchip.domain.friend.entity.FriendStatus;
import com.haruchip.domain.friend.repository.FriendRelationshipRepository;
import com.haruchip.domain.sharedroom.PartnerRoomCodes;
import com.haruchip.domain.sharedroom.entity.SharedRoomType;
import com.haruchip.domain.sharedroom.repository.SharedSyncRoomRepository;
import com.haruchip.domain.user.entity.User;
import com.haruchip.domain.user.repository.UserRepository;
import com.haruchip.domain.user.service.UserService;
import com.haruchip.global.error.BusinessException;
import com.haruchip.global.error.ErrorCode;
import lombok.RequiredArgsConstructor;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

import java.time.Clock;
import java.time.Duration;
import java.time.LocalDateTime;
import java.util.List;
import java.util.Optional;

/**
 * 친구 관계. 관계는 "내 입장" 한 행씩 양쪽에 둔다 — A→B 요청 = (A,B,PENDING) + (B,A,INCOMING).
 * 모든 메서드는 로그인 사용자(me)를 기준으로만 동작한다 — 요청 본문의 userId 를 "나"로 믿지 않는다.
 */
@Service
@RequiredArgsConstructor
@Transactional(readOnly = true)
public class FriendService {

    private final FriendRelationshipRepository repository;
    private final UserRepository userRepository;
    private final UserService userService;
    private final SharedSyncRoomRepository sharedRoomRepository;
    private final Clock clock;
    private final ApplicationEventPublisher events;
    private final CategoryShareRequestRepository categoryShareRequests;

    static final Duration REMIND_COOLDOWN = Duration.ofMinutes(10);

    public List<FriendResponse> list(Long meId) {
        return repository.findAllByOwnerId(meId).stream()
                .filter(r -> !r.getTarget().isDeleted())
                .map(FriendResponse::from)
                .toList();
    }

    /** 친구 요청. 상대가 이미 나에게 요청했다면 즉시 친구가 된다. */
    @Transactional
    public FriendResponse request(Long meId, Long targetId) {
        if (meId.equals(targetId)) throw new BusinessException(ErrorCode.FRIEND_SELF);
        User me = userService.getActiveUser(meId);
        User target = userRepository.findById(targetId).filter(u -> !u.isDeleted())
                .orElseThrow(() -> new BusinessException(ErrorCode.USER_NOT_FOUND));

        Optional<FriendRelationship> mine = repository.findByOwnerIdAndTargetId(meId, targetId);
        Optional<FriendRelationship> theirs = repository.findByOwnerIdAndTargetId(targetId, meId);
        if (theirs.map(t -> t.getStatus() == FriendStatus.BLOCKED).orElse(false)
                || mine.map(m -> m.getStatus() == FriendStatus.BLOCKED).orElse(false)) {
            throw new BusinessException(ErrorCode.FRIEND_BLOCKED);
        }
        if (mine.isPresent()) {
            FriendRelationship m = mine.get();
            if (m.getStatus() == FriendStatus.INCOMING) {
                m.changeStatus(FriendStatus.ACCEPTED);
                theirs.ifPresentOrElse(t -> t.changeStatus(FriendStatus.ACCEPTED),
                        () -> repository.save(rel(target, me, FriendStatus.ACCEPTED)));
                notifyAccepted(me, targetId);
            }
            return FriendResponse.from(m);
        }
        FriendRelationship created = repository.save(rel(me, target, FriendStatus.PENDING));
        theirs.ifPresentOrElse(t -> t.changeStatus(FriendStatus.INCOMING),
                () -> repository.save(rel(target, me, FriendStatus.INCOMING)));
        notifyRequest(me, targetId);
        return FriendResponse.from(created);
    }

    /** 상대가 요청을 놓쳤을 때 '다시 알림'. 내가 보낸, 아직 수락 전인 요청만 가능하다. */
    @Transactional
    public FriendResponse remind(Long meId, Long targetId) {
        FriendRelationship mine = repository.findByOwnerIdAndTargetId(meId, targetId)
                .filter(r -> r.getStatus() == FriendStatus.PENDING)
                .orElseThrow(() -> new BusinessException(ErrorCode.FRIEND_REQUEST_NOT_FOUND));
        LocalDateTime now = LocalDateTime.now(clock);
        if (mine.getRemindedAt() != null && mine.getRemindedAt().plus(REMIND_COOLDOWN).isAfter(now)) {
            throw new BusinessException(ErrorCode.FRIEND_REMIND_TOO_SOON);
        }
        FriendRelationship theirs = repository.findByOwnerIdAndTargetId(targetId, meId)
                .orElseGet(() -> repository.save(rel(mine.getTarget(), mine.getOwner(), FriendStatus.INCOMING)));
        if (theirs.getStatus() == FriendStatus.BLOCKED) throw new BusinessException(ErrorCode.FRIEND_BLOCKED);
        mine.markReminded(now);
        theirs.markReminded(now);
        notifyRequest(mine.getOwner(), targetId);
        return FriendResponse.from(mine);
    }

    /** 받은 요청 수락 */
    @Transactional
    public FriendResponse accept(Long meId, Long targetId) {
        FriendRelationship mine = repository.findByOwnerIdAndTargetId(meId, targetId)
                .filter(r -> r.getStatus() == FriendStatus.INCOMING)
                .orElseThrow(() -> new BusinessException(ErrorCode.FRIEND_REQUEST_NOT_FOUND));
        mine.changeStatus(FriendStatus.ACCEPTED);
        repository.findByOwnerIdAndTargetId(targetId, meId).ifPresentOrElse(
                t -> t.changeStatus(FriendStatus.ACCEPTED),
                () -> repository.save(rel(mine.getTarget(), mine.getOwner(), FriendStatus.ACCEPTED)));
        notifyAccepted(mine.getOwner(), targetId);
        return FriendResponse.from(mine);
    }

    /** 요청 거절 / 보낸 요청 취소 / 친구 삭제 — 양쪽 행 제거 (상대가 나를 차단한 행은 유지) */
    /**
     * 두 사람의 커플/결혼 파트너방에서 상대를 내보낸다 — 차단·친구 삭제 시 호출.
     * (예전엔 헤어진 상대가 계속 커플 데이터를 읽고 쓸 수 있었다, 보안 리뷰 H-1)
     */
    private void revokePartnerRooms(Long meId, Long targetId) {
        sharedRoomRepository.findAllByRoomTypeAndRoomCodeEndingWith(
                        SharedRoomType.CATEGORY_PARTNER, PartnerRoomCodes.pairSuffix(meId, targetId))
                .forEach(room -> room.leave(targetId));
        LocalDateTime now = LocalDateTime.now(clock);
        categoryShareRequests.findPendingBetween(meId, targetId)
                .forEach(r -> r.respond(CategoryShareStatus.CANCELED, now));
    }

    @Transactional
    public void remove(Long meId, Long targetId) {
        revokePartnerRooms(meId, targetId);
        repository.findByOwnerIdAndTargetId(meId, targetId)
                .filter(r -> r.getStatus() != FriendStatus.BLOCKED)
                .ifPresent(repository::delete);
        repository.findByOwnerIdAndTargetId(targetId, meId)
                .filter(r -> r.getStatus() != FriendStatus.BLOCKED)
                .ifPresent(repository::delete);
    }

    @Transactional
    public FriendResponse block(Long meId, Long targetId) {
        if (meId.equals(targetId)) throw new BusinessException(ErrorCode.FRIEND_SELF);
        User me = userService.getActiveUser(meId);
        User target = userRepository.findById(targetId)
                .orElseThrow(() -> new BusinessException(ErrorCode.USER_NOT_FOUND));
        revokePartnerRooms(meId, targetId);
        FriendRelationship mine = repository.findByOwnerIdAndTargetId(meId, targetId)
                .orElseGet(() -> repository.save(rel(me, target, FriendStatus.BLOCKED)));
        mine.changeStatus(FriendStatus.BLOCKED);
        repository.findByOwnerIdAndTargetId(targetId, meId)
                .filter(r -> r.getStatus() != FriendStatus.BLOCKED)
                .ifPresent(repository::delete);
        return FriendResponse.from(mine);
    }

    @Transactional
    public void unblock(Long meId, Long targetId) {
        repository.findByOwnerIdAndTargetId(meId, targetId)
                .filter(r -> r.getStatus() == FriendStatus.BLOCKED)
                .ifPresent(repository::delete);
    }

    /** 내가 보는 별명 — 내 행에만 저장되므로 상대에게 보이지 않는다 */
    @Transactional
    public FriendResponse alias(Long meId, Long targetId, String alias) {
        FriendRelationship mine = repository.findByOwnerIdAndTargetId(meId, targetId)
                .orElseThrow(() -> new BusinessException(ErrorCode.FRIEND_REQUEST_NOT_FOUND));
        mine.changeAlias(alias);
        return FriendResponse.from(mine);
    }

    /** 두 사람이 서로 친구인지 (공유방 파트너 연결 검증용) */
    public boolean areFriends(Long a, Long b) {
        return repository.findByOwnerIdAndTargetId(a, b).map(r -> r.getStatus() == FriendStatus.ACCEPTED).orElse(false);
    }

    private void notifyRequest(User from, Long toId) {
        events.publishEvent(new PushMessage(toId, "친구 요청", from.fullHandle() + "님이 친구 요청을 보냈어요."));
    }

    private void notifyAccepted(User from, Long toId) {
        events.publishEvent(new PushMessage(toId, "친구 수락", from.fullHandle() + "님이 친구 요청을 수락했어요."));
    }

    private static FriendRelationship rel(User owner, User target, FriendStatus status) {
        return FriendRelationship.builder().owner(owner).target(target).status(status).build();
    }
}
