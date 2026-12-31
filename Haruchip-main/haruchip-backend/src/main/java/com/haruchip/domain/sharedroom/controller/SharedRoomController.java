package com.haruchip.domain.sharedroom.controller;

import com.haruchip.domain.sharedroom.dto.SharedRoomDtos;
import com.haruchip.domain.sharedroom.dto.SharedRoomDtos.JoinRequest;
import com.haruchip.domain.sharedroom.dto.SharedRoomDtos.PayloadRequest;
import com.haruchip.domain.sharedroom.dto.SharedRoomDtos.SharedRoomResponse;
import com.haruchip.domain.sharedroom.service.SharedRoomService;
import com.haruchip.global.security.AuthUser;
import jakarta.validation.Valid;
import jakarta.validation.constraints.Pattern;
import lombok.RequiredArgsConstructor;
import org.springframework.http.ResponseEntity;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.validation.annotation.Validated;
import org.springframework.web.bind.annotation.DeleteMapping;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.PutMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RestController;

/**
 * <pre>
 * POST   /api/shared-rooms/{code}/join     {"type":"MILITARY"} 또는 {"type":"CATEGORY_PARTNER","partnerUserId":"12"}
 * GET    /api/shared-rooms/{code}          payload 조회 (클라이언트가 주기적으로 폴링)
 * PUT    /api/shared-rooms/{code}/payload  {"payload":{...},"merge":true}
 * DELETE /api/shared-rooms/{code}/members/me  연결 해제
 * DELETE /api/shared-rooms/{code}/members/{userId}  멤버 내보내기 (방을 만든 사람만)
 * </pre>
 */
@Validated
@RestController
@RequestMapping("/api/shared-rooms")
@RequiredArgsConstructor
public class SharedRoomController {

    private final com.haruchip.domain.user.service.PublicUserIds publicIds;
    private final SharedRoomService service;

    /** 서버가 만든 고엔트로피 군대 공유 코드 (앱이 직접 짧은 코드를 만들지 않도록) */
    @org.springframework.web.bind.annotation.PostMapping("/military-code")
    public java.util.Map<String, String> issueMilitaryCode(@AuthenticationPrincipal AuthUser me) {
        return java.util.Map.of("code", service.issueMilitaryCode(me.id()));
    }

    @PostMapping("/{code}/join")
    public SharedRoomResponse join(@AuthenticationPrincipal AuthUser me,
                                   @PathVariable @Pattern(regexp = SharedRoomDtos.CODE_PATTERN) String code,
                                   @Valid @RequestBody JoinRequest req) {
        return service.join(me.id(), code, req);
    }

    @GetMapping("/{code}")
    public SharedRoomResponse get(@AuthenticationPrincipal AuthUser me,
                                  @PathVariable @Pattern(regexp = SharedRoomDtos.CODE_PATTERN) String code) {
        return service.get(me.id(), code);
    }

    @PutMapping("/{code}/payload")
    public SharedRoomResponse update(@AuthenticationPrincipal AuthUser me,
                                     @PathVariable @Pattern(regexp = SharedRoomDtos.CODE_PATTERN) String code,
                                     @Valid @RequestBody PayloadRequest req) {
        return service.updatePayload(me.id(), code, req);
    }

    @DeleteMapping("/{code}/members/{userId}")
    public ResponseEntity<Void> kick(@AuthenticationPrincipal AuthUser me,
                                     @PathVariable @Pattern(regexp = SharedRoomDtos.CODE_PATTERN) String code,
                                     @PathVariable String userId) {
        service.kick(me.id(), code, publicIds.internal(userId));
        return ResponseEntity.noContent().build();
    }

    @DeleteMapping("/{code}/members/me")
    public ResponseEntity<Void> leave(@AuthenticationPrincipal AuthUser me,
                                      @PathVariable @Pattern(regexp = SharedRoomDtos.CODE_PATTERN) String code) {
        service.leave(me.id(), code);
        return ResponseEntity.noContent().build();
    }
}
