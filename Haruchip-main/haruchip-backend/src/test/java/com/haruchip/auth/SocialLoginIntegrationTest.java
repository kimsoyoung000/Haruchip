package com.haruchip.auth;

import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;
import com.haruchip.domain.auth.social.SocialTokenVerifier;
import com.haruchip.domain.auth.social.SocialUserInfo;
import com.haruchip.domain.auth.social.SocialVerifierRegistry;
import com.haruchip.domain.user.entity.AuthProvider;
import com.haruchip.global.error.BusinessException;
import com.haruchip.global.error.ErrorCode;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.autoconfigure.web.servlet.AutoConfigureMockMvc;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.http.MediaType;
import org.springframework.test.context.bean.override.mockito.MockitoBean;
import org.springframework.test.web.servlet.MockMvc;
import org.springframework.transaction.annotation.Transactional;

import java.util.Map;

import static org.assertj.core.api.Assertions.assertThat;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.when;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

/** 소셜 로그인 → 자동 가입/재로그인 흐름 (토큰 검증 자체는 OidcVerifierTest 에서 실제 서명으로 검증) */
@SpringBootTest
@AutoConfigureMockMvc
@Transactional
class SocialLoginIntegrationTest {

    @Autowired MockMvc mvc;
    @Autowired ObjectMapper om;
    @MockitoBean SocialVerifierRegistry registry;

    private final SocialTokenVerifier google = mock(SocialTokenVerifier.class);
    private final SocialTokenVerifier naver = mock(SocialTokenVerifier.class);

    @BeforeEach
    void setUp() {
        when(registry.get(AuthProvider.GOOGLE)).thenReturn(google);
        when(registry.get(AuthProvider.KAKAO)).thenThrow(new BusinessException(ErrorCode.SOCIAL_TOKEN_INVALID));
        when(registry.get(AuthProvider.NAVER)).thenReturn(naver);
        when(registry.get(AuthProvider.APPLE)).thenThrow(new BusinessException(ErrorCode.SOCIAL_PROVIDER_NOT_CONFIGURED));
    }

    @Test
    @DisplayName("최초 소셜 로그인은 자동 가입(isNewUser=true), 두 번째는 같은 계정으로 로그인")
    void firstLoginCreatesAccountThenReuses() throws Exception {
        when(google.verify(any())).thenReturn(new SocialUserInfo(
                AuthProvider.GOOGLE, "google-sub-123", "soyoung@gmail.com", "김소영", "https://img/p.png"));
        String body = om.writeValueAsString(Map.of("idToken", "dummy",
                "serviceTermsAgreed", true, "privacyPolicyAgreed", true, "marketingAgreed", true));

        JsonNode first = om.readTree(mvc.perform(post("/api/v1/auth/login/google")
                        .contentType(MediaType.APPLICATION_JSON).content(body))
                .andExpect(status().isOk()).andReturn().getResponse().getContentAsString());
        JsonNode second = om.readTree(mvc.perform(post("/api/auth/social/GOOGLE")
                        .contentType(MediaType.APPLICATION_JSON).content(body))
                .andExpect(status().isOk()).andReturn().getResponse().getContentAsString());

        assertThat(first.get("isNewUser").asBoolean()).isTrue();
        assertThat(second.get("isNewUser").asBoolean()).isFalse();
        assertThat(second.get("user").get("id").asText()).isEqualTo(first.get("user").get("id").asText());
        assertThat(first.get("user").get("provider").asText()).isEqualTo("google");
        assertThat(first.get("user").get("nickname").asText()).isEqualTo("김소영");
        assertThat(first.get("user").get("profileImageUrl").asText()).isEqualTo("https://img/p.png");
    }

    @Test
    @DisplayName("이름이 없거나 너무 길면 기본 닉네임/10자로 정규화")
    void nicknameNormalization() throws Exception {
        when(google.verify(any())).thenReturn(new SocialUserInfo(AuthProvider.GOOGLE, "sub-noname", null, null, null));
        mvc.perform(post("/api/auth/social/google").contentType(MediaType.APPLICATION_JSON)
                        .content(om.writeValueAsString(Map.of("idToken", "x",
                                "serviceTermsAgreed", true, "privacyPolicyAgreed", true))))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.user.nickname").value("하루칩 여행자"))
                .andExpect(jsonPath("$.user.email").value(""));
    }

    @Test
    @DisplayName("Apple 설정 미완료는 503(A008), 미지원 provider는 400(A007), 인증 실패는 401(A006)")
    void unsupportedAndInvalid() throws Exception {
        String body = om.writeValueAsString(Map.of("accessToken", "x"));
        mvc.perform(post("/api/auth/social/apple").contentType(MediaType.APPLICATION_JSON).content(body))
                .andExpect(status().isServiceUnavailable()).andExpect(jsonPath("$.code").value("A008"));
        mvc.perform(post("/api/auth/social/facebook").contentType(MediaType.APPLICATION_JSON).content(body))
                .andExpect(status().isBadRequest()).andExpect(jsonPath("$.code").value("A007"));
        mvc.perform(post("/api/auth/social/local").contentType(MediaType.APPLICATION_JSON).content(body))
                .andExpect(status().isBadRequest()).andExpect(jsonPath("$.code").value("A007"));
        mvc.perform(post("/api/auth/social/kakao").contentType(MediaType.APPLICATION_JSON).content(body))
                .andExpect(status().isUnauthorized()).andExpect(jsonPath("$.code").value("A006"));
    }

    @Test
    @DisplayName("네이버 최초 로그인은 provider=naver 계정 자동 생성")
    void naverLogin() throws Exception {
        when(naver.verify(any())).thenReturn(new SocialUserInfo(AuthProvider.NAVER, "naver-id-9", "n@naver.com", "네이버소영", null));
        mvc.perform(post("/api/auth/social/naver").contentType(MediaType.APPLICATION_JSON)
                        .content(om.writeValueAsString(Map.of("accessToken", "t",
                                "serviceTermsAgreed", true, "privacyPolicyAgreed", true))))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.isNewUser").value(true))
                .andExpect(jsonPath("$.user.provider").value("naver"))
                .andExpect(jsonPath("$.user.nickname").value("네이버소영"));
    }

    @Test
    @DisplayName("신규 소셜 가입은 필수 약관 동의가 없으면 계정을 만들지 않는다 (400 U003), 기존 회원 로그인은 동의 불필요 (보안 리뷰 M-7)")
    void newSocialUserRequiresConsent() throws Exception {
        when(google.verify(any())).thenReturn(new SocialUserInfo(AuthProvider.GOOGLE, "consent-sub", null, "동의", null));
        mvc.perform(post("/api/auth/social/google").contentType(MediaType.APPLICATION_JSON)
                        .content(om.writeValueAsString(Map.of("idToken", "x"))))
                .andExpect(status().isBadRequest()).andExpect(jsonPath("$.code").value("U003"));
        mvc.perform(post("/api/auth/social/google").contentType(MediaType.APPLICATION_JSON)
                        .content(om.writeValueAsString(Map.of("idToken", "x", "serviceTermsAgreed", true, "privacyPolicyAgreed", false))))
                .andExpect(status().isBadRequest());
        // 동의해서 가입 → requiredTermsAgreed 기록됨
        mvc.perform(post("/api/auth/social/google").contentType(MediaType.APPLICATION_JSON)
                        .content(om.writeValueAsString(Map.of("idToken", "x", "serviceTermsAgreed", true, "privacyPolicyAgreed", true))))
                .andExpect(status().isOk()).andExpect(jsonPath("$.user.requiredTermsAgreed").value(true));
        // 이후 로그인은 동의 항목 없이도 OK
        mvc.perform(post("/api/auth/social/google").contentType(MediaType.APPLICATION_JSON)
                        .content(om.writeValueAsString(Map.of("idToken", "x"))))
                .andExpect(status().isOk()).andExpect(jsonPath("$.isNewUser").value(false));
    }

    @Test
    @DisplayName("소셜 프로필 이름에 금칙어가 있으면 기본 닉네임으로 대체 (보안 리뷰 L-2)")
    void forbiddenSocialName() throws Exception {
        when(google.verify(any())).thenReturn(new SocialUserInfo(AuthProvider.GOOGLE, "bad-name-sub", null, "하루칩운영자", null));
        mvc.perform(post("/api/auth/social/google").contentType(MediaType.APPLICATION_JSON)
                        .content(om.writeValueAsString(Map.of("idToken", "x", "serviceTermsAgreed", true, "privacyPolicyAgreed", true))))
                .andExpect(status().isOk()).andExpect(jsonPath("$.user.nickname").value("하루칩 여행자"));
    }

    @Test
    @DisplayName("앱이 랜덤 닉네임을 보내면 첫 가입 때 그 닉네임으로 바로 확정, 이후 로그인에선 바꾸지 않음")
    void randomNicknameConfirmedOnFirstLogin() throws Exception {
        when(google.verify(any())).thenReturn(new SocialUserInfo(AuthProvider.GOOGLE, "random-nick-sub", null, "김소영", null));
        mvc.perform(post("/api/auth/social/google").contentType(MediaType.APPLICATION_JSON)
                        .content(om.writeValueAsString(Map.of("idToken", "x", "nickname", "행복한판다",
                                "serviceTermsAgreed", true, "privacyPolicyAgreed", true))))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.user.nickname").value("행복한판다"))
                .andExpect(jsonPath("$.user.nicknameConfirmed").value(true));
        mvc.perform(post("/api/auth/social/google").contentType(MediaType.APPLICATION_JSON)
                        .content(om.writeValueAsString(Map.of("idToken", "x", "nickname", "졸린고양이"))))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.user.nickname").value("행복한판다"));
    }

    @Test
    @DisplayName("닉네임 없이 가입하면(소셜 이름 사용) 확정 전 상태 유지")
    void socialNameNotConfirmed() throws Exception {
        when(google.verify(any())).thenReturn(new SocialUserInfo(AuthProvider.GOOGLE, "no-app-nick-sub", null, "김소영", null));
        mvc.perform(post("/api/auth/social/google").contentType(MediaType.APPLICATION_JSON)
                        .content(om.writeValueAsString(Map.of("idToken", "x",
                                "serviceTermsAgreed", true, "privacyPolicyAgreed", true))))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.user.nicknameConfirmed").value(false));
    }
}
