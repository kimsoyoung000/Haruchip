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

import java.time.Duration;

/**
 * 카카오 로그인 검증. 카카오 액세스 토큰으로 카카오 API 를 직접 호출해 사용자 정보를 받는다.
 * (SSRF 대응: 호출 대상은 설정된 kapi.kakao.com URL 로 고정, 사용자 입력 URL 은 절대 호출하지 않는다 — §9-10)
 */
@Slf4j
@Component
public class KakaoTokenVerifier implements SocialTokenVerifier {

    private final OAuthProperties props;
    private final RestClient restClient;

    public KakaoTokenVerifier(OAuthProperties props, RestClient.Builder builder) {
        this.props = props;
        SimpleClientHttpRequestFactory factory = new SimpleClientHttpRequestFactory();
        factory.setConnectTimeout(Duration.ofSeconds(3));
        factory.setReadTimeout(Duration.ofSeconds(5));
        this.restClient = builder.requestFactory(factory).build();
    }

    @Override
    public AuthProvider provider() {
        return AuthProvider.KAKAO;
    }

    @Override
    public SocialUserInfo verify(SocialLoginRequest request) {
        String accessToken = request.accessToken();
        if (accessToken == null || accessToken.isBlank()) {
            throw new BusinessException(ErrorCode.INVALID_INPUT, "accessToken 이 필요합니다.");
        }
        // 앱 ID 가 없으면 "다른 앱에서 받은 토큰"을 걸러낼 수 없다 → 조용히 통과시키지 않고 거부 (보안 리뷰 H-3)
        Long appId = props.kakao().appId();
        if (appId == null) throw new BusinessException(ErrorCode.SOCIAL_PROVIDER_NOT_CONFIGURED);
        try {
            TokenInfo info = restClient.get().uri(props.kakao().tokenInfoUri())
                    .header(HttpHeaders.AUTHORIZATION, "Bearer " + accessToken)
                    .retrieve().body(TokenInfo.class);
            if (info == null || !appId.equals(info.appId())) {
                throw new BusinessException(ErrorCode.SOCIAL_TOKEN_INVALID);
            }
            KakaoUser user = restClient.get().uri(props.kakao().userInfoUri())
                    .header(HttpHeaders.AUTHORIZATION, "Bearer " + accessToken)
                    .retrieve().body(KakaoUser.class);
            if (user == null || user.id() == null) throw new BusinessException(ErrorCode.SOCIAL_TOKEN_INVALID);

            KakaoAccount account = user.kakaoAccount();
            String email = null, nickname = null, image = null;
            if (account != null) {
                // 이메일은 "카카오가 인증했다고 알려준 것"만 신뢰한다. (카카오 개발자 콘솔에서 카카오계정(이메일)
                // 동의항목이 꺼져 있으면 email/is_email_verified 자체가 내려오지 않는다)
                if (Boolean.TRUE.equals(account.isEmailVerified())) email = account.email();
                else if (account.email() != null) log.info("Kakao email present but not verified — ignored");
                if (account.profile() != null) {
                    nickname = account.profile().nickname();
                    image = account.profile().profileImageUrl();
                }
            }
            return new SocialUserInfo(AuthProvider.KAKAO, String.valueOf(user.id()), email, nickname, image);
        } catch (RestClientException e) {
            log.info("Kakao token verification failed: {}", e.getClass().getSimpleName());
            throw new BusinessException(ErrorCode.SOCIAL_TOKEN_INVALID);
        }
    }

    @JsonIgnoreProperties(ignoreUnknown = true)
    record TokenInfo(Long id, @JsonProperty("app_id") Long appId) {
    }

    @JsonIgnoreProperties(ignoreUnknown = true)
    record KakaoUser(Long id, @JsonProperty("kakao_account") KakaoAccount kakaoAccount) {
    }

    @JsonIgnoreProperties(ignoreUnknown = true)
    record KakaoAccount(String email,
                        @JsonProperty("is_email_verified") Boolean isEmailVerified,
                        Profile profile) {
    }

    @JsonIgnoreProperties(ignoreUnknown = true)
    record Profile(String nickname, @JsonProperty("profile_image_url") String profileImageUrl) {
    }
}
