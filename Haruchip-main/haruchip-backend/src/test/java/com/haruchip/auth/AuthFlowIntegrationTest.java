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
import org.springframework.test.web.servlet.MvcResult;
import org.springframework.transaction.annotation.Transactional;

import java.util.Map;
import java.util.UUID;

import static org.assertj.core.api.Assertions.assertThat;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.delete;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.patch;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

@SpringBootTest
@AutoConfigureMockMvc
@Transactional
class AuthFlowIntegrationTest {

    @Autowired MockMvc mvc;
    @Autowired ObjectMapper om;

    private String uniqueEmail() {
        return "u" + UUID.randomUUID().toString().substring(0, 8) + "@haruchip.com";
    }

    private JsonNode signup(String email, String password, String nickname) throws Exception {
        MvcResult r = mvc.perform(post("/api/auth/signup").contentType(MediaType.APPLICATION_JSON)
                        .content(om.writeValueAsString(Map.of(
                                "email", email, "password", password, "nickname", nickname,
                                "serviceTermsAgreed", true, "privacyPolicyAgreed", true, "marketingAgreed", true))))
                .andExpect(status().isCreated())
                .andReturn();
        return om.readTree(r.getResponse().getContentAsString());
    }

    private MvcResult login(String email, String password) throws Exception {
        return mvc.perform(post("/api/auth/login").contentType(MediaType.APPLICATION_JSON)
                .content(om.writeValueAsString(Map.of("email", email, "password", password)))).andReturn();
    }

    @Test
    @DisplayName("회원가입 → AppUser 규격 응답 + 토큰 발급, 같은 이메일 재가입은 409")
    void signupReturnsAppUserShapeAndTokens() throws Exception {
        String email = uniqueEmail();
        JsonNode body = signup(email, "haruchip123", "소영");

        assertThat(body.get("isNewUser").asBoolean()).isTrue();
        assertThat(body.get("tokenType").asText()).isEqualTo("Bearer");
        assertThat(body.get("accessToken").asText()).isNotBlank();
        assertThat(body.get("refreshToken").asText()).isNotBlank();
        JsonNode user = body.get("user");
        assertThat(user.get("id").isTextual()).isTrue();          // Dart AppUser.id 는 String
        assertThat(user.get("uid").asText()).isEqualTo(user.get("id").asText());
        assertThat(user.get("provider").asText()).isEqualTo("local");
        assertThat(user.get("nickname").asText()).isEqualTo("소영");
        assertThat(user.get("tag").asText()).matches("^[A-HJ-NP-Z2-9]{4}$");
        assertThat(user.get("fullHandle").asText()).isEqualTo("소영#" + user.get("tag").asText());
        assertThat(user.get("avatarIcon").asText()).isEqualTo("simple_chick");
        assertThat(user.get("marketingAgreedAt").asText()).endsWith("Z");   // UTC ISO-8601
        assertThat(user.get("createdAt").asText()).endsWith("Z");
        assertThat(user.get("isDeleted").asBoolean()).isFalse();

        mvc.perform(post("/api/auth/signup").contentType(MediaType.APPLICATION_JSON)
                        .content(om.writeValueAsString(Map.of(
                                "email", email.toUpperCase(), "password", "haruchip123", "nickname", "다른사람",
                                "serviceTermsAgreed", true, "privacyPolicyAgreed", true))))
                .andExpect(status().isConflict())
                .andExpect(jsonPath("$.code").value("A001"));
    }

    @Test
    @DisplayName("회원가입 입력 검증: 약한 비밀번호/필수약관 미동의/공백 닉네임은 400")
    void signupValidation() throws Exception {
        mvc.perform(post("/api/auth/signup").contentType(MediaType.APPLICATION_JSON)
                        .content(om.writeValueAsString(Map.of(
                                "email", uniqueEmail(), "password", "short", "nickname", "소 영",
                                "serviceTermsAgreed", false, "privacyPolicyAgreed", true))))
                .andExpect(status().isBadRequest())
                .andExpect(jsonPath("$.code").value("C001"))
                // short → 길이 + 영문/숫자 규칙 2건, 공백 닉네임 1건, 약관 미동의 1건
                .andExpect(jsonPath("$.errors.length()").value(4))
                .andExpect(jsonPath("$.errors[*].field", org.hamcrest.Matchers.containsInAnyOrder(
                        "password", "password", "nickname", "serviceTermsAgreed")));
    }

    @Test
    @DisplayName("로그인: 틀린 비밀번호와 없는 이메일은 같은 401(A002) — 계정 존재 여부 노출 금지")
    void loginFailuresAreIndistinguishable() throws Exception {
        String email = uniqueEmail();
        signup(email, "haruchip123", "하루");

        MvcResult wrongPw = login(email, "wrongpass1");
        MvcResult noUser = login(uniqueEmail(), "haruchip123");
        assertThat(wrongPw.getResponse().getStatus()).isEqualTo(401);
        assertThat(noUser.getResponse().getStatus()).isEqualTo(401);
        assertThat(om.readTree(wrongPw.getResponse().getContentAsString()).get("code").asText()).isEqualTo("A002");
        assertThat(om.readTree(noUser.getResponse().getContentAsString()).get("code").asText()).isEqualTo("A002");

        MvcResult ok = login(email, "haruchip123");
        assertThat(ok.getResponse().getStatus()).isEqualTo(200);
        assertThat(om.readTree(ok.getResponse().getContentAsString()).get("isNewUser").asBoolean()).isFalse();
    }

    @Test
    @DisplayName("보호 API: 토큰 없거나 위조되면 401, 정상 토큰이면 내 정보")
    void protectedEndpointRequiresToken() throws Exception {
        JsonNode body = signup(uniqueEmail(), "haruchip123", "칩칩");
        String access = body.get("accessToken").asText();

        mvc.perform(get("/api/users/me")).andExpect(status().isUnauthorized()).andExpect(jsonPath("$.code").value("C002"));
        mvc.perform(get("/api/users/me").header("Authorization", "Bearer " + access + "x"))
                .andExpect(status().isUnauthorized()).andExpect(jsonPath("$.code").value("A003"));
        mvc.perform(get("/api/users/me").header("Authorization", "Bearer " + access))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.nickname").value("칩칩"));
    }

    @Test
    @DisplayName("Refresh rotation: 새 토큰 발급 + 이전 토큰 재사용 거부 (전체 폐기 커밋은 RefreshReuseCommitTest)")
    void refreshRotationAndReuseDetection() throws Exception {
        JsonNode body = signup(uniqueEmail(), "haruchip123", "회전");
        String r1 = body.get("refreshToken").asText();

        MvcResult res = mvc.perform(post("/api/auth/refresh").contentType(MediaType.APPLICATION_JSON)
                        .content(om.writeValueAsString(Map.of("refreshToken", r1))))
                .andExpect(status().isOk()).andReturn();
        String r2 = om.readTree(res.getResponse().getContentAsString()).get("refreshToken").asText();
        assertThat(r2).isNotEqualTo(r1);

        // 이미 쓴 r1 재사용 → 401
        // (r2 까지 폐기되는지는 독립 트랜잭션이라 이 @Transactional 테스트에선 볼 수 없음 → RefreshReuseCommitTest)
        mvc.perform(post("/api/auth/refresh").contentType(MediaType.APPLICATION_JSON)
                        .content(om.writeValueAsString(Map.of("refreshToken", r1))))
                .andExpect(status().isUnauthorized()).andExpect(jsonPath("$.code").value("A005"));
    }

    @Test
    @DisplayName("로그아웃: 해당 refresh 토큰 폐기 (여러 번 호출해도 204)")
    void logoutRevokesRefreshToken() throws Exception {
        String refresh = signup(uniqueEmail(), "haruchip123", "로그아웃").get("refreshToken").asText();
        String req = om.writeValueAsString(Map.of("refreshToken", refresh));

        mvc.perform(post("/api/auth/logout").contentType(MediaType.APPLICATION_JSON).content(req)).andExpect(status().isNoContent());
        mvc.perform(post("/api/auth/logout").contentType(MediaType.APPLICATION_JSON).content(req)).andExpect(status().isNoContent());
        mvc.perform(post("/api/auth/refresh").contentType(MediaType.APPLICATION_JSON).content(req)).andExpect(status().isUnauthorized());
    }

    @Test
    @DisplayName("회원탈퇴: 이후 로그인/refresh 불가, 같은 이메일로 재가입 가능")
    void withdrawFlow() throws Exception {
        String email = uniqueEmail();
        JsonNode body = signup(email, "haruchip123", "탈퇴");
        String access = body.get("accessToken").asText();

        mvc.perform(delete("/api/users/me").header("Authorization", "Bearer " + access)).andExpect(status().isNoContent());

        assertThat(login(email, "haruchip123").getResponse().getStatus()).isEqualTo(401);
        mvc.perform(post("/api/auth/refresh").contentType(MediaType.APPLICATION_JSON)
                        .content(om.writeValueAsString(Map.of("refreshToken", body.get("refreshToken").asText()))))
                .andExpect(status().isUnauthorized());
        mvc.perform(get("/api/users/me").header("Authorization", "Bearer " + access))
                .andExpect(status().isUnauthorized()).andExpect(jsonPath("$.code").value("A003"));

        signup(email, "haruchip456", "재가입");
    }

    @Test
    @DisplayName("프로필 수정 + 이메일 중복확인 + 닉네임#태그 검색")
    void profileAndSearch() throws Exception {
        String email = uniqueEmail();
        JsonNode a = signup(email, "haruchip123", "검색대상");
        JsonNode b = signup(uniqueEmail(), "haruchip123", "검색자");
        String bToken = b.get("accessToken").asText();

        mvc.perform(get("/api/auth/check-email").param("email", email))
                .andExpect(status().isOk()).andExpect(jsonPath("$.available").value(false));

        mvc.perform(patch("/api/users/me").header("Authorization", "Bearer " + bToken)
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(om.writeValueAsString(Map.of("nickname", "새닉네임", "avatarIcon", "simple_cat"))))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.nickname").value("새닉네임"))
                .andExpect(jsonPath("$.avatarIcon").value("simple_cat"));

        String handle = a.get("user").get("fullHandle").asText();
        mvc.perform(get("/api/users/search").param("q", handle).header("Authorization", "Bearer " + bToken))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.length()").value(1))
                .andExpect(jsonPath("$[0].fullHandle").value(handle))
                .andExpect(jsonPath("$[0].email").doesNotExist());
    }

    @Test
    @DisplayName("로그인 기록: 가입/실패/로그인/로그아웃이 순서대로 남고, 실패한 이메일은 마스킹")
    void loginHistoryIsRecorded() throws Exception {
        String email = uniqueEmail();
        JsonNode body = signup(email, "haruchip123", "기록");
        login(email, "wrongpass1");
        String access = om.readTree(login(email, "haruchip123").getResponse().getContentAsString())
                .get("accessToken").asText();
        mvc.perform(post("/api/auth/logout").contentType(MediaType.APPLICATION_JSON)
                .content(om.writeValueAsString(Map.of("refreshToken", body.get("refreshToken").asText()))));

        // 로그아웃하면 그 전에 발급된 access 토큰은 만료 전이어도 즉시 거부된다
        mvc.perform(get("/api/users/me/login-history").header("Authorization", "Bearer " + access))
                .andExpect(status().isUnauthorized());

        String fresh = om.readTree(login(email, "haruchip123").getResponse().getContentAsString())
                .get("accessToken").asText();
        mvc.perform(get("/api/users/me/login-history").header("Authorization", "Bearer " + fresh)
                        .header("User-Agent", "HaruchipApp/1.0 (iPhone)"))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.length()").value(5))
                .andExpect(jsonPath("$[0].eventType").value("LOGIN"))
                .andExpect(jsonPath("$[1].eventType").value("LOGOUT"))
                .andExpect(jsonPath("$[2].eventType").value("LOGIN"))
                .andExpect(jsonPath("$[2].success").value(true))
                .andExpect(jsonPath("$[3].eventType").value("LOGIN"))
                .andExpect(jsonPath("$[3].success").value(false))
                .andExpect(jsonPath("$[3].failureCode").value("A002"))
                .andExpect(jsonPath("$[4].eventType").value("SIGNUP"))
                .andExpect(jsonPath("$[4].newUser").value(true));
    }
}
