package com.haruchip.security;

import com.haruchip.support.ApiTestSupport;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.boot.test.autoconfigure.web.servlet.AutoConfigureMockMvc;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.http.MediaType;
import org.springframework.test.annotation.DirtiesContext;
import org.springframework.test.web.servlet.request.MockHttpServletRequestBuilder;

import java.util.Map;
import java.util.UUID;

import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.put;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.header;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

/** 보안 리뷰 H-2 / M-2 / M-4 — 낮은 한도로 실제 429·413 동작 확인. 요청마다 IP 를 바꿔 테스트끼리 간섭하지 않게 한다. */
@SpringBootTest(properties = {
        "haruchip.rate-limit.login-per-ip=10",
        "haruchip.rate-limit.login-failures-per-email=5",
        "haruchip.rate-limit.check-email-per-ip=20",
        "haruchip.rate-limit.join-per-user=5",
        "haruchip.rate-limit.uploads-per-day=2",
        "haruchip.rate-limit.max-json-body-kb=64",
})
@AutoConfigureMockMvc
@DirtiesContext
class RateLimitIntegrationTest extends ApiTestSupport {

    private static MockHttpServletRequestBuilder from(MockHttpServletRequestBuilder b, String ip) {
        return b.with(r -> {
            r.setRemoteAddr(ip);
            return r;
        });
    }

    private String loginBody(String email, String pw) throws Exception {
        return om.writeValueAsString(Map.of("email", email, "password", pw));
    }

    @Test
    @DisplayName("H-2: 같은 IP 로그인 11번째는 429 + Retry-After")
    void loginPerIp() throws Exception {
        for (int i = 0; i < 10; i++) {
            mvc.perform(from(post("/api/auth/login"), "10.0.0.1").contentType(MediaType.APPLICATION_JSON)
                    .content(loginBody("x" + i + "@t.com", "wrongpass1"))).andExpect(status().isUnauthorized());
        }
        mvc.perform(from(post("/api/auth/login"), "10.0.0.1").contentType(MediaType.APPLICATION_JSON)
                        .content(loginBody("y@t.com", "wrongpass1")))
                .andExpect(status().isTooManyRequests())
                .andExpect(header().exists("Retry-After"))
                .andExpect(jsonPath("$.code").value("C006"));
    }

    @Test
    @DisplayName("H-2: 한 계정 5회 실패하면 IP 를 바꿔도 15분 잠금 (맞는 비밀번호도 429 A011)")
    void accountLockout() throws Exception {
        String email = "lock-" + UUID.randomUUID().toString().substring(0, 8) + "@t.com";
        mvc.perform(from(post("/api/auth/signup"), "10.0.1.1").contentType(MediaType.APPLICATION_JSON)
                .content(om.writeValueAsString(Map.of("email", email, "password", "haruchip123", "nickname", "잠금",
                        "serviceTermsAgreed", true, "privacyPolicyAgreed", true)))).andExpect(status().isCreated());
        for (int i = 0; i < 5; i++) {
            mvc.perform(from(post("/api/auth/login"), "10.0.2." + i).contentType(MediaType.APPLICATION_JSON)
                    .content(loginBody(email, "wrongpass" + i))).andExpect(status().isUnauthorized());
        }
        mvc.perform(from(post("/api/auth/login"), "10.0.3.1").contentType(MediaType.APPLICATION_JSON)
                        .content(loginBody(email, "haruchip123")))
                .andExpect(status().isTooManyRequests()).andExpect(jsonPath("$.code").value("A011"));
    }

    @Test
    @DisplayName("M-2: 이메일 중복확인도 IP 당 분당 20회")
    void checkEmailLimited() throws Exception {
        for (int i = 0; i < 20; i++) {
            mvc.perform(from(get("/api/auth/check-email?email=a" + i + "@t.com"), "10.0.4.1")).andExpect(status().isOk());
        }
        mvc.perform(from(get("/api/auth/check-email?email=z@t.com"), "10.0.4.1")).andExpect(status().isTooManyRequests());
    }

    @Test
    @DisplayName("H-2: 초대코드 대입 — 사용자당 분당 5회")
    void joinBruteForce() throws Exception {
        Account a = signup("코드대입");
        for (int i = 0; i < 5; i++) {
            mvc.perform(json(post("/api/rooms/join"), a, Map.of("code", "HC-GUESS" + i, "member", Map.of("name", "x"))))
                    .andExpect(jsonPath("$.result").value("notFound"));
        }
        mvc.perform(json(post("/api/rooms/join"), a, Map.of("code", "HC-GUESS9", "member", Map.of("name", "x"))))
                .andExpect(status().isTooManyRequests());
    }

    @Test
    @DisplayName("M-4: JSON 본문 상한(테스트 64KB) 초과는 읽기 전에 413")
    void jsonBodyLimit() throws Exception {
        Account a = signup("큰본문");
        mvc.perform(json(put("/api/users/me/app-data/haruchip.big.v1"), a, Map.of("json", "x".repeat(70 * 1024))))
                .andExpect(status().isPayloadTooLarge());
        mvc.perform(json(put("/api/users/me/app-data/haruchip.small.v1"), a, Map.of("json", "[]")))
                .andExpect(status().isNoContent());
    }

    @Test
    @DisplayName("M-4: 하루 업로드 한도(테스트 2장) 초과는 429 FL04")
    void uploadQuota() throws Exception {
        Account a = signup("업로드한도");
        byte[] png = com.haruchip.file.FileUploadIntegrationTest.image("png");
        for (int i = 0; i < 2; i++) {
            mvc.perform(org.springframework.test.web.servlet.request.MockMvcRequestBuilders.multipart("/api/files")
                    .file(new org.springframework.mock.web.MockMultipartFile("file", "a.png", "image/png", png))
                    .header("Authorization", a.bearer())).andExpect(status().isCreated());
        }
        mvc.perform(org.springframework.test.web.servlet.request.MockMvcRequestBuilders.multipart("/api/files")
                        .file(new org.springframework.mock.web.MockMultipartFile("file", "a.png", "image/png", png))
                        .header("Authorization", a.bearer()))
                .andExpect(status().isTooManyRequests()).andExpect(jsonPath("$.code").value("FL04"));
    }
}
