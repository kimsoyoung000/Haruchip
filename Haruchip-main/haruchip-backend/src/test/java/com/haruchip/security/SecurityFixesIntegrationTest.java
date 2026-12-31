package com.haruchip.security;

import com.fasterxml.jackson.databind.JsonNode;
import com.haruchip.support.ApiTestSupport;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.boot.test.autoconfigure.web.servlet.AutoConfigureMockMvc;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.http.MediaType;

import java.util.Map;
import java.util.UUID;
import java.util.stream.Stream;

import static org.assertj.core.api.Assertions.assertThat;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.delete;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.patch;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.put;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

/**
 * 보안 리뷰(2026-12-01) 수정 항목 회귀 테스트 — docs/security-review-2026-12-01.md 의 Given/When/Then.
 * 일부러 @Transactional 을 붙이지 않는다: 탈퇴·폐기처럼 커밋돼야 의미 있는 동작을 실제 서버처럼 검증하려고.
 */
@SpringBootTest
@AutoConfigureMockMvc
class SecurityFixesIntegrationTest extends ApiTestSupport {

    private void befriend(Account a, Account b) throws Exception {
        mvc.perform(json(post("/api/friends/requests"), a, Map.of("targetUserId", b.id())));
        mvc.perform(json(post("/api/friends/" + a.id() + "/accept"), b, null));
    }

    private String pairCode(Account a, Account b) {
        String[] ids = Stream.of(a.id(), b.id()).sorted().toArray(String[]::new);
        return "couple_" + ids[0] + "_" + ids[1];
    }

    private JsonNode room(Account host) throws Exception {
        return read(mvc.perform(json(post("/api/rooms"), host,
                Map.of("name", "보안방", "member", Map.of("name", host.nickname())))).andReturn());
    }

    private void join(Account who, String code) throws Exception {
        mvc.perform(json(post("/api/rooms/join"), who, Map.of("code", code, "member", Map.of("name", who.nickname()))))
                .andExpect(jsonPath("$.result").value("joined"));
    }

    @Test
    @DisplayName("H-1: 차단하면 전 파트너는 커플 공유방을 읽지도 쓰지도 못한다")
    void blockRevokesPartnerRoom() throws Exception {
        Account a = signup("파트너에이");
        Account c = signup("파트너씨");
        befriend(a, c);
        String code = pairCode(a, c);
        acceptedShare(a, c, "couple", null, code);
        mvc.perform(json(post("/api/shared-rooms/" + code + "/join"), a, Map.of("type", "CATEGORY_PARTNER", "partnerUserId", c.id())))
                .andExpect(status().isOk());
        mvc.perform(json(put("/api/shared-rooms/" + code + "/payload"), a, Map.of("payload", Map.of("memo", "비밀"))));

        mvc.perform(json(post("/api/friends/" + c.id() + "/block"), a, null)).andExpect(status().isOk());

        mvc.perform(json(get("/api/shared-rooms/" + code), c, null)).andExpect(status().isNotFound());
        mvc.perform(json(put("/api/shared-rooms/" + code + "/payload"), c, Map.of("payload", Map.of("memo", "변조"))))
                .andExpect(status().isNotFound());
        mvc.perform(json(get("/api/shared-rooms/" + code), a, null))
                .andExpect(status().isOk()).andExpect(jsonPath("$.payload.memo").value("비밀"));
    }

    @Test
    @DisplayName("H-1: 친구 삭제해도 상대는 공유방에서 빠진다")
    void unfriendRevokesPartnerRoom() throws Exception {
        Account a = signup("삭제에이");
        Account c = signup("삭제씨");
        befriend(a, c);
        String code = pairCode(a, c);
        mvc.perform(json(post("/api/shared-rooms/" + code + "/join"), a, Map.of("type", "CATEGORY_PARTNER", "partnerUserId", c.id())));
        mvc.perform(json(delete("/api/friends/" + c.id()), a, null)).andExpect(status().isNoContent());
        mvc.perform(json(get("/api/shared-rooms/" + code), c, null)).andExpect(status().isNotFound());
    }

    @Test
    @DisplayName("M-1: 탈퇴 직후 남은 access 토큰으로 방 조회·댓글 불가, 방장이면 다음 멤버에게 위임")
    void withdrawnTokenRejectedAndRoomsCleaned() throws Exception {
        Account host = signup("탈퇴방장");
        Account member = signup("남는멤버");
        JsonNode r = room(host);
        join(member, r.get("inviteCode").asText());
        String roomId = r.get("id").asText();

        mvc.perform(json(delete("/api/users/me"), host, null)).andExpect(status().isNoContent());

        mvc.perform(json(get("/api/rooms"), host, null)).andExpect(status().isUnauthorized()).andExpect(jsonPath("$.code").value("A003"));
        mvc.perform(json(post("/api/rooms/" + roomId + "/comments"), host, Map.of("content", "유령 글"))).andExpect(status().isUnauthorized());
        mvc.perform(json(get("/api/friends"), host, null)).andExpect(status().isUnauthorized());

        mvc.perform(json(get("/api/rooms/" + roomId), member, null))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.members.length()").value(1))
                .andExpect(jsonPath("$.hostUid").value(member.id()))
                .andExpect(jsonPath("$.members[0].isHost").value(true));
    }

    @Test
    @DisplayName("M-2: 1글자 검색은 빈 결과")
    void searchNeedsTwoChars() throws Exception {
        Account a = signup("검색요청");
        signup("가나다라");
        mvc.perform(json(get("/api/users/search?q=가"), a, null)).andExpect(jsonPath("$.length()").value(0));
        mvc.perform(json(get("/api/users/search?q=가나"), a, null)).andExpect(jsonPath("$.length()").value(1));
    }

    @Test
    @DisplayName("M-4: 같은 사용자의 refresh 토큰은 최대 10개 — 11번째 로그인 시 가장 오래된 토큰 폐기")
    void refreshTokenCap() throws Exception {
        String email = "cap-" + UUID.randomUUID().toString().substring(0, 8) + "@t.com";
        String first = read(mvc.perform(post("/api/auth/signup").contentType(MediaType.APPLICATION_JSON)
                .content(om.writeValueAsString(Map.of("email", email, "password", "haruchip123", "nickname", "토큰상한",
                        "serviceTermsAgreed", true, "privacyPolicyAgreed", true)))).andReturn()).get("refreshToken").asText();
        for (int i = 0; i < 10; i++) {
            mvc.perform(post("/api/auth/login").contentType(MediaType.APPLICATION_JSON)
                    .content(om.writeValueAsString(Map.of("email", email, "password", "haruchip123")))).andExpect(status().isOk());
        }
        mvc.perform(post("/api/auth/refresh").contentType(MediaType.APPLICATION_JSON)
                .content(om.writeValueAsString(Map.of("refreshToken", first)))).andExpect(status().isUnauthorized());
    }

    @Test
    @DisplayName("M-8: 방장 강퇴·부방장 지정·방장 위임·초대코드 폐기, 권한 없는 사람은 403")
    void roomMemberManagement() throws Exception {
        Account host = signup("관리방장");
        Account sub = signup("부방장");
        Account bad = signup("유출코드");
        JsonNode r = room(host);
        String id = r.get("id").asText();
        String code = r.get("inviteCode").asText();
        join(sub, code);
        join(bad, code);

        mvc.perform(json(delete("/api/rooms/" + id + "/members/" + host.id()), bad, null)).andExpect(status().isForbidden());
        mvc.perform(json(put("/api/rooms/" + id + "/members/" + sub.id() + "/role"), host, Map.of("role", "SUB_HOST")))
                .andExpect(jsonPath("$.isCoHost").value(true));
        // 부방장은 일반 멤버를 내보낼 수 있지만 방장은 못 내보낸다
        mvc.perform(json(delete("/api/rooms/" + id + "/members/" + host.id()), sub, null))
                .andExpect(status().isForbidden()).andExpect(jsonPath("$.code").value("R006"));
        mvc.perform(json(delete("/api/rooms/" + id + "/members/" + bad.id()), sub, null)).andExpect(status().isNoContent());
        mvc.perform(json(get("/api/rooms/" + id), bad, null)).andExpect(status().isNotFound());

        // 유출된 코드 폐기 → 그 코드로는 더 못 들어온다
        mvc.perform(json(delete("/api/rooms/" + id + "/invite-code"), host, null)).andExpect(status().isNoContent());
        mvc.perform(json(post("/api/rooms/join"), bad, Map.of("code", code, "member", Map.of("name", "재진입"))))
                .andExpect(jsonPath("$.result").value("expired"));

        // 재발급하면 이전 코드는 즉시 무효
        String c2 = read(mvc.perform(json(post("/api/rooms/" + id + "/invite-code"), host, null)).andReturn()).get("inviteCode").asText();
        String c3 = read(mvc.perform(json(post("/api/rooms/" + id + "/invite-code"), host, null)).andReturn()).get("inviteCode").asText();
        assertThat(c3).isNotEqualTo(c2);
        mvc.perform(json(post("/api/rooms/join"), bad, Map.of("code", c2, "member", Map.of("name", "x"))))
                .andExpect(jsonPath("$.result").value("expired"));

        mvc.perform(json(post("/api/rooms/" + id + "/host"), sub, Map.of("newHostUid", sub.id()))).andExpect(status().isForbidden());
        mvc.perform(json(post("/api/rooms/" + id + "/host"), host, Map.of("newHostUid", sub.id()))).andExpect(status().isNoContent());
        mvc.perform(json(get("/api/rooms/" + id), host, null)).andExpect(jsonPath("$.hostUid").value(sub.id()));
    }

    @Test
    @DisplayName("M-8: 군대 공유방은 만든 사람만 멤버를 내보낼 수 있다")
    void militaryOwnerKick() throws Exception {
        Account owner = signup("군대주인");
        Account leaked = signup("유출참가");
        String code = "MIL-" + UUID.randomUUID().toString().substring(0, 4).toUpperCase() + "-KICK";
        mvc.perform(json(post("/api/shared-rooms/" + code + "/join"), owner, Map.of("type", "MILITARY")));
        mvc.perform(json(post("/api/shared-rooms/" + code + "/join"), leaked, Map.of("type", "MILITARY")));
        mvc.perform(json(delete("/api/shared-rooms/" + code + "/members/" + owner.id()), leaked, null)).andExpect(status().isForbidden());
        mvc.perform(json(delete("/api/shared-rooms/" + code + "/members/" + leaked.id()), owner, null)).andExpect(status().isNoContent());
        mvc.perform(json(get("/api/shared-rooms/" + code), leaked, null)).andExpect(status().isNotFound());
    }

    @Test
    @DisplayName("L-1: X-Forwarded-For 를 위조해도 로그인 기록에는 실제 접속 IP")
    void xffIgnored() throws Exception {
        Account a = signup("아이피");
        mvc.perform(post("/api/auth/login").header("X-Forwarded-For", "6.6.6.6").contentType(MediaType.APPLICATION_JSON)
                .content(om.writeValueAsString(Map.of("email", "nobody-" + UUID.randomUUID() + "@t.com", "password", "wrongpass1"))));
        mvc.perform(json(get("/api/users/me/login-history"), a, null))
                .andExpect(jsonPath("$[0].ipAddress").value("127.0.0.1"));
    }

    @Test
    @DisplayName("L-2: 닉네임 금칙어/예약어는 서버에서도 거부")
    void forbiddenNickname() throws Exception {
        Account a = signup("평범한닉");
        mvc.perform(json(patch("/api/users/me"), a, Map.of("nickname", "하루칩운영자")))
                .andExpect(status().isBadRequest()).andExpect(jsonPath("$.code").value("U007"));
        mvc.perform(post("/api/auth/signup").contentType(MediaType.APPLICATION_JSON)
                        .content(om.writeValueAsString(Map.of("email", UUID.randomUUID() + "@t.com", "password", "haruchip123",
                                "nickname", "ADMIN짱", "serviceTermsAgreed", true, "privacyPolicyAgreed", true))))
                .andExpect(status().isBadRequest()).andExpect(jsonPath("$.code").value("U007"));
    }

    @Test
    @DisplayName("L-3: 72바이트 넘는 한글 비밀번호는 password 필드 사유와 함께 400")
    void longKoreanPassword() throws Exception {
        mvc.perform(post("/api/auth/signup").contentType(MediaType.APPLICATION_JSON)
                        .content(om.writeValueAsString(Map.of("email", UUID.randomUUID() + "@t.com",
                                "password", "가".repeat(30) + "a1", "nickname", "긴비번",
                                "serviceTermsAgreed", true, "privacyPolicyAgreed", true))))
                .andExpect(status().isBadRequest())
                .andExpect(jsonPath("$.errors[0].field").value("passwordWithinByteLimit"))
                .andExpect(jsonPath("$.errors[0].reason").value(org.hamcrest.Matchers.containsString("24자")));
    }
}
