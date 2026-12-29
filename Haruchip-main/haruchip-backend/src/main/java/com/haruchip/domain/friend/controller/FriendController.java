package com.haruchip.domain.friend.controller;

import com.haruchip.domain.friend.dto.AliasBody;
import com.haruchip.domain.friend.dto.FriendRequestBody;
import com.haruchip.domain.friend.dto.FriendResponse;
import com.haruchip.domain.friend.service.FriendService;
import com.haruchip.global.security.AuthUser;
import jakarta.validation.Valid;
import lombok.RequiredArgsConstructor;
import org.springframework.http.ResponseEntity;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.web.bind.annotation.DeleteMapping;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.PutMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RestController;

import java.util.List;

/**
 * 친구 — Firestore users/{uid}/friend_requests 대체.
 * <pre>
 * GET    /api/friends                       내 관계 전체 (pending/incoming/accepted/blocked)
 * POST   /api/friends/requests              {"targetUserId":"12"} 친구 요청
 * POST   /api/friends/{id}/accept           받은 요청 수락
 * POST   /api/friends/{id}/remind           보낸 요청 다시 알림 (10분에 한 번)
 * DELETE /api/friends/{id}                  거절 / 요청 취소 / 친구 삭제
 * POST   /api/friends/{id}/block            차단        DELETE /api/friends/{id}/block 차단 해제
 * PUT    /api/friends/{id}/alias            {"alias":"단짝"} 별명
 * </pre>
 */
@RestController
@RequestMapping("/api/friends")
@RequiredArgsConstructor
public class FriendController {

    private final com.haruchip.domain.user.service.PublicUserIds publicIds;
    private final FriendService friendService;

    @GetMapping
    public List<FriendResponse> list(@AuthenticationPrincipal AuthUser me) {
        return friendService.list(me.id());
    }

    @PostMapping("/requests")
    public FriendResponse request(@AuthenticationPrincipal AuthUser me, @Valid @RequestBody FriendRequestBody body) {
        return friendService.request(me.id(), publicIds.internal(body.targetUserId()));
    }

    @PostMapping("/{targetUserId}/remind")
    public FriendResponse remind(@AuthenticationPrincipal AuthUser me, @PathVariable String targetUserId) {
        return friendService.remind(me.id(), publicIds.internal(targetUserId));
    }

    @PostMapping("/{targetUserId}/accept")
    public FriendResponse accept(@AuthenticationPrincipal AuthUser me, @PathVariable String targetUserId) {
        return friendService.accept(me.id(), publicIds.internal(targetUserId));
    }

    @DeleteMapping("/{targetUserId}")
    public ResponseEntity<Void> remove(@AuthenticationPrincipal AuthUser me, @PathVariable String targetUserId) {
        friendService.remove(me.id(), publicIds.internal(targetUserId));
        return ResponseEntity.noContent().build();
    }

    @PostMapping("/{targetUserId}/block")
    public FriendResponse block(@AuthenticationPrincipal AuthUser me, @PathVariable String targetUserId) {
        return friendService.block(me.id(), publicIds.internal(targetUserId));
    }

    @DeleteMapping("/{targetUserId}/block")
    public ResponseEntity<Void> unblock(@AuthenticationPrincipal AuthUser me, @PathVariable String targetUserId) {
        friendService.unblock(me.id(), publicIds.internal(targetUserId));
        return ResponseEntity.noContent().build();
    }

    @PutMapping("/{targetUserId}/alias")
    public FriendResponse alias(@AuthenticationPrincipal AuthUser me, @PathVariable String targetUserId,
                                @Valid @RequestBody AliasBody body) {
        return friendService.alias(me.id(), publicIds.internal(targetUserId), body.alias());
    }
}
