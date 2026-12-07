package com.haruchip.domain.auth.social;

import com.haruchip.global.error.BusinessException;
import com.haruchip.global.error.ErrorCode;
import lombok.extern.slf4j.Slf4j;
import org.springframework.security.oauth2.core.DelegatingOAuth2TokenValidator;
import org.springframework.security.oauth2.core.OAuth2Error;
import org.springframework.security.oauth2.core.OAuth2TokenValidator;
import org.springframework.security.oauth2.core.OAuth2TokenValidatorResult;
import org.springframework.security.oauth2.jwt.Jwt;
import org.springframework.security.oauth2.jwt.JwtDecoder;
import org.springframework.security.oauth2.jwt.JwtException;
import org.springframework.security.oauth2.jwt.JwtTimestampValidator;
import org.springframework.security.oauth2.jwt.NimbusJwtDecoder;

import java.time.Duration;
import java.util.Collection;
import java.util.List;
import java.util.Set;

/**
 * 구글 OIDC idToken 검증 (다른 OIDC 제공자 추가 시 재사용): JWKS 공개키 서명(RS256) + 만료(exp) + 발급자(iss) + 대상(aud).
 * JWKS 는 Nimbus 가 캐시하므로 매 요청마다 원격 호출하지 않는다.
 */
@Slf4j
abstract class OidcIdTokenVerifier implements SocialTokenVerifier {

    private volatile JwtDecoder decoder;

    protected abstract String jwkSetUri();

    protected abstract Set<String> allowedIssuers();

    protected abstract List<String> allowedAudiences();

    /** 테스트에서 가짜 키로 서명한 토큰을 검증할 수 있도록 교체 가능 */
    protected JwtDecoder buildDecoder() {
        return NimbusJwtDecoder.withJwkSetUri(jwkSetUri()).build();
    }

    protected Jwt decode(String idToken) {
        if (allowedAudiences().isEmpty()) {
            throw new BusinessException(ErrorCode.SOCIAL_PROVIDER_NOT_CONFIGURED);
        }
        if (idToken == null || idToken.isBlank()) {
            throw new BusinessException(ErrorCode.INVALID_INPUT, "idToken 이 필요합니다.");
        }
        try {
            return decoder().decode(idToken);
        } catch (JwtException e) {
            log.info("{} idToken verification failed: {}", provider(), e.getMessage());
            throw new BusinessException(ErrorCode.SOCIAL_TOKEN_INVALID);
        }
    }

    private JwtDecoder decoder() {
        JwtDecoder d = decoder;
        if (d == null) {
            synchronized (this) {
                if (decoder == null) {
                    JwtDecoder built = buildDecoder();
                    if (built instanceof NimbusJwtDecoder nimbus) {
                        nimbus.setJwtValidator(validator());
                    }
                    decoder = built;
                }
                d = decoder;
            }
        }
        return d;
    }

    private OAuth2TokenValidator<Jwt> validator() {
        OAuth2TokenValidator<Jwt> issuer = jwt -> {
            String iss = jwt.getClaimAsString("iss");
            return iss != null && allowedIssuers().contains(iss)
                    ? OAuth2TokenValidatorResult.success()
                    : OAuth2TokenValidatorResult.failure(new OAuth2Error("invalid_token", "bad issuer", null));
        };
        OAuth2TokenValidator<Jwt> audience = jwt -> {
            Collection<String> aud = jwt.getAudience();
            return aud != null && aud.stream().anyMatch(allowedAudiences()::contains)
                    ? OAuth2TokenValidatorResult.success()
                    : OAuth2TokenValidatorResult.failure(new OAuth2Error("invalid_token", "bad audience", null));
        };
        return new DelegatingOAuth2TokenValidator<>(new JwtTimestampValidator(Duration.ofSeconds(60)), issuer, audience);
    }
}
