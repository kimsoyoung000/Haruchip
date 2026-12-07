package com.haruchip.auth;

import com.haruchip.domain.auth.dto.SocialLoginRequest;
import com.haruchip.domain.auth.social.GoogleTokenVerifier;
import com.haruchip.domain.auth.social.SocialUserInfo;
import com.haruchip.global.config.OAuthProperties;
import com.haruchip.global.error.BusinessException;
import com.haruchip.global.error.ErrorCode;
import com.nimbusds.jose.JWSAlgorithm;
import com.nimbusds.jose.JWSHeader;
import com.nimbusds.jose.crypto.RSASSASigner;
import com.nimbusds.jwt.JWTClaimsSet;
import com.nimbusds.jwt.SignedJWT;
import org.junit.jupiter.api.BeforeAll;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.security.oauth2.jwt.JwtDecoder;
import org.springframework.security.oauth2.jwt.NimbusJwtDecoder;

import java.security.KeyPair;
import java.security.KeyPairGenerator;
import java.security.interfaces.RSAPublicKey;
import java.time.Instant;
import java.util.Date;
import java.util.List;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;

/**
 * 실제 RSA 서명 토큰으로 구글 idToken 검증 로직(iss/aud/exp/서명)을 확인한다.
 * JWKS 원격 조회만 로컬 공개키로 바꿔치기한다.
 */
class OidcVerifierTest {

    static KeyPair keys;
    static KeyPair attackerKeys;

    final OAuthProperties props = new OAuthProperties(
            new OAuthProperties.Google(List.of("google-client"), null),
            null, null);

    @BeforeAll
    static void genKeys() throws Exception {
        KeyPairGenerator g = KeyPairGenerator.getInstance("RSA");
        g.initialize(2048);
        keys = g.generateKeyPair();
        attackerKeys = g.generateKeyPair();
    }

    private JwtDecoder localDecoder() {
        return NimbusJwtDecoder.withPublicKey((RSAPublicKey) keys.getPublic()).build();
    }

    private static String sign(KeyPair kp, JWTClaimsSet claims) throws Exception {
        SignedJWT jwt = new SignedJWT(new JWSHeader.Builder(JWSAlgorithm.RS256).keyID("k1").build(), claims);
        jwt.sign(new RSASSASigner(kp.getPrivate()));
        return jwt.serialize();
    }

    private static JWTClaimsSet.Builder base(String iss, String aud) {
        Instant now = Instant.now();
        return new JWTClaimsSet.Builder().issuer(iss).audience(aud).subject("user-sub-1")
                .issueTime(Date.from(now)).expirationTime(Date.from(now.plusSeconds(600)));
    }

    private GoogleTokenVerifier google() {
        return new GoogleTokenVerifier(props) {
            @Override
            protected JwtDecoder buildDecoder() {
                return localDecoder();
            }
        };
    }

    private static void assertCode(Runnable r, ErrorCode code) {
        assertThatThrownBy(r::run).isInstanceOf(BusinessException.class)
                .extracting(e -> ((BusinessException) e).getErrorCode()).isEqualTo(code);
    }

    @Test
    @DisplayName("Google: 다른 앱(aud) 토큰 / 잘못된 발급자 / 위조 서명 / 만료 토큰 거부")
    void googleRejectsBadTokens() throws Exception {
        String otherAud = sign(keys, base("https://accounts.google.com", "other-client").build());
        String badIss = sign(keys, base("https://evil.com", "google-client").build());
        String forged = sign(attackerKeys, base("https://accounts.google.com", "google-client").build());
        Instant past = Instant.now().minusSeconds(3600);
        String expired = sign(keys, base("https://accounts.google.com", "google-client")
                .issueTime(Date.from(past.minusSeconds(600))).expirationTime(Date.from(past)).build());
        for (String t : List.of(otherAud, badIss, forged, expired)) {
            assertCode(() -> google().verify(new SocialLoginRequest(t, null, null)), ErrorCode.SOCIAL_TOKEN_INVALID);
        }
    }

    @Test
    @DisplayName("Google: 정상 토큰 통과, 미인증 이메일은 저장하지 않음")
    void googleClaims() throws Exception {
        String verified = sign(keys, base("https://accounts.google.com", "google-client")
                .claim("email", "s@gmail.com").claim("email_verified", true).claim("name", "소영").build());
        String unverified = sign(keys, base("accounts.google.com", "google-client")
                .claim("email", "fake@gmail.com").claim("email_verified", false).build());

        SocialUserInfo a = google().verify(new SocialLoginRequest(verified, null, null));
        SocialUserInfo b = google().verify(new SocialLoginRequest(unverified, null, null));
        assertThat(a.email()).isEqualTo("s@gmail.com");
        assertThat(a.name()).isEqualTo("소영");
        assertThat(b.email()).isNull();
    }

    @Test
    @DisplayName("클라이언트 ID 미설정이면 조용히 통과시키지 않고 A008")
    void notConfigured() {
        OAuthProperties empty = new OAuthProperties(null, null, null);
        assertCode(() -> new GoogleTokenVerifier(empty).verify(new SocialLoginRequest("t", null, null)),
                ErrorCode.SOCIAL_PROVIDER_NOT_CONFIGURED);
    }
}
