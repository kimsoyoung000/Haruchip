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

    /** 두 사람이 이미 친구일 때, 카테고리 연동 요청을 보내고 상대가 수락한 상태로 만든다 (공유방 생성 전제 조건) */
    protected void acceptedShare(Account from, Account to, String categoryKey, String sourceCategoryId, String roomCode) throws Exception {
        java.util.Map<String, Object> body = new java.util.HashMap<>();
        body.put("recipientUserId", to.id());
        body.put("categoryKey", categoryKey);
        body.put("shareScope", "CATEGORY");
        if (sourceCategoryId != null) body.put("sourceCategoryId", sourceCategoryId);
        body.put("sharedRoomCode", roomCode);
        String id = read(mvc.perform(json(post("/api/category-share-requests"), from, body)).andReturn()).get("id").asText();
        mvc.perform(json(post("/api/category-share-requests/" + id + "/accept"), to, null));
    }
}
