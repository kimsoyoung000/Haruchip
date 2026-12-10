package com.haruchip.domain.auth.social;

import com.haruchip.domain.auth.dto.SocialLoginRequest;
import com.haruchip.domain.user.entity.AuthProvider;
import com.haruchip.global.config.OAuthProperties;
import lombok.RequiredArgsConstructor;
import org.springframework.security.oauth2.jwt.Jwt;
import org.springframework.stereotype.Component;

import java.util.List;
import java.util.Set;

/** Google Sign-In idToken 검증. (Flutter GoogleAuthService 의 idToken 을 그대로 받는다) */
@Component
@RequiredArgsConstructor
public class GoogleTokenVerifier extends OidcIdTokenVerifier {

    private final OAuthProperties props;

    @Override
    public AuthProvider provider() {
        return AuthProvider.GOOGLE;
    }

    @Override
    protected String jwkSetUri() {
        return props.google().jwkSetUri();
    }

    @Override
    protected Set<String> allowedIssuers() {
        return Set.of("accounts.google.com", "https://accounts.google.com");
    }

    @Override
    protected List<String> allowedAudiences() {
        return props.google().clientIds();
    }

    @Override
    public SocialUserInfo verify(SocialLoginRequest request) {
        Jwt jwt = decode(request.idToken());
        // 미인증 이메일은 저장하지 않는다 (타인 이메일 사칭 방지)
        String email = Boolean.TRUE.equals(jwt.getClaimAsBoolean("email_verified")) ? jwt.getClaimAsString("email") : null;
        return new SocialUserInfo(AuthProvider.GOOGLE, jwt.getSubject(), email,
                jwt.getClaimAsString("name"), jwt.getClaimAsString("picture"));
    }
}
