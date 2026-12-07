package com.haruchip.domain.user.service;

import com.haruchip.domain.auth.entity.LoginEventType;
import com.haruchip.domain.auth.service.LoginHistoryService;
import com.haruchip.domain.auth.service.RefreshTokenService;
import com.haruchip.domain.file.service.FileUrlResolver;
import com.haruchip.domain.user.dto.AppUserResponse;
import com.haruchip.domain.user.dto.ConsentRequest;
import com.haruchip.domain.user.dto.PublicUserResponse;
import com.haruchip.domain.user.dto.UpdateProfileRequest;
import com.haruchip.domain.user.entity.User;
import com.haruchip.domain.user.repository.UserRepository;
import com.haruchip.global.error.BusinessException;
import com.haruchip.global.error.ErrorCode;
import lombok.RequiredArgsConstructor;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

import java.time.Clock;
import java.time.LocalDateTime;
import com.haruchip.domain.auth.entity.LoginHistory;
import java.util.List;
import java.util.Optional;

@Service
@RequiredArgsConstructor
@Transactional(readOnly = true)
public class UserService {

    private final UserRepository userRepository;
    private final NicknamePolicy nicknamePolicy;
    private final RefreshTokenService refreshTokenService;
    private final LoginHistoryService loginHistory;
    private final FileUrlResolver fileUrlResolver;
    private final AccountCleanupService accountCleanup;
    private final com.haruchip.global.security.ActiveUserChecker activeUserChecker;
    private final Clock clock;
    private final com.haruchip.domain.friend.repository.FriendRelationshipRepository friends;

    public User getActiveUser(Long userId) {
        User user = userRepository.findById(userId)
                .orElseThrow(() -> new BusinessException(ErrorCode.USER_NOT_FOUND));
        if (user.isDeleted()) throw new BusinessException(ErrorCode.WITHDRAWN_USER);
        return user;
    }

    public AppUserResponse getMe(Long userId) {
        return AppUserResponse.from(getActiveUser(userId));
    }

    @Transactional
    public AppUserResponse updateProfile(Long userId, UpdateProfileRequest req) {
        User user = getActiveUser(userId);
        if (req.nickname() != null || req.tag() != null) {
            String nickname = req.nickname() != null ? nicknamePolicy.validateStrict(req.nickname()) : user.getNickname();
            if (req.nickname() != null) nicknamePolicy.assertAllowed(nickname);
            if (req.tag() != null) {
                // 사용자가 태그를 직접 고른 경우: 충돌하면 거절 (클라이언트가 다른 태그로 재시도)
                String tag = req.tag().toUpperCase();
                if (!(nickname.equals(user.getNickname()) && tag.equals(user.getTag()))
                        && userRepository.existsByNicknameAndTag(nickname, tag)) {
                    throw new BusinessException(ErrorCode.HANDLE_TAKEN);
                }
                user.changeNickname(nickname, tag);
            } else if (!nickname.equals(user.getNickname())) {
                // 닉네임만 바뀌면 가능하면 기존 태그 유지 → 충돌 시 재발급
                String tag = userRepository.existsByNicknameAndTag(nickname, user.getTag())
                        ? nicknamePolicy.issueTag(nickname) : user.getTag();
                user.changeNickname(nickname, tag);
            }
        }
        if (req.profileImageUrl() != null) {
            if (req.profileImageUrl().isBlank()) {
                user.changeProfileImage(null);
            } else if (!req.profileImageUrl().equals(user.getProfileImageUrl())) {
                // 본인이 하루칩에 올린 사진만 허용 (외부 URL 은 보는 사람 IP 추적에 악용 가능 — 보안 리뷰 M-3)
                String canonical = fileUrlResolver.canonicalOwnedUrl(userId, req.profileImageUrl())
                        .orElseThrow(() -> new BusinessException(ErrorCode.INVALID_PROFILE_IMAGE));
                user.changeProfileImage(canonical);
            }
        }
        if (req.avatarIcon() != null) user.changeAvatarIcon(req.avatarIcon());
        return AppUserResponse.from(user);
    }

    @Transactional
    public AppUserResponse updateConsent(Long userId, ConsentRequest req) {
        if (!req.serviceTermsAgreed() || !req.privacyPolicyAgreed()) {
            throw new BusinessException(ErrorCode.REQUIRED_CONSENT_MISSING);
        }
        User user = getActiveUser(userId);
        user.agreeTerms(true, true, req.marketingAgreed(), now());
        return AppUserResponse.from(user);
    }

    /** 회원 탈퇴 — 계정 Soft Delete + 모든 기기의 Refresh 토큰 폐기. */
    @Transactional
    public void withdraw(Long userId) {
        User user = getActiveUser(userId);
        accountCleanup.detachFromSharedSpaces(userId, now());
        user.withdraw(now());
        refreshTokenService.revokeAll(userId);
        activeUserChecker.evict(userId);   // 남은 access 토큰도 즉시 거부되도록
        loginHistory.success(userId, LoginEventType.WITHDRAW, user.getProvider(), false);
    }

    /** '닉네임#태그' 사용 가능 여부 (본인이 쓰는 핸들이면 사용 가능) */
    public boolean isHandleAvailable(Long myId, String nickname, String tag) {
        if (nickname == null || tag == null) return false;
        return userRepository.findByNicknameAndTagAndDeletedFalse(nickname.strip(), tag.strip().toUpperCase())
                .map(u -> u.getId().equals(myId))
                .orElse(true);
    }

    /** 친구 검색. "닉네임#태그" 면 정확 일치, 아니면 닉네임 접두사 검색. 본인은 제외. */
    public List<PublicUserResponse> search(Long myId, String query) {
        if (query == null || query.isBlank()) return List.of();
        String q = query.strip();
        // 1글자 접두사로 전체 회원을 훑는 것을 막는다 (보안 리뷰 M-2, 클라이언트와 같은 2글자 기준)
        if (q.replace("#", "").length() < 2) return List.of();
        int hash = q.lastIndexOf('#');
        if (hash > 0 && hash == q.length() - 5) {
            Optional<User> found = userRepository.findByNicknameAndTagAndDeletedFalse(
                    q.substring(0, hash), q.substring(hash + 1).toUpperCase());
            return found.filter(u -> !u.getId().equals(myId)).map(u -> publicProfile(myId, u)).stream().toList();
        }
        return userRepository.findTop20ByNicknameStartingWithAndDeletedFalseOrderByNicknameAsc(q).stream()
                .filter(u -> !u.getId().equals(myId))
                .map(u -> publicProfile(myId, u))
                .toList();
    }

    private PublicUserResponse publicProfile(Long viewer, User user) {
        boolean allowed = friends.findByOwnerIdAndTargetId(viewer, user.getId())
                .map(r -> r.getStatus() == com.haruchip.domain.friend.entity.FriendStatus.ACCEPTED).orElse(false)
                && friends.findByOwnerIdAndTargetId(user.getId(), viewer)
                .map(r -> r.getStatus() == com.haruchip.domain.friend.entity.FriendStatus.ACCEPTED).orElse(false);
        return PublicUserResponse.from(user, allowed);
    }

    /** 내 최근 로그인 기록 20건 (설정 > 보안에서 "내 로그인 기록" 표시용) */
    public List<LoginHistory> loginHistory(Long userId) {
        getActiveUser(userId);
        return loginHistory.recent(userId);
    }

    private LocalDateTime now() {
        return LocalDateTime.now(clock);
    }
}
