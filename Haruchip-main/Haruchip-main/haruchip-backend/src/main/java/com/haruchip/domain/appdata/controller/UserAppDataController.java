package com.haruchip.domain.appdata.controller;

import com.haruchip.domain.appdata.dto.AppDataValueRequest;
import com.haruchip.domain.appdata.service.UserAppDataService;
import com.haruchip.global.security.AuthUser;
import jakarta.validation.Valid;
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

import java.util.Map;

/**
 * 계정별 앱 데이터 동기화 — 항상 "내 것"만 (URL 에 uid 를 받지 않아 타인 데이터 접근 자체가 불가능, §9-1).
 *
 * <pre>
 * GET    /api/users/me/app-data         → {"haruchip.categories.v1": "[...]", ...}
 * PUT    /api/users/me/app-data/{key}   {"json": "[...]"} → 204
 * DELETE /api/users/me/app-data/{key}   → 204
 * </pre>
 */
@RestController
@RequestMapping("/api/users/me/app-data")
@RequiredArgsConstructor
public class UserAppDataController {

    private final UserAppDataService service;

    @GetMapping
    public Map<String, String> loadAll(@AuthenticationPrincipal AuthUser me) {
        return service.loadAll(me.id());
    }

    @PutMapping("/{key}")
    public ResponseEntity<Void> save(@AuthenticationPrincipal AuthUser me, @PathVariable String key,
                                     @Valid @RequestBody AppDataValueRequest request) {
        service.save(me.id(), key, request.json());
        return ResponseEntity.noContent().build();
    }

    @DeleteMapping("/{key}")
    public ResponseEntity<Void> remove(@AuthenticationPrincipal AuthUser me, @PathVariable String key) {
        service.remove(me.id(), key);
        return ResponseEntity.noContent().build();
    }
}
