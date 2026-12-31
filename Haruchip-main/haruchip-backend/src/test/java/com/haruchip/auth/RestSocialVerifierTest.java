package com.haruchip.auth;

import com.haruchip.domain.auth.dto.SocialLoginRequest;
import com.haruchip.domain.auth.social.KakaoTokenVerifier;
import com.haruchip.domain.auth.social.NaverTokenVerifier;
import com.haruchip.domain.auth.social.SocialUserInfo;
import com.haruchip.domain.user.entity.AuthProvider;
import com.haruchip.global.config.OAuthProperties;
import com.haruchip.global.error.BusinessException;
import com.haruchip.global.error.ErrorCode;
import com.sun.net.httpserver.HttpServer;
import org.junit.jupiter.api.AfterEach;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.web.client.RestClient;

import java.net.InetSocketAddress;
import java.nio.charset.StandardCharsets;
import java.util.concurrent.atomic.AtomicReference;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;

/** 카카오/네이버 검증기를 로컬 가짜 API 서버로 확인 (실제 응답 JSON 형태 기준) */
class RestSocialVerifierTest {

    HttpServer server;
    final AtomicReference<String> body = new AtomicReference<>("{}");
    /** 경로별 응답 (없으면 body) */
    final java.util.Map<String, String> byPath = new java.util.concurrent.ConcurrentHashMap<>();
    final AtomicReference<Integer> status = new AtomicReference<>(200);
    final AtomicReference<String> seenAuth = new AtomicReference<>();
    String base;

    @BeforeEach
    void start() throws Exception {
        server = HttpServer.create(new InetSocketAddress("127.0.0.1", 0), 0);
        server.createContext("/", ex -> {
            seenAuth.set(ex.getRequestHeaders().getFirst("Authorization"));
            byte[] b = byPath.getOrDefault(ex.getRequestURI().getPath(), body.get()).getBytes(StandardCharsets.UTF_8);
            ex.getResponseHeaders().add("Content-Type", "application/json");
            ex.sendResponseHeaders(status.get(), b.length);
            ex.getResponseBody().write(b);
            ex.close();
        });
        server.start();
        base = "http://127.0.0.1:" + server.getAddress().getPort();
    }

    @AfterEach
    void stop() {
        server.stop(0);
    }

    private NaverTokenVerifier naver() {
        return naver("haruchip-naver-client");
    }

    private NaverTokenVerifier naver(String clientId) {
        return new NaverTokenVerifier(new OAuthProperties(null, null,
                new OAuthProperties.Naver(clientId, base + "/v1/nid/me", base + "/v1/nid/verify")), RestClient.builder());
    }

    private void naverVerify(String clientId) {
        byPath.put("/v1/nid/verify", "{\"resultcode\":\"00\",\"message\":\"success\",\"response\":{\"client_id\":\"" + clientId + "\"}}");
    }

    private KakaoTokenVerifier kakao(Long appId) {
        return new KakaoTokenVerifier(new OAuthProperties(null,
                new OAuthProperties.Kakao(appId, base + "/v2/user/me", base + "/v1/user/access_token_info"), null),
                RestClient.builder());
    }

    @Test
    @DisplayName("Naver: resultcode 00 이면 id/이메일/닉네임/사진 추출, Bearer 헤더로 호출")
    void naverOk() {
        naverVerify("haruchip-naver-client");
        body.set("""
                {"resultcode":"00","message":"success","response":{"id":"naver-uid-1","email":"so@naver.com",
                 "nickname":"소영","name":"김소영","profile_image":"https://phinf.pstatic.net/p.png"}}""");
        SocialUserInfo info = naver().verify(new SocialLoginRequest(null, "naver-token", null));
        assertThat(info.provider()).isEqualTo(AuthProvider.NAVER);
        assertThat(info.providerId()).isEqualTo("naver-uid-1");
        assertThat(info.email()).isEqualTo("so@naver.com");
        assertThat(info.name()).isEqualTo("소영");
        assertThat(seenAuth.get()).isEqualTo("Bearer naver-token");
    }

    @Test
    @DisplayName("Naver: 토큰 거부(401) / resultcode 실패 / 토큰 누락")
    void naverFailures() {
        naverVerify("haruchip-naver-client");
        status.set(401);
        body.set("{\"resultcode\":\"024\",\"message\":\"Authentication failed\"}");
        assertThatThrownBy(() -> naver().verify(new SocialLoginRequest(null, "bad", null)))
                .isInstanceOf(BusinessException.class)
                .extracting(e -> ((BusinessException) e).getErrorCode()).isEqualTo(ErrorCode.SOCIAL_TOKEN_INVALID);
        status.set(200);
        assertThatThrownBy(() -> naver().verify(new SocialLoginRequest(null, "bad", null)))
                .extracting(e -> ((BusinessException) e).getErrorCode()).isEqualTo(ErrorCode.SOCIAL_TOKEN_INVALID);
        assertThatThrownBy(() -> naver().verify(new SocialLoginRequest(null, null, null)))
                .extracting(e -> ((BusinessException) e).getErrorCode()).isEqualTo(ErrorCode.INVALID_INPUT);
    }

    @Test
    @DisplayName("Naver: 검증 API 응답에 client_id 가 없어도 로그인 되고, 다른 앱 client_id 면 거부")
    void naverVerifyWithoutClientId() {
        byPath.put("/v1/nid/verify", "{\"resultcode\":\"00\",\"message\":\"success\",\"response\":{\"token\":\"x\",\"expire_date\":\"2099\"}}");
        body.set("""
                {"resultcode":"00","message":"success","response":{"id":"naver-uid-2"}}""");
        assertThat(naver().verify(new SocialLoginRequest(null, "t", null)).providerId()).isEqualTo("naver-uid-2");

        naverVerify("other-app");
        assertThatThrownBy(() -> naver().verify(new SocialLoginRequest(null, "t", null)))
                .extracting(e -> ((BusinessException) e).getErrorCode()).isEqualTo(ErrorCode.SOCIAL_TOKEN_INVALID);
    }

    @Test
    @DisplayName("Kakao: 인증된 이메일만 저장, 다른 앱(app_id) 토큰 거부")
    void kakao() {
        body.set("""
                {"id":12345,"app_id":999,"kakao_account":{"email":"k@kakao.com","is_email_verified":true,
                 "profile":{"nickname":"카카오소영","profile_image_url":"https://k.kakaocdn.net/p.jpg"}}}""");
        SocialUserInfo info = kakao(999L).verify(new SocialLoginRequest(null, "kakao-token", null));
        assertThat(info.providerId()).isEqualTo("12345");
        assertThat(info.email()).isEqualTo("k@kakao.com");
        assertThat(info.name()).isEqualTo("카카오소영");

        assertThatThrownBy(() -> kakao(111L).verify(new SocialLoginRequest(null, "kakao-token", null)))
                .extracting(e -> ((BusinessException) e).getErrorCode()).isEqualTo(ErrorCode.SOCIAL_TOKEN_INVALID);
    }

    @Test
    @DisplayName("Naver: 다른 앱(client_id)에서 발급된 토큰 거부, Client ID 미설정이면 A008 (보안 리뷰 M-6)")
    void naverOtherAppAndNotConfigured() {
        naverVerify("someone-elses-app");
        body.set("{\"resultcode\":\"00\",\"response\":{\"id\":\"victim\"}}");
        assertThatThrownBy(() -> naver().verify(new SocialLoginRequest(null, "stolen", null)))
                .extracting(e -> ((BusinessException) e).getErrorCode()).isEqualTo(ErrorCode.SOCIAL_TOKEN_INVALID);
        assertThatThrownBy(() -> naver(null).verify(new SocialLoginRequest(null, "t", null)))
                .extracting(e -> ((BusinessException) e).getErrorCode()).isEqualTo(ErrorCode.SOCIAL_PROVIDER_NOT_CONFIGURED);
    }

    @Test
    @DisplayName("Kakao: 앱 ID 미설정이면 다른 앱 토큰을 걸러낼 수 없으므로 A008 로 거부 (보안 리뷰 H-3)")
    void kakaoNotConfigured() {
        body.set("{\"id\":1,\"app_id\":999}");
        assertThatThrownBy(() -> kakao(null).verify(new SocialLoginRequest(null, "t", null)))
                .extracting(e -> ((BusinessException) e).getErrorCode()).isEqualTo(ErrorCode.SOCIAL_PROVIDER_NOT_CONFIGURED);
    }
}
