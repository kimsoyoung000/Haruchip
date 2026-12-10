package com.haruchip.domain.schedule.controller;

import com.haruchip.domain.schedule.service.ScheduleService;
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
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.bind.annotation.RestController;

import java.util.List;
import java.util.Map;

/**
 * 일정/D-Day (앱 PlanItem). GET 에 ?from=&to= (ISO 시각) 를 주면 그 기간과 겹치는 것만 항목별 동기화 — 항상 "내 것"만 (URL 에 uid 를 받지 않음, §9-1).
 *
 * <pre>
 * GET    /api/users/me/schedules            → [문서, ...]
 * PUT    /api/users/me/schedules/{id}       {문서}        → 저장(없으면 생성)한 문서
 * PUT    /api/users/me/schedules            [{문서}, ...] → 204 (최대 500개, 기존 덩어리 데이터 이전용)
 * DELETE /api/users/me/schedules/{id}       → 204 (없어도 204)
 * </pre>
 */
@RestController
@RequestMapping("/api/users/me/schedules")
@RequiredArgsConstructor
public class ScheduleController {

    private final ScheduleService service;

    @GetMapping
    public List<Map<String, Object>> list(@AuthenticationPrincipal AuthUser me,
                                          @RequestParam(required = false) String from,
                                          @RequestParam(required = false) String to) {
        return service.list(me.id(), parse("from", from), parse("to", to));
    }

    private static java.time.LocalDateTime parse(String key, String value) {
        return value == null ? null : com.haruchip.global.common.ClientDocs.dateTime(Map.of(key, value), key, true);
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
