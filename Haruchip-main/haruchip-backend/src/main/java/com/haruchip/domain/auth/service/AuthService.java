package com.haruchip.domain.auth.service;

import com.haruchip.domain.auth.dto.AuthResponse;
import com.haruchip.domain.auth.dto.LoginRequest;
import com.haruchip.domain.auth.dto.SignupRequest;
import com.haruchip.domain.auth.dto.SocialLoginRequest;
import com.haruchip.domain.auth.entity.LoginEventType;
import com.haruchip.domain.auth.social.SocialUserInfo;
import com.haruchip.domain.auth.social.SocialVerifierRegistry;
import com.haruchip.domain.user.dto.AppUserResponse;
import com.haruchip.domain.user.entity.AuthProvider;
import com.haruchip.domain.user.entity.User;
import com.haruchip.domain.user.repository.UserRepository;
import com.haruchip.domain.user.service.NicknamePolicy;
import com.haruchip.global.config.RateLimitProperties;
import com.haruchip.global.error.BusinessException;
import com.haruchip.global.ratelimit.RateLimiter;
import com.haruchip.global.error.ErrorCode;
import com.haruchip.global.security.JwtTokenProvider;
import lombok.RequiredArgsConstructor;
import org.springframework.security.crypto.password.PasswordEncoder;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

import java.time.Clock;
import java.time.Duration;
import java.time.LocalDateTime;
import java.util.Locale;

/**
 * 회원가입/로그인/토큰 갱신/로그아웃.
 * Firebase Auth 가 하던 역할(계정 저장·소셜 토큰 검증·세션 유지)을 하루칩 서버가 직접 맡는다.
 */
@Service
@RequiredArgsConstructor
public class AuthService {

    private final UserRepository userRepository;
    private final PasswordEncoder passwordEncoder;
    private final NicknamePolicy nicknamePolicy;
    private final JwtTokenProvider jwtTokenProvider;
    private final RefreshTokenService refreshTokenService;
    private final SocialVerifierRegistry socialVerifiers;
    private final LoginHistoryService loginHistory;
    private final RateLimiter rateLimiter;
    private final RateLimitProperties rateLimitProperties;

    /** 계정 잠금 기간 — 이 기간 안에 실패가 loginFailuresPerEmail 번 쌓이면 로그인 거부 (보안 리뷰 H-2) */
    static final Duration LOCK_WINDOW = Duration.ofMinutes(15);
    private final Clock clock;

    /** 존재하지 않는 이메일로 로그인해도 비밀번호 비교 시간을 같게 만들어 계정 존재 여부 추측을 막는다. */
    private volatile String dummyHash;

    public boolean isEmailAvailable(String email) {
        return !userRepository.existsByProviderAndProviderId(AuthProvider.LOCAL, normalizeEmail(email));
    }

    @Transactional
    public AuthResponse signup(SignupRequest req) {
        String email = normalizeEmail(req.email());
        if (userRepository.existsByProviderAndProviderId(AuthProvider.LOCAL, email)) {
            loginHistory.failure(null, LoginEventType.SIGNUP, AuthProvider.LOCAL, ErrorCode.EMAIL_ALREADY_EXISTS, email);
            throw new BusinessException(ErrorCode.EMAIL_ALREADY_EXISTS);
        }
        String nickname = nicknamePolicy.validateStrict(req.nickname());
        nicknamePolicy.assertAllowed(nickname);
        User user = User.builder()
                .email(email)
                .passwordHash(passwordEncoder.encode(req.password()))
                .provider(AuthProvider.LOCAL)
                .providerId(email)
                .nickname(nickname)
                .tag(nicknamePolicy.issueTag(nickname))
                .build();
        LocalDateTime now = now();
        user.agreeTerms(req.serviceTermsAgreed(), req.privacyPolicyAgreed(), req.marketingAgreed(), now);
        user.confirmNickname(); // 이메일 가입은 닉네임을 직접 입력한다
        user.recordLogin(now);
        userRepository.save(user);
        loginHistory.success(user.getId(), LoginEventType.SIGNUP, AuthProvider.LOCAL, true);
        return issueTokens(user, true);
    }

    @Transactional
    public AuthResponse login(LoginRequest req) {
        String email = normalizeEmail(req.email());
        String lockKey = "loginfail:" + email;
        if (rateLimitProperties.enabled()
                && rateLimiter.isOver(lockKey, rateLimitProperties.loginFailuresPerEmail(), LOCK_WINDOW)) {
            loginHistory.failure(null, LoginEventType.LOGIN, AuthProvider.LOCAL, ErrorCode.LOGIN_LOCKED, email);
            throw new BusinessException(ErrorCode.LOGIN_LOCKED);
        }
        User user = userRepository.findByProviderAndProviderId(AuthProvider.LOCAL, email).orElse(null);
        if (user == null || user.getPasswordHash() == null) {
            rateLimiter.record(lockKey);
            passwordEncoder.matches(req.password(), dummyHash());
            loginHistory.failure(null, LoginEventType.LOGIN, AuthProvider.LOCAL, ErrorCode.INVALID_CREDENTIALS, email);
            throw new BusinessException(ErrorCode.INVALID_CREDENTIALS);
        }
        if (!passwordEncoder.matches(req.password(), user.getPasswordHash())) {
            rateLimiter.record(lockKey);
            loginHistory.failure(user.getId(), LoginEventType.LOGIN, AuthProvider.LOCAL, ErrorCode.INVALID_CREDENTIALS, email);
            throw new BusinessException(ErrorCode.INVALID_CREDENTIALS);
        }
        rateLimiter.reset(lockKey);
        user.recordLogin(now());
        loginHistory.success(user.getId(), LoginEventType.LOGIN, AuthProvider.LOCAL, false);
        return issueTokens(user, false);
    }

    /** 소셜 로그인 = 최초면 자동 가입, 이미 있으면 로그인. */
    @Transactional
    public AuthResponse socialLogin(String providerPath, SocialLoginRequest req) {
        AuthProvider provider = AuthProvider.fromSocialPath(providerPath);
        SocialUserInfo info;
        try {
            info = socialVerifiers.get(provider).verify(req);
            if (info.providerId() == null || info.providerId().isBlank()) {
                throw new BusinessException(ErrorCode.SOCIAL_TOKEN_INVALID);
            }
        } catch (BusinessException e) {
            loginHistory.failure(null, LoginEventType.SOCIAL_LOGIN, provider, e.getErrorCode(), null);
            throw e;
        }

        User existing = userRepository.findByProviderAndProviderId(provider, info.providerId()).orElse(null);
        if (existing != null) {
            if (provider == AuthProvider.APPLE) existing.storeAppleRefreshCiphertext(info.appleEncryptedRefreshToken());
            // 첫 가입 때 이메일 동의가 없었다면, 이후 동의하고 재로그인할 때 이메일을 채운다
            existing.fillEmailIfMissing(info.email());
            existing.recordLogin(now());
            loginHistory.success(existing.getId(), LoginEventType.SOCIAL_LOGIN, provider, false);
            return issueTokens(existing, false);
        }

        // 신규 가입은 약관 동의가 있어야만 계정을 만든다 (보안 리뷰 M-7 — 동의 증빙 없는 계정 방지)
        if (!req.hasRequiredConsent()) {
            loginHistory.failure(null, LoginEventType.SOCIAL_LOGIN, provider, ErrorCode.REQUIRED_CONSENT_MISSING, info.email());
            throw new BusinessException(ErrorCode.REQUIRED_CONSENT_MISSING);
        }
        boolean appNickname = req.nickname() != null && !req.nickname().isBlank();
        String nickname = nicknamePolicy.normalizeAllowed(appNickname ? req.nickname() : info.name());
        User user = User.builder()
                .email(info.email())
                .provider(provider)
                .providerId(info.providerId())
                .nickname(nickname)
                .tag(nicknamePolicy.issueTag(nickname))
                .profileImageUrl(info.profileImageUrl())
                .build();
        user.agreeTerms(true, true, Boolean.TRUE.equals(req.marketingAgreed()), now());
        // 앱이 랜덤 닉네임을 정해 보냈으면 닉네임 설정 화면 없이 확정 (금칙어 등으로 기본값이 되면 미확정 유지)
        if (appNickname && !User.DEFAULT_NICKNAME.equals(nickname)) user.confirmNickname();
        if (provider == AuthProvider.APPLE) user.storeAppleRefreshCiphertext(info.appleEncryptedRefreshToken());
        user.recordLogin(now());
        userRepository.save(user);
        loginHistory.success(user.getId(), LoginEventType.SOCIAL_LOGIN, provider, true);
        return issueTokens(user, true);
    }

    /** Access 토큰 재발급 + Refresh 토큰 교체 */
    @Transactional
    public AuthResponse refresh(String refreshToken) {
        User user;
        try {
            user = refreshTokenService.consume(refreshToken);
        } catch (BusinessException e) {
            loginHistory.failure(null, LoginEventType.REFRESH, null, e.getErrorCode(), null);
            throw e;
        }
        loginHistory.success(user.getId(), LoginEventType.REFRESH, user.getProvider(), false);
        return issueTokens(user, false);
    }

    @Transactional
    public void logout(String refreshToken) {
        Long userId = refreshTokenService.revoke(refreshToken);
        if (userId != null) {
            // 이 사용자의 기존 access 토큰을 즉시 무효화 (다른 기기는 refresh 로 새 토큰을 받아 계속 쓴다)
            userRepository.findById(userId).ifPresent(User::bumpTokenVersion);
            loginHistory.success(userId, LoginEventType.LOGOUT, null, false);
        }
    }

    private AuthResponse issueTokens(User user, boolean isNewUser) {
        String access = jwtTokenProvider.createAccessToken(user.getId(), user.getRole().name());
        String refresh = refreshTokenService.issue(user);
        return new AuthResponse(access, refresh, "Bearer", jwtTokenProvider.accessTokenTtlSeconds(),
                isNewUser, AppUserResponse.from(user));
    }

    private String dummyHash() {
        if (dummyHash == null) dummyHash = passwordEncoder.encode("haruchip-dummy-password");
        return dummyHash;
    }

    private static String normalizeEmail(String email) {
        return email == null ? "" : email.strip().toLowerCase(Locale.ROOT);
    }

    private LocalDateTime now() {
        return LocalDateTime.now(clock);
    }
}
