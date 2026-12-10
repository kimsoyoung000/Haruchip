package com.haruchip.domain.auth.social;

import com.haruchip.domain.auth.dto.SocialLoginRequest;
import com.haruchip.global.config.OAuthProperties;
import com.haruchip.global.error.BusinessException;
import com.haruchip.global.error.ErrorCode;
import org.junit.jupiter.api.Test;
import org.springframework.security.oauth2.jwt.Jwt;
import org.springframework.security.oauth2.jwt.JwtDecoder;
import org.springframework.web.client.RestClient;

import java.time.Clock;
import java.time.Instant;
import java.util.Base64;
import static org.assertj.core.api.Assertions.*;
import static org.mockito.Mockito.*;

class AppleTokenVerifierTest {
    private static final String NONCE = "a".repeat(64);
    private final OAuthProperties props = new OAuthProperties(null, null, null,
            new OAuthProperties.Apple("test.bundle", "test-team", "test-key", "test-path",
                    Base64.getEncoder().encodeToString(new byte[32])));

    private Jwt testJwt(String subject, String nonce) {
        return Jwt.withTokenValue("unit-test").header("alg", "RS256")
                .subject(subject).claim("nonce", nonce).claim("email_verified", "true")
                .claim("email", "test@example.invalid").issuedAt(Instant.now())
                .expiresAt(Instant.now().plusSeconds(60)).build();
    }

    private AppleTokenVerifier verifier(AppleOAuthClient client, JwtDecoder decoder) {
        return new AppleTokenVerifier(props, client) {
            @Override protected JwtDecoder buildDecoder() { return decoder; }
        };
    }

    private SocialLoginRequest request() {
        return new SocialLoginRequest("test-id", null, null, true, true, false, "test-code", NONCE);
    }

    @Test void verifiesNonceAndExchangesCodeBeforeStoringEncryptedToken() {
        AppleOAuthClient apple = mock(AppleOAuthClient.class);
        JwtDecoder decoder = mock(JwtDecoder.class);
        when(apple.configured()).thenReturn(true);
        when(decoder.decode("test-id")).thenReturn(testJwt("subject", NONCE));
        when(apple.exchange("test-code")).thenReturn(new AppleOAuthClient.TokenResponse("exchanged", "refresh"));
        when(decoder.decode("exchanged")).thenReturn(testJwt("subject", NONCE));
        when(apple.encrypt("refresh")).thenReturn("encrypted");
        assertThat(verifier(apple, decoder).verify(request()).appleEncryptedRefreshToken()).isEqualTo("encrypted");
    }

    @Test void rejectsMismatchedNonceBeforeCodeExchange() {
        AppleOAuthClient apple = mock(AppleOAuthClient.class);
        JwtDecoder decoder = mock(JwtDecoder.class);
        when(apple.configured()).thenReturn(true);
        when(decoder.decode("test-id")).thenReturn(testJwt("subject", "b".repeat(64)));
        assertThatThrownBy(() -> verifier(apple, decoder).verify(request()))
                .isInstanceOfSatisfying(BusinessException.class, e -> assertThat(e.getErrorCode()).isEqualTo(ErrorCode.SOCIAL_TOKEN_INVALID));
        verify(apple, never()).exchange(anyString());
    }

    @Test void refreshTokenEncryptionUsesRandomIvAndAuthenticatesCiphertext() {
        AppleOAuthClient client = new AppleOAuthClient(props, RestClient.builder(), Clock.systemUTC());
        String first = client.encrypt("test-refresh"), second = client.encrypt("test-refresh");
        assertThat(first).isNotEqualTo(second).doesNotContain("test-refresh");
        assertThat(client.decrypt(first)).isEqualTo("test-refresh");
        byte[] corrupt = Base64.getDecoder().decode(first);
        corrupt[corrupt.length - 1] ^= 1;
        assertThatThrownBy(() -> client.decrypt(Base64.getEncoder().encodeToString(corrupt))).isInstanceOf(BusinessException.class);
    }
}
