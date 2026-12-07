package com.haruchip.appdata;

import com.fasterxml.jackson.databind.ObjectMapper;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.autoconfigure.web.servlet.AutoConfigureMockMvc;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.http.MediaType;
import org.springframework.test.web.servlet.MockMvc;
import org.springframework.transaction.annotation.Transactional;

import java.util.Map;
import java.util.UUID;

import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.delete;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.put;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

/** Firestore users/{uid}/appData 대체 API — 저장/덮어쓰기/삭제 + 계정 간 격리 */
@SpringBootTest
@AutoConfigureMockMvc
@Transactional
class UserAppDataIntegrationTest {

    @Autowired MockMvc mvc;
    @Autowired ObjectMapper om;

    private String token(String nickname) throws Exception {
        String res = mvc.perform(post("/api/auth/signup").contentType(MediaType.APPLICATION_JSON)
                        .content(om.writeValueAsString(Map.of(
                                "email", UUID.randomUUID() + "@t.com", "password", "haruchip123", "nickname", nickname,
                                "serviceTermsAgreed", true, "privacyPolicyAgreed", true))))
                .andReturn().getResponse().getContentAsString();
        return "Bearer " + om.readTree(res).get("accessToken").asText();
    }

    private String body(String json) throws Exception {
        return om.writeValueAsString(Map.of("json", json));
    }

    @Test
    @DisplayName("저장 → 덮어쓰기 → 조회 → 삭제, 다른 계정에는 보이지 않음")
    void crudAndIsolation() throws Exception {
        String a = token("에이");
        String b = token("비이");
        String key = "haruchip.categories.v1";

        mvc.perform(put("/api/users/me/app-data/" + key).header("Authorization", a)
                .contentType(MediaType.APPLICATION_JSON).content(body("[{\"id\":\"c1\"}]"))).andExpect(status().isNoContent());
        mvc.perform(put("/api/users/me/app-data/" + key).header("Authorization", a)
                .contentType(MediaType.APPLICATION_JSON).content(body("[{\"id\":\"c2\"}]"))).andExpect(status().isNoContent());
        mvc.perform(put("/api/users/me/app-data/haruchip.plans.v1").header("Authorization", a)
                .contentType(MediaType.APPLICATION_JSON).content(body("[]"))).andExpect(status().isNoContent());

        mvc.perform(get("/api/users/me/app-data").header("Authorization", a))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$['haruchip.categories.v1']").value("[{\"id\":\"c2\"}]"))
                .andExpect(jsonPath("$['haruchip.plans.v1']").value("[]"));
        mvc.perform(get("/api/users/me/app-data").header("Authorization", b))
                .andExpect(status().isOk()).andExpect(jsonPath("$.length()").value(0));

        mvc.perform(delete("/api/users/me/app-data/" + key).header("Authorization", a)).andExpect(status().isNoContent());
        mvc.perform(get("/api/users/me/app-data").header("Authorization", a))
                .andExpect(jsonPath("$.length()").value(1));
    }

    @Test
    @DisplayName("잘못된 키 400, 900KiB 초과 413, 비로그인 401")
    void guards() throws Exception {
        String a = token("가드");
        mvc.perform(put("/api/users/me/app-data/bad key!").header("Authorization", a)
                .contentType(MediaType.APPLICATION_JSON).content(body("[]"))).andExpect(status().isBadRequest());
        mvc.perform(put("/api/users/me/app-data/haruchip.big.v1").header("Authorization", a)
                        .contentType(MediaType.APPLICATION_JSON).content(body("x".repeat(900 * 1024 + 1))))
                .andExpect(status().isPayloadTooLarge());
        mvc.perform(get("/api/users/me/app-data")).andExpect(status().isUnauthorized());
    }
}
