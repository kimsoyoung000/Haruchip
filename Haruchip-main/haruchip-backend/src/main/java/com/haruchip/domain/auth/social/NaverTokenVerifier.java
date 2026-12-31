package com.haruchip.domain.auth.social;

import com.fasterxml.jackson.annotation.JsonIgnoreProperties;
import com.fasterxml.jackson.annotation.JsonProperty;
import com.haruchip.domain.auth.dto.SocialLoginRequest;
import com.haruchip.domain.user.entity.AuthProvider;
import com.haruchip.global.config.OAuthProperties;
import com.haruchip.global.error.BusinessException;
import com.haruchip.global.error.ErrorCode;
import lombok.extern.slf4j.Slf4j;
import org.springframework.http.HttpHeaders;
import org.springframework.http.client.SimpleClientHttpRequestFactory;
import org.springframework.stereotype.Component;
import org.springframework.web.client.RestClient;
import org.springframework.web.client.RestClientException;
import org.springframework.web.client.RestClientResponseException;

import java.time.Duration;

/**
 * 네이버 로그인 검증. 네이버 SDK 가 준 액세스 토큰으로 네이버 회원 프로필 API(/v1/nid/me)를 호출한다.
 * 응답 resultcode 가 "00" 이고 response.id(앱별 고유 회원 ID)가 있어야 통과.
 * <p>먼저 토큰 검증 API(/v1/nid/verify?info=true)로 토큰을 발급한 앱의 client_id 가 하루칩 Client ID 와
 * 같은지 확인한다 — 다른 네이버 앱에서 받은 토큰 재사용 차단 (보안 리뷰 M-6).
 * ⚠️ 이 API 의 응답 형식은 실제 키로 한 번 확인할 것 (soyung.md §14 참고).
 * (SSRF 대응: 호출 대상은 설정된 openapi.naver.com URL 로 고정 — §9-10)
 */
@Slf4j
@Component
public class NaverTokenVerifier implements SocialTokenVerifier {

    private final OAuthProperties props;
    private final RestClient restClient;

    public NaverTokenVerifier(OAuthProperties props, RestClient.Builder builder) {
        this.props = props;
        SimpleClientHttpRequestFactory factory = new SimpleClientHttpRequestFactory();
        factory.setConnectTimeout(Duration.ofSeconds(3));
        factory.setReadTimeout(Duration.ofSeconds(5));
        this.restClient = builder.requestFactory(factory).build();
    }

    @Override
    public AuthProvider provider() {
        return AuthProvider.NAVER;
    }

    @Override
    public SocialUserInfo verify(SocialLoginRequest request) {
        String accessToken = request.accessToken();
        if (accessToken == null || accessToken.isBlank()) {
            throw new BusinessException(ErrorCode.INVALID_INPUT, "accessToken 이 필요합니다.");
        }
        String clientId = props.naver().clientId();
        if (clientId == null) throw new BusinessException(ErrorCode.SOCIAL_PROVIDER_NOT_CONFIGURED);
        try {
            checkIssuedForThisApp(accessToken, clientId);
            NaverMe me = restClient.get().uri(props.naver().userInfoUri())
                    .header(HttpHeaders.AUTHORIZATION, "Bearer " + accessToken)
                    .retrieve().body(NaverMe.class);
            if (me == null || !"00".equals(me.resultCode()) || me.response() == null
                    || me.response().id() == null || me.response().id().isBlank()) {
                throw new BusinessException(ErrorCode.SOCIAL_TOKEN_INVALID);
            }
            Profile p = me.response();
            String name = p.nickname() != null && !p.nickname().isBlank() ? p.nickname() : p.name();
            // 네이버는 사용자가 이메일 제공에 동의한 경우에만 내려주며, 네이버가 확인한 주소다.
            return new SocialUserInfo(AuthProvider.NAVER, p.id(), p.email(), name, p.profileImage());
        } catch (RestClientException e) {
            log.info("Naver token verification failed: {} {}", e.getClass().getSimpleName(),
                    e instanceof RestClientResponseException r ? "HTTP " + r.getStatusCode().value() : "");
            throw new BusinessException(ErrorCode.SOCIAL_TOKEN_INVALID);
        }
    }

    /**
     * 토큰이 하루칩 네이버 앱에서 발급됐는지 확인 (M-6). 네이버 토큰 검증 API 응답에 client_id 가
     * 없는 경우가 있어(공식 문서상 필수 필드가 아님), 있을 때만 비교하고 없으면 프로필 API(/me)의
     * 성공 여부로 토큰 유효성만 확인한다 — 그렇지 않으면 정상 로그인이 전부 거부된다.
     */
    private void checkIssuedForThisApp(String accessToken, String clientId) {
        try {
            NaverVerify verify = restClient.get().uri(props.naver().verifyUri())
                    .header(HttpHeaders.AUTHORIZATION, "Bearer " + accessToken)
                    .retrieve().body(NaverVerify.class);
            if (verify == null || !"00".equals(verify.resultCode())) {
                throw new BusinessException(ErrorCode.SOCIAL_TOKEN_INVALID);
            }
            String issuedTo = verify.response() == null ? null : verify.response().clientId();
            if (issuedTo == null || issuedTo.isBlank()) {
                log.warn("Naver verify response has no client_id; app binding skipped");
            } else if (!clientId.equals(issuedTo)) {
                log.info("Naver token rejected: issued for a different client_id (server NAVER_CLIENT_ID != app Client ID)");
                throw new BusinessException(ErrorCode.SOCIAL_TOKEN_INVALID);
            }
        } catch (RestClientResponseException e) {
            if (e.getStatusCode().value() == 404) {
                log.warn("Naver verify endpoint not available (404); app binding skipped");
                return;
            }
            throw e;
        }
    }

    @JsonIgnoreProperties(ignoreUnknown = true)
    record NaverVerify(@JsonProperty("resultcode") String resultCode, VerifyInfo response) {
    }

    @JsonIgnoreProperties(ignoreUnknown = true)
    record VerifyInfo(@JsonProperty("client_id") String clientId) {
    }

    @JsonIgnoreProperties(ignoreUnknown = true)
    record NaverMe(@JsonProperty("resultcode") String resultCode, Profile response) {
    }

    @JsonIgnoreProperties(ignoreUnknown = true)
    record Profile(String id, String email, String nickname, String name,
                   @JsonProperty("profile_image") String profileImage) {
    }
}
