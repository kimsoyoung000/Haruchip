package com.haruchip.domain.group.controller;

import com.haruchip.domain.group.dto.RoomDtos.AcceptInviteRequest;
import com.haruchip.domain.group.dto.RoomDtos.AvailabilityRequest;
import com.haruchip.domain.group.dto.RoomDtos.InviteRequest;
import com.haruchip.domain.group.dto.RoomDtos.InviteResponse;
import com.haruchip.domain.group.dto.RoomDtos.CommentRequest;
import com.haruchip.domain.group.dto.RoomDtos.CommentResponse;
import com.haruchip.domain.group.dto.RoomDtos.ConfirmDateRequest;
import com.haruchip.domain.group.dto.RoomDtos.CreateRoomRequest;
import com.haruchip.domain.group.dto.RoomDtos.EventRequest;
import com.haruchip.domain.group.dto.RoomDtos.EventResponse;
import com.haruchip.domain.group.dto.RoomDtos.InviteCodeResponse;
import com.haruchip.domain.group.dto.RoomDtos.JoinRoomRequest;
import com.haruchip.domain.group.dto.RoomDtos.PayoutRequest;
import com.haruchip.domain.group.dto.RoomDtos.JoinRoomResponse;
import com.haruchip.domain.group.dto.RoomDtos.MemberResponse;
import com.haruchip.domain.group.dto.RoomDtos.RoleRequest;
import com.haruchip.domain.group.dto.RoomDtos.RoomResponse;
import com.haruchip.domain.group.dto.RoomDtos.TransferHostRequest;
import com.haruchip.domain.group.dto.RoomDtos.UpdateMemberRequest;
import com.haruchip.domain.group.dto.RoomDtos.UpdateRoomRequest;
import com.haruchip.domain.group.service.RoomService;
import com.haruchip.global.security.AuthUser;
import jakarta.validation.Valid;
import lombok.RequiredArgsConstructor;
import org.springframework.http.HttpStatus;
import org.springframework.http.ResponseEntity;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.web.bind.annotation.DeleteMapping;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PatchMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.PutMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RestController;

import java.util.List;

/**
 * 모임(일정·정산)방 API — Firestore scheduleRooms / inviteCodes 대체.
 * 실시간 리스너 대신 클라이언트가 GET /api/rooms 를 주기적으로 호출(폴링)한다.
 */
@RestController
@RequestMapping("/api/rooms")
@RequiredArgsConstructor
public class RoomController {

    private final com.haruchip.domain.user.service.PublicUserIds publicIds;
    private final RoomService roomService;
    private final com.haruchip.domain.group.service.RoomInviteService inviteService;

    @GetMapping
    public List<RoomResponse> myRooms(@AuthenticationPrincipal AuthUser me) {
        return roomService.myRooms(me.id());
    }

    // ───────────── 모임 초대 (정식 API) ─────────────

    /** 내가 받았거나 보낸 대기 중 초대. 리터럴 경로라 /{roomId} 보다 먼저 매칭된다 */
    @GetMapping("/invites")
    public List<InviteResponse> invites(@AuthenticationPrincipal AuthUser me) {
        return inviteService.list(me.id());
    }

    @PostMapping("/{roomId}/invites")
    public ResponseEntity<Object> invite(@AuthenticationPrincipal AuthUser me, @PathVariable String roomId,
                                         @Valid @RequestBody InviteRequest req) {
        var created = inviteService.inviteAll(me.id(), roomId, req.targets());
        // 한 명(targetUserId)이면 단건, 여러 명(friendUids)이면 목록으로 돌려준다
        Object body = req.friendUids() == null || req.friendUids().isEmpty() ? created.get(0) : created;
        return ResponseEntity.status(HttpStatus.CREATED).body(body);
    }

    @DeleteMapping("/{roomId}/invites/{targetUid}")
    public ResponseEntity<Void> cancelInvite(@AuthenticationPrincipal AuthUser me, @PathVariable String roomId,
                                             @PathVariable String targetUid) {
        inviteService.cancel(me.id(), roomId, targetUid);
        return ResponseEntity.noContent().build();
    }

    @PostMapping("/invites/{inviteId}/accept")
    public JoinRoomResponse acceptInvite(@AuthenticationPrincipal AuthUser me, @PathVariable String inviteId,
                                         @Valid @RequestBody AcceptInviteRequest req) {
        return new JoinRoomResponse("joined", inviteService.accept(me.id(), inviteId, req.member()));
    }

    @PostMapping("/invites/{inviteId}/reject")
    public ResponseEntity<Void> rejectInvite(@AuthenticationPrincipal AuthUser me, @PathVariable String inviteId) {
        inviteService.reject(me.id(), inviteId);
        return ResponseEntity.noContent().build();
    }

    @GetMapping("/{roomId}")
    public RoomResponse get(@AuthenticationPrincipal AuthUser me, @PathVariable String roomId) {
        return roomService.get(me.id(), roomId);
    }

    @PostMapping
    public ResponseEntity<RoomResponse> create(@AuthenticationPrincipal AuthUser me,
                                               @Valid @RequestBody CreateRoomRequest req) {
        return ResponseEntity.status(HttpStatus.CREATED).body(roomService.create(me.id(), req));
    }

    @PostMapping("/join")
    public JoinRoomResponse join(@AuthenticationPrincipal AuthUser me, @Valid @RequestBody JoinRoomRequest req) {
        return roomService.join(me.id(), req);
    }

    @DeleteMapping("/{roomId}/members/me")
    public ResponseEntity<Void> leave(@AuthenticationPrincipal AuthUser me, @PathVariable String roomId) {
        roomService.leave(me.id(), roomId);
        return ResponseEntity.noContent().build();
    }

    @DeleteMapping("/{roomId}")
    public ResponseEntity<Void> delete(@AuthenticationPrincipal AuthUser me, @PathVariable String roomId) {
        roomService.delete(me.id(), roomId);
        return ResponseEntity.noContent().build();
    }

    @PatchMapping("/{roomId}")
    public ResponseEntity<Void> update(@AuthenticationPrincipal AuthUser me, @PathVariable String roomId,
                                       @Valid @RequestBody UpdateRoomRequest req) {
        roomService.changeColor(me.id(), roomId, req.sharedEventColorHex());
        return ResponseEntity.noContent().build();
    }

    @DeleteMapping("/{roomId}/members/{userId}")
    public ResponseEntity<Void> kick(@AuthenticationPrincipal AuthUser me, @PathVariable String roomId,
                                     @PathVariable String userId) {
        roomService.kick(me.id(), roomId, publicIds.internal(userId));
        return ResponseEntity.noContent().build();
    }

    @PutMapping("/{roomId}/members/{userId}/role")
    public MemberResponse changeRole(@AuthenticationPrincipal AuthUser me, @PathVariable String roomId,
                                     @PathVariable String userId, @Valid @RequestBody RoleRequest req) {
        return roomService.changeRole(me.id(), roomId, publicIds.internal(userId), req.role());
    }

    @PostMapping("/{roomId}/host")
    public ResponseEntity<Void> transferHost(@AuthenticationPrincipal AuthUser me, @PathVariable String roomId,
                                             @Valid @RequestBody TransferHostRequest req) {
        roomService.transferHost(me.id(), roomId, publicIds.internal(req.newHostUid()));
        return ResponseEntity.noContent().build();
    }

    @DeleteMapping("/{roomId}/invite-code")
    public ResponseEntity<Void> revokeCode(@AuthenticationPrincipal AuthUser me, @PathVariable String roomId) {
        roomService.revokeCode(me.id(), roomId);
        return ResponseEntity.noContent().build();
    }

    @PostMapping("/{roomId}/invite-code")
    public InviteCodeResponse reissueCode(@AuthenticationPrincipal AuthUser me, @PathVariable String roomId) {
        return roomService.reissueCode(me.id(), roomId);
    }

    @PutMapping("/{roomId}/availability/me")
    public ResponseEntity<Void> availability(@AuthenticationPrincipal AuthUser me, @PathVariable String roomId,
                                             @Valid @RequestBody AvailabilityRequest req) {
        roomService.setMyAvailability(me.id(), roomId, req);
        return ResponseEntity.noContent().build();
    }

    @PutMapping("/{roomId}/confirmed-date")
    public ResponseEntity<Void> confirm(@AuthenticationPrincipal AuthUser me, @PathVariable String roomId,
                                        @Valid @RequestBody ConfirmDateRequest req) {
        roomService.confirmDate(me.id(), roomId, req.date());
        return ResponseEntity.noContent().build();
    }

    @PatchMapping("/{roomId}/members/me")
    public MemberResponse updateMe(@AuthenticationPrincipal AuthUser me, @PathVariable String roomId,
                                   @Valid @RequestBody UpdateMemberRequest req) {
        return roomService.updateMyMember(me.id(), roomId, req);
    }

    /** 내가 송금 받을 정보 (계좌 / 카카오페이 송금코드 링크) — 같은 방 멤버에게만 보인다 */
    @PutMapping("/{roomId}/members/me/payout")
    public MemberResponse updateMyPayout(@AuthenticationPrincipal AuthUser me, @PathVariable String roomId,
                                         @Valid @RequestBody PayoutRequest req) {
        return roomService.updateMyPayout(me.id(), roomId, req);
    }

    @PostMapping("/{roomId}/comments")
    public CommentResponse comment(@AuthenticationPrincipal AuthUser me, @PathVariable String roomId,
                                   @Valid @RequestBody CommentRequest req) {
        return roomService.addComment(me.id(), roomId, req);
    }

    @PostMapping("/{roomId}/events")
    public EventResponse addEvent(@AuthenticationPrincipal AuthUser me, @PathVariable String roomId,
                                  @Valid @RequestBody EventRequest req) {
        return roomService.addEvent(me.id(), roomId, req);
    }

    @DeleteMapping("/{roomId}/events/{eventId}")
    public ResponseEntity<Void> removeEvent(@AuthenticationPrincipal AuthUser me, @PathVariable String roomId,
                                            @PathVariable String eventId) {
        roomService.removeEvent(me.id(), roomId, eventId);
        return ResponseEntity.noContent().build();
    }
}
