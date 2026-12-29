package com.haruchip.domain.push.controller;

import com.haruchip.domain.push.dto.DeviceTokenBody;
import com.haruchip.domain.push.entity.DeviceToken;
import com.haruchip.domain.push.repository.DeviceTokenRepository;
import com.haruchip.global.security.AuthUser;
import jakarta.validation.Valid;
import lombok.RequiredArgsConstructor;
import org.springframework.http.ResponseEntity;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.web.bind.annotation.DeleteMapping;
import org.springframework.web.bind.annotation.PutMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RestController;

/**
 * <pre>
 * PUT    /api/devices  {"token":"..."}  이 기기로 알림 받기 (로그인할 때)
 * DELETE /api/devices  {"token":"..."}  그만 받기 (로그아웃할 때)
 * </pre>
 */
@RestController
@RequestMapping("/api/devices")
@RequiredArgsConstructor
public class DeviceController {

    private final DeviceTokenRepository repository;

    @PutMapping
    @Transactional
    public ResponseEntity<Void> register(@AuthenticationPrincipal AuthUser me, @Valid @RequestBody DeviceTokenBody body) {
        repository.findByToken(body.token()).ifPresentOrElse(
                t -> t.assignTo(me.id()),
                () -> repository.save(new DeviceToken(me.id(), body.token())));
        return ResponseEntity.noContent().build();
    }

    @DeleteMapping
    public ResponseEntity<Void> unregister(@AuthenticationPrincipal AuthUser me, @Valid @RequestBody DeviceTokenBody body) {
        repository.deleteByUserIdAndToken(me.id(), body.token());
        return ResponseEntity.noContent().build();
    }
}
