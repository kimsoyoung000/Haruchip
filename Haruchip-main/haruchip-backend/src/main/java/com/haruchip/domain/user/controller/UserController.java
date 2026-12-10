package com.haruchip.domain.user.controller;

import com.haruchip.domain.user.dto.AppUserResponse;
import com.haruchip.domain.user.dto.ConsentRequest;
import com.haruchip.domain.user.dto.LoginHistoryResponse;
import com.haruchip.domain.user.dto.PublicUserResponse;
import com.haruchip.domain.user.dto.UpdateProfileRequest;
import com.haruchip.domain.user.service.UserService;
import com.haruchip.domain.user.service.AccountDeletionService;
import com.haruchip.global.security.AuthUser;
import jakarta.validation.Valid;
import lombok.RequiredArgsConstructor;
import org.springframework.http.ResponseEntity;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.web.bind.annotation.DeleteMapping;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PatchMapping;
import org.springframework.web.bind.annotation.PutMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.bind.annotation.RestController;

import java.util.List;

@RestController
@RequestMapping({"/api/users", "/api/v1/users"})
@RequiredArgsConstructor
public class UserController {

    private final UserService userService;
    private final AccountDeletionService accountDeletion;

    /** 내 정보 (앱 재실행 시 세션 복원용 — FirebaseAuth.currentUser 대체) */
    @GetMapping("/me")
    public AppUserResponse me(@AuthenticationPrincipal AuthUser me) {
        return userService.getMe(me.id());
    }

    @PatchMapping("/me")
    public AppUserResponse updateProfile(@AuthenticationPrincipal AuthUser me,
                                         @Valid @RequestBody UpdateProfileRequest request) {
        return userService.updateProfile(me.id(), request);
    }

    @PutMapping("/me/consent")
    public AppUserResponse updateConsent(@AuthenticationPrincipal AuthUser me,
                                         @RequestBody ConsentRequest request) {
        return userService.updateConsent(me.id(), request);
    }

    /** 회원 탈퇴 — 클라이언트는 확인 다이얼로그를 거친 뒤 호출한다. */
    @DeleteMapping("/me")
    public ResponseEntity<Void> withdraw(@AuthenticationPrincipal AuthUser me) {
        accountDeletion.delete(me.id());
        return ResponseEntity.noContent().build();
    }

    /** 내 최근 로그인 기록 20건 */
    @GetMapping("/me/login-history")
    public List<LoginHistoryResponse> loginHistory(@AuthenticationPrincipal AuthUser me) {
        return userService.loginHistory(me.id()).stream().map(LoginHistoryResponse::from).toList();
    }

    /** '닉네임#태그' 사용 가능 여부: ?nickname=소영&tag=7F2K → {"available": true} */
    @GetMapping("/check-handle")
    public java.util.Map<String, Boolean> checkHandle(@AuthenticationPrincipal AuthUser me,
                                                      @RequestParam String nickname, @RequestParam String tag) {
        return java.util.Map.of("available", userService.isHandleAvailable(me.id(), nickname, tag));
    }

    /** 친구 검색: ?q=소영 (접두사) 또는 ?q=소영%237F2K (정확 일치) */
    @GetMapping("/search")
    public List<PublicUserResponse> search(@AuthenticationPrincipal AuthUser me, @RequestParam("q") String q) {
        return userService.search(me.id(), q);
    }
}
