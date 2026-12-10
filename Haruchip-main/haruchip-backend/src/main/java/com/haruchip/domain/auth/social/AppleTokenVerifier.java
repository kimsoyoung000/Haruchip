package com.haruchip.domain.auth.social;

import com.haruchip.domain.auth.dto.SocialLoginRequest;
import com.haruchip.domain.user.entity.AuthProvider;
import com.haruchip.global.config.OAuthProperties;
import com.haruchip.global.error.BusinessException;
import com.haruchip.global.error.ErrorCode;
import lombok.RequiredArgsConstructor;
import org.springframework.security.oauth2.jwt.Jwt;
import org.springframework.stereotype.Component;

import java.util.List;
import java.util.Set;

/** Apple ID token의 서명/issuer/audience/만료/nonce 검증 + 일회용 코드 교환. */
@Component
@RequiredArgsConstructor
public class AppleTokenVerifier extends OidcIdTokenVerifier {
    private final OAuthProperties properties;
    private final AppleOAuthClient apple;

    @Override public AuthProvider provider() { return AuthProvider.APPLE; }
    @Override protected String jwkSetUri() { return "https://appleid.apple.com/auth/keys"; }
    @Override protected Set<String> allowedIssuers() { return Set.of("https://appleid.apple.com"); }
    @Override protected List<String> allowedAudiences() {
        String id = properties.apple().clientId();
        return id == null || id.isBlank() ? List.of() : List.of(id);
    }

    @Override
    public SocialUserInfo verify(SocialLoginRequest request) {
        if (!apple.configured()) throw new BusinessException(ErrorCode.SOCIAL_PROVIDER_NOT_CONFIGURED);
        if (request.authorizationCode() == null || request.authorizationCode().isBlank()
                || request.nonce() == null || !request.nonce().matches("[a-f0-9]{64}")) {
            throw new BusinessException(ErrorCode.INVALID_INPUT, "Apple 인증 코드와 nonce가 필요합니다.");
        }
        Jwt id = decode(request.idToken());
        if (!request.nonce().equals(id.getClaimAsString("nonce"))
                || id.getSubject() == null || id.getSubject().isBlank()) {
            throw new BusinessException(ErrorCode.SOCIAL_TOKEN_INVALID);
        }
        AppleOAuthClient.TokenResponse response = apple.exchange(request.authorizationCode());
        Jwt exchanged = decode(response.idToken());
        if (!id.getSubject().equals(exchanged.getSubject())) {
            throw new BusinessException(ErrorCode.SOCIAL_TOKEN_INVALID);
        }
        String email = "true".equals(String.valueOf(id.getClaims().get("email_verified")))
                ? id.getClaimAsString("email") : null;
        return new SocialUserInfo(provider(), id.getSubject(), email, null, null,
                apple.encrypt(response.refreshToken()));
    }
}
