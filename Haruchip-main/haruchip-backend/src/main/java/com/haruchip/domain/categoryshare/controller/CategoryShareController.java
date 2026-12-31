package com.haruchip.domain.categoryshare.controller;

import com.haruchip.domain.categoryshare.dto.CategoryShareDtos.CreateRequest;
import com.haruchip.domain.categoryshare.dto.CategoryShareDtos.Response;
import com.haruchip.domain.categoryshare.service.CategoryShareService;
import com.haruchip.global.security.AuthUser;
import jakarta.validation.Valid;
import lombok.RequiredArgsConstructor;
import org.springframework.http.ResponseEntity;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.web.bind.annotation.DeleteMapping;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.bind.annotation.RestController;

import java.util.List;

/**
 * 카테고리 연동 요청 (커플·여행·군대·결혼준비).
 * <pre>
 * GET    /api/category-share-requests              대기 중 요청 + 내가 보낸 미확인 ACCEPTED 요청 (?includeAccepted=false 면 대기 중만)
 * POST   /api/category-share-requests/{id}/ack     요청자가 수락 결과 확인 (이후 목록에서 제외)
 * POST   /api/category-share-requests              요청 보내기 (친구에게만)
 * DELETE /api/category-share-requests/{id}         보낸 요청 취소
 * POST   /api/category-share-requests/{id}/accept  받은 요청 수락
 * POST   /api/category-share-requests/{id}/reject  받은 요청 거절
 * </pre>
 */
@RestController
@RequestMapping("/api/category-share-requests")
@RequiredArgsConstructor
public class CategoryShareController {

    private final CategoryShareService service;

    @GetMapping
    public List<Response> list(@AuthenticationPrincipal AuthUser me,
                               @RequestParam(defaultValue = "true") boolean includeAccepted) {
        return service.list(me.id(), includeAccepted);
    }

    /** 요청자가 수락 결과를 반영한 뒤 호출 — 이후 목록에서 ACCEPTED 요청이 사라진다 */
    @PostMapping("/{requestId}/ack")
    public ResponseEntity<Void> ack(@AuthenticationPrincipal AuthUser me, @PathVariable String requestId) {
        service.ack(me.id(), requestId);
        return ResponseEntity.noContent().build();
    }

    @PostMapping
    public Response create(@AuthenticationPrincipal AuthUser me, @Valid @RequestBody CreateRequest body) {
        return service.create(me.id(), body);
    }

    @DeleteMapping("/{requestId}")
    public ResponseEntity<Void> cancel(@AuthenticationPrincipal AuthUser me, @PathVariable String requestId) {
        service.cancel(me.id(), requestId);
        return ResponseEntity.noContent().build();
    }

    @PostMapping("/{requestId}/accept")
    public Response accept(@AuthenticationPrincipal AuthUser me, @PathVariable String requestId) {
        return service.accept(me.id(), requestId);
    }

    @PostMapping("/{requestId}/reject")
    public ResponseEntity<Void> reject(@AuthenticationPrincipal AuthUser me, @PathVariable String requestId) {
        service.reject(me.id(), requestId);
        return ResponseEntity.noContent().build();
    }
}
