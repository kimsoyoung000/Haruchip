package com.haruchip.global.config;

import org.springframework.boot.context.properties.ConfigurationProperties;
import org.springframework.boot.context.properties.bind.ConstructorBinding;

import java.util.List;

/**
 * {@code haruchip.oauth.*} — 소셜 로그인 토큰 검증용 설정.
 *
 * <ul>
 *   <li>google.clientIds : idToken 의 aud 로 허용할 OAuth 클라이언트 ID 목록
 *       (Android 는 Flutter 의 {@code serverClientId}=웹 클라이언트, iOS 는 iOS 클라이언트 ID)</li>
 *   <li>kakao.appId      : 카카오 앱 ID. 설정하면 전달받은 액세스 토큰이 "우리 앱"에서 발급된 것인지
 *       (/v1/user/access_token_info 의 app_id) 확인한다 — 다른 앱 토큰 재사용 공격 방지. 운영에선 필수</li>
 *   <li>naver.clientId   : 네이버 애플리케이션 Client ID. 토큰 검증 API 결과의 client_id 와 비교해
 *       "우리 앱에서 발급된 토큰"만 받는다 (보안 리뷰 M-6). 비어 있으면 네이버 로그인은 A008 로 거부</li>
 *   <li>naver.userInfoUri / verifyUri: 회원 프로필 / 토큰 검증 API URL</li>
 * </ul>
 * 목록이 비어 있으면 해당 소셜 로그인은 "설정 미완료(A008)" 로 거부된다 — 조용히 통과시키지 않는다.
 */
@ConfigurationProperties(prefix = "haruchip.oauth")
public record OAuthProperties(Google google, Kakao kakao, Naver naver, Apple apple) {

    @ConstructorBinding
    public OAuthProperties {
        if (google == null) google = new Google(List.of(), null);
        if (kakao == null) kakao = new Kakao(null, null, null);
        if (naver == null) naver = new Naver(null, null, null);
        if (apple == null) apple = new Apple(null, null, null, null, null);
    }

    public OAuthProperties(Google google, Kakao kakao, Naver naver) {
        this(google, kakao, naver, null);
    }

    public record Apple(String clientId, String teamId, String keyId, String privateKeyPath,
                        String tokenEncryptionKey) {
        public boolean configured() {
            return java.util.stream.Stream.of(clientId, teamId, keyId, privateKeyPath, tokenEncryptionKey)
                    .allMatch(v -> v != null && !v.isBlank());
        }
        @Override public String toString() { return "Apple[redacted]"; }
    }

    public record Google(List<String> clientIds, String jwkSetUri) {
        public Google {
            clientIds = clientIds == null ? List.of() : clientIds.stream().filter(s -> s != null && !s.isBlank()).toList();
            if (jwkSetUri == null || jwkSetUri.isBlank()) jwkSetUri = "https://www.googleapis.com/oauth2/v3/certs";
        }
    }

    public record Kakao(Long appId, String userInfoUri, String tokenInfoUri) {
        public Kakao {
            if (userInfoUri == null || userInfoUri.isBlank()) userInfoUri = "https://kapi.kakao.com/v2/user/me";
            if (tokenInfoUri == null || tokenInfoUri.isBlank()) tokenInfoUri = "https://kapi.kakao.com/v1/user/access_token_info";
        }
    }

    public record Naver(String clientId, String userInfoUri, String verifyUri) {
        public Naver {
            if (clientId != null && clientId.isBlank()) clientId = null;
            if (userInfoUri == null || userInfoUri.isBlank()) userInfoUri = "https://openapi.naver.com/v1/nid/me";
            if (verifyUri == null || verifyUri.isBlank()) verifyUri = "https://openapi.naver.com/v1/nid/verify?info=true";
        }
    }
}
