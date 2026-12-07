package com.haruchip.support;

import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.http.MediaType;
import org.springframework.test.web.servlet.MockMvc;
import org.springframework.test.web.servlet.MvcResult;
import org.springframework.test.web.servlet.request.MockHttpServletRequestBuilder;

import java.util.Map;
import java.util.UUID;

import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;

/** 통합 테스트 공통: 가입해서 토큰 받기 + JSON 요청 헬퍼 */
public abstract class ApiTestSupport {

    @Autowired protected MockMvc mvc;
    @Autowired protected ObjectMapper om;

    public record Account(String id, String token, String nickname, String tag) {
        public String bearer() {
            return "Bearer " + token;
        }
    }

    protected Account signup(String nickname) throws Exception {
        MvcResult r = mvc.perform(post("/api/auth/signup").contentType(MediaType.APPLICATION_JSON)
                .content(om.writeValueAsString(Map.of(
                        "email", UUID.randomUUID().toString().substring(0, 12) + "@t.com", "password", "haruchip123",
                        "nickname", nickname, "serviceTermsAgreed", true, "privacyPolicyAgreed", true)))).andReturn();
        JsonNode b = om.readTree(r.getResponse().getContentAsString());
        return new Account(b.get("user").get("id").asText(), b.get("accessToken").asText(), nickname,
                b.get("user").get("tag").asText());
    }

    protected MockHttpServletRequestBuilder json(MockHttpServletRequestBuilder b, Account who, Object body) throws Exception {
        b.header("Authorization", who.bearer());
        if (body != null) b.contentType(MediaType.APPLICATION_JSON).content(om.writeValueAsString(body));
        return b;
    }

    protected JsonNode read(MvcResult r) throws Exception {
        String s = r.getResponse().getContentAsString();
        return s.isEmpty() ? null : om.readTree(s);
    }
}
