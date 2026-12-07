package com.haruchip.auth;

import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.autoconfigure.web.servlet.AutoConfigureMockMvc;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.http.MediaType;
import org.springframework.test.web.servlet.MockMvc;

import java.util.Map;
import java.util.UUID;

import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

/**
 * 회귀 테스트 — 일부러 @Transactional 을 붙이지 않는다.
 * 테스트 전체가 한 트랜잭션이면 "에러 후 롤백으로 전체 폐기가 취소되는" 실제 서버 버그가 가려진다.
 */
@SpringBootTest
@AutoConfigureMockMvc
class RefreshReuseCommitTest {

    @Autowired MockMvc mvc;
    @Autowired ObjectMapper om;

    private JsonNode post(String path, Object body, int expected) throws Exception {
        String res = mvc.perform(org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post(path)
                        .contentType(MediaType.APPLICATION_JSON).content(om.writeValueAsString(body)))
                .andExpect(status().is(expected)).andReturn().getResponse().getContentAsString();
        return res.isEmpty() ? null : om.readTree(res);
    }

    @Test
    @DisplayName("refresh 재사용 감지 시 전체 폐기가 실제로 커밋된다")
    void reuseRevokesAllTokensDurably() throws Exception {
        JsonNode signup = post("/api/auth/signup", Map.of(
                "email", "reuse-" + UUID.randomUUID() + "@t.com", "password", "haruchip123", "nickname", "재사용",
                "serviceTermsAgreed", true, "privacyPolicyAgreed", true), 201);
        String r1 = signup.get("refreshToken").asText();
        String r2 = post("/api/auth/refresh", Map.of("refreshToken", r1), 200).get("refreshToken").asText();

        post("/api/auth/refresh", Map.of("refreshToken", r1), 401);   // 재사용 → 탈취 감지
        post("/api/auth/refresh", Map.of("refreshToken", r2), 401);   // 정상 토큰도 폐기돼 있어야 함
    }
}
