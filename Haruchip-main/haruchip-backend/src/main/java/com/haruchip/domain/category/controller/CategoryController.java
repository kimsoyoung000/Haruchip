package com.haruchip.domain.category.controller;

import com.haruchip.domain.category.service.CategoryService;
import com.haruchip.global.security.AuthUser;
import lombok.RequiredArgsConstructor;
import org.springframework.http.ResponseEntity;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.web.bind.annotation.DeleteMapping;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.PutMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RestController;

import java.util.List;
import java.util.Map;

/**
 * 카테고리 (앱 CategoryModel) 항목별 동기화 — 항상 "내 것"만 (URL 에 uid 를 받지 않음, §9-1).
 *
 * <pre>
 * GET    /api/users/me/categories            → [문서, ...]
 * PUT    /api/users/me/categories/{id}       {문서}        → 저장(없으면 생성)한 문서
 * PUT    /api/users/me/categories            [{문서}, ...] → 204 (최대 500개, 기존 덩어리 데이터 이전용)
 * DELETE /api/users/me/categories/{id}       → 204 (없어도 204)
 * </pre>
 */
@RestController
@RequestMapping("/api/users/me/categories")
@RequiredArgsConstructor
public class CategoryController {

    private final CategoryService service;

    @GetMapping
    public List<Map<String, Object>> list(@AuthenticationPrincipal AuthUser me) {
        return service.list(me.id());
    }

    @PutMapping("/{id}")
    public Map<String, Object> upsert(@AuthenticationPrincipal AuthUser me, @PathVariable String id,
                                      @RequestBody Map<String, Object> doc) {
        return service.upsert(me.id(), id, doc);
    }

    @PutMapping
    public ResponseEntity<Void> upsertAll(@AuthenticationPrincipal AuthUser me,
                                          @RequestBody List<Map<String, Object>> docs) {
        service.upsertAll(me.id(), docs);
        return ResponseEntity.noContent().build();
    }

    @DeleteMapping("/{id}")
    public ResponseEntity<Void> delete(@AuthenticationPrincipal AuthUser me, @PathVariable String id) {
        service.delete(me.id(), id);
        return ResponseEntity.noContent().build();
    }
}
