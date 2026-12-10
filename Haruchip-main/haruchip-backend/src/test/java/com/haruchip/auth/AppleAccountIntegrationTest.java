package com.haruchip.auth;

import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;
import com.haruchip.domain.auth.social.AppleOAuthClient;
import com.haruchip.domain.auth.social.SocialTokenVerifier;
import com.haruchip.domain.auth.social.SocialUserInfo;
import com.haruchip.domain.auth.social.SocialVerifierRegistry;
import com.haruchip.domain.user.entity.AuthProvider;
import com.haruchip.global.error.BusinessException;
import com.haruchip.global.error.ErrorCode;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.autoconfigure.web.servlet.AutoConfigureMockMvc;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.http.MediaType;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.test.context.bean.override.mockito.MockitoBean;
import org.springframework.test.web.servlet.MockMvc;

import java.util.Map;
import java.util.UUID;
import static org.assertj.core.api.Assertions.assertThat;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.Mockito.*;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.*;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.*;

@SpringBootTest
@AutoConfigureMockMvc
class AppleAccountIntegrationTest {
    @Autowired MockMvc mvc;
    @Autowired ObjectMapper json;
    @Autowired JdbcTemplate db;
    @MockitoBean SocialVerifierRegistry registry;
    @MockitoBean AppleOAuthClient apple;

    private JsonNode login() throws Exception {
        SocialTokenVerifier verifier = mock(SocialTokenVerifier.class);
        when(registry.get(AuthProvider.APPLE)).thenReturn(verifier);
        when(verifier.verify(any())).thenReturn(new SocialUserInfo(AuthProvider.APPLE,
                UUID.randomUUID().toString(), "apple-test@example.invalid", null, null, "encrypted-test-value"));
        return json.readTree(mvc.perform(post("/api/v1/auth/login/apple")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(json.writeValueAsString(Map.of("idToken", "test", "authorizationCode", "test",
                                "nonce", "a".repeat(64), "serviceTermsAgreed", true, "privacyPolicyAgreed", true))))
                .andExpect(status().isOk()).andExpect(jsonPath("$.user.provider").value("apple"))
                .andExpect(jsonPath("$.user.appleRefreshCiphertext").doesNotExist())
                .andReturn().getResponse().getContentAsString());
    }

    @Test void appleDeletionRevokesProviderAndRemovesUser() throws Exception {
        JsonNode login = login();
        String id = login.get("user").get("id").asText();
        String access = login.get("accessToken").asText();
        assertThat(db.queryForObject("select apple_refresh_ciphertext from users where public_id=?", String.class, id))
                .isEqualTo("encrypted-test-value");
        mvc.perform(delete("/api/v1/users/me")).andExpect(status().isUnauthorized());
        mvc.perform(delete("/api/v1/users/me").header("Authorization", "Bearer " + access))
                .andExpect(status().isNoContent());
        verify(apple).revoke("encrypted-test-value");
        assertThat(db.queryForObject("select count(*) from users where public_id=?", Integer.class, id)).isZero();
        mvc.perform(get("/api/v1/users/me").header("Authorization", "Bearer " + access)).andExpect(status().isUnauthorized());
    }

    @Test void providerRevocationFailureKeepsAccountForRetry() throws Exception {
        JsonNode login = login();
        String id = login.get("user").get("id").asText();
        String access = login.get("accessToken").asText();
        doThrow(new BusinessException(ErrorCode.INTERNAL_ERROR)).when(apple).revoke("encrypted-test-value");
        mvc.perform(delete("/api/v1/users/me").header("Authorization", "Bearer " + access))
                .andExpect(status().isInternalServerError());
        assertThat(db.queryForObject("select count(*) from users where public_id=? and is_deleted=false", Integer.class, id)).isEqualTo(1);
    }
}
