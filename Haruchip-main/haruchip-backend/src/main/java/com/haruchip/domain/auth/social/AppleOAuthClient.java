package com.haruchip.domain.auth.social;

import com.fasterxml.jackson.annotation.JsonIgnoreProperties;
import com.fasterxml.jackson.annotation.JsonProperty;
import com.haruchip.global.config.OAuthProperties;
import com.haruchip.global.error.BusinessException;
import com.haruchip.global.error.ErrorCode;
import com.nimbusds.jose.*;
import com.nimbusds.jose.crypto.ECDSASigner;
import com.nimbusds.jwt.JWTClaimsSet;
import com.nimbusds.jwt.SignedJWT;
import org.springframework.http.MediaType;
import org.springframework.http.client.SimpleClientHttpRequestFactory;
import org.springframework.stereotype.Component;
import org.springframework.util.LinkedMultiValueMap;
import org.springframework.web.client.RestClient;
import org.springframework.web.client.RestClientException;

import javax.crypto.Cipher;
import javax.crypto.spec.GCMParameterSpec;
import javax.crypto.spec.SecretKeySpec;
import java.nio.ByteBuffer;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.nio.file.Path;
import java.security.KeyFactory;
import java.security.SecureRandom;
import java.security.interfaces.ECPrivateKey;
import java.security.spec.PKCS8EncodedKeySpec;
import java.time.Clock;
import java.time.Duration;
import java.util.Base64;
import java.util.Date;

/** Apple authorization code 교환, refresh token 암호화 및 탈퇴 시 폐기. 원문 비밀은 로그에 남기지 않는다. */
@Component
public class AppleOAuthClient {
    private static final String ISSUER = "https://appleid.apple.com";
    private final OAuthProperties.Apple props;
    private final RestClient client;
    private final Clock clock;
    private final SecureRandom random = new SecureRandom();

    public AppleOAuthClient(OAuthProperties properties, RestClient.Builder builder, Clock clock) {
        props = properties.apple();
        this.clock = clock;
        var factory = new SimpleClientHttpRequestFactory();
        factory.setConnectTimeout(Duration.ofSeconds(5));
        factory.setReadTimeout(Duration.ofSeconds(10));
        client = builder.clone().requestFactory(factory).build();
    }

    public boolean configured() { return props.configured(); }

    @JsonIgnoreProperties(ignoreUnknown = true)
    public record TokenResponse(@JsonProperty("id_token") String idToken,
                                @JsonProperty("refresh_token") String refreshToken) {
        @Override public String toString() { return "TokenResponse[redacted]"; }
    }

    public TokenResponse exchange(String authorizationCode) {
        var form = credentials();
        form.add("grant_type", "authorization_code");
        form.add("code", authorizationCode);
        try {
            TokenResponse result = client.post().uri(ISSUER + "/auth/token")
                    .contentType(MediaType.APPLICATION_FORM_URLENCODED).body(form)
                    .retrieve().body(TokenResponse.class);
            if (result == null || blank(result.idToken()) || blank(result.refreshToken())) {
                throw new BusinessException(ErrorCode.SOCIAL_TOKEN_INVALID);
            }
            return result;
        } catch (RestClientException e) {
            // 응답 본문이나 토큰을 로그에 출력하지 않는다.
            throw new BusinessException(ErrorCode.SOCIAL_TOKEN_INVALID);
        }
    }

    public void revoke(String encryptedToken) {
        if (blank(encryptedToken)) throw new BusinessException(ErrorCode.SOCIAL_PROVIDER_NOT_CONFIGURED);
        var form = credentials();
        form.add("token", decrypt(encryptedToken));
        form.add("token_type_hint", "refresh_token");
        try {
            client.post().uri(ISSUER + "/auth/revoke")
                    .contentType(MediaType.APPLICATION_FORM_URLENCODED).body(form)
                    .retrieve().toBodilessEntity();
        } catch (RestClientException e) {
            // DB 삭제 전 Apple의 폐기에 실패했으므로 사용자가 재시도할 수 있게 유지한다.
            throw new BusinessException(ErrorCode.INTERNAL_ERROR, "Apple 인증 해제에 실패했습니다. 잠시 후 다시 시도해주세요.");
        }
    }

    public String encrypt(String token) {
        try {
            byte[] iv = new byte[12];
            random.nextBytes(iv);
            Cipher cipher = Cipher.getInstance("AES/GCM/NoPadding");
            cipher.init(Cipher.ENCRYPT_MODE, key(), new GCMParameterSpec(128, iv));
            byte[] encrypted = cipher.doFinal(token.getBytes(StandardCharsets.UTF_8));
            return Base64.getEncoder().encodeToString(ByteBuffer.allocate(iv.length + encrypted.length)
                    .put(iv).put(encrypted).array());
        } catch (Exception e) {
            throw new BusinessException(ErrorCode.SOCIAL_PROVIDER_NOT_CONFIGURED);
        }
    }

    String decrypt(String ciphertext) {
        try {
            ByteBuffer data = ByteBuffer.wrap(Base64.getDecoder().decode(ciphertext));
            byte[] iv = new byte[12];
            data.get(iv);
            byte[] encrypted = new byte[data.remaining()];
            data.get(encrypted);
            Cipher cipher = Cipher.getInstance("AES/GCM/NoPadding");
            cipher.init(Cipher.DECRYPT_MODE, key(), new GCMParameterSpec(128, iv));
            return new String(cipher.doFinal(encrypted), StandardCharsets.UTF_8);
        } catch (Exception e) {
            throw new BusinessException(ErrorCode.SOCIAL_PROVIDER_NOT_CONFIGURED);
        }
    }

    private SecretKeySpec key() {
        byte[] key = Base64.getDecoder().decode(props.tokenEncryptionKey());
        if (key.length != 32) throw new IllegalArgumentException("Invalid AES key length");
        return new SecretKeySpec(key, "AES");
    }

    private LinkedMultiValueMap<String, String> credentials() {
        if (!configured()) throw new BusinessException(ErrorCode.SOCIAL_PROVIDER_NOT_CONFIGURED);
        try {
            // AES 키가 유효하지 않으면 실제 Apple 요청을 보내기 전 거절한다.
            key();
            String pem = Files.readString(Path.of(props.privateKeyPath()), StandardCharsets.US_ASCII)
                    .replace("-----BEGIN PRIVATE KEY-----", "").replace("-----END PRIVATE KEY-----", "")
                    .replaceAll("\\s", "");
            var privateKey = (ECPrivateKey) KeyFactory.getInstance("EC")
                    .generatePrivate(new PKCS8EncodedKeySpec(Base64.getDecoder().decode(pem)));
            var now = clock.instant();
            var jwt = new SignedJWT(new JWSHeader.Builder(JWSAlgorithm.ES256).keyID(props.keyId()).build(),
                    new JWTClaimsSet.Builder().issuer(props.teamId()).subject(props.clientId())
                            .audience(ISSUER).issueTime(Date.from(now)).expirationTime(Date.from(now.plusSeconds(300))).build());
            jwt.sign(new ECDSASigner(privateKey));
            var form = new LinkedMultiValueMap<String, String>();
            form.add("client_id", props.clientId());
            form.add("client_secret", jwt.serialize());
            return form;
        } catch (Exception e) {
            throw new BusinessException(ErrorCode.SOCIAL_PROVIDER_NOT_CONFIGURED);
        }
    }

    private static boolean blank(String s) { return s == null || s.isBlank(); }
}
