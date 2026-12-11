package com.haruchip.room;

import com.fasterxml.jackson.databind.JsonNode;
import com.haruchip.support.ApiTestSupport;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.boot.test.autoconfigure.web.servlet.AutoConfigureMockMvc;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.transaction.annotation.Transactional;

import java.util.List;
import java.util.Map;

import static org.assertj.core.api.Assertions.assertThat;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.delete;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.patch;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.put;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

@SpringBootTest
@AutoConfigureMockMvc
@Transactional
class RoomIntegrationTest extends ApiTestSupport {

    private JsonNode createRoom(Account host) throws Exception {
        return read(mvc.perform(json(post("/api/rooms"), host, Map.of(
                        "name", "연말 모임", "categoryTag", "친구",
                        "member", Map.of("name", "방장", "icon", "🐻", "colorHex", "#FFE699"))))
                .andExpect(status().isCreated()).andReturn());
    }

    private void join(Account who, String code, String expected) throws Exception {
        mvc.perform(json(post("/api/rooms/join"), who, Map.of("code", code,
                        "member", Map.of("name", who.nickname(), "icon", "🐰", "colorHex", "#DFE7FD"))))
                .andExpect(status().isOk()).andExpect(jsonPath("$.result").value(expected));
    }

    @Test
    @DisplayName("방 생성 → 초대코드 참가 → 가능일/확정/댓글/일정이 멤버 모두에게 보임")
    void fullFlow() throws Exception {
        Account host = signup("방장");
        Account guest = signup("손님");
        JsonNode room = createRoom(host);
        String id = room.get("id").asText();
        String code = room.get("inviteCode").asText();
        assertThat(code).matches("^HC-[A-HJ-NP-Z2-9]{6}$");
        assertThat(room.get("members").get(0).get("isHost").asBoolean()).isTrue();

        join(guest, code.toLowerCase(), "joined");
        join(guest, code, "alreadyMember");

        mvc.perform(json(put("/api/rooms/" + id + "/availability/me"), guest,
                Map.of("dates", Map.of("2026-12-24", List.of(Map.of("start", "19:00", "end", "22:00")), "2026-12-25", List.of()))))
                .andExpect(status().isNoContent());
        mvc.perform(json(put("/api/rooms/" + id + "/confirmed-date"), host, Map.of("date", "2026-12-24")))
                .andExpect(status().isNoContent());
        mvc.perform(json(post("/api/rooms/" + id + "/comments"), guest, Map.of("id", "c1", "content", "좋아요!")))
                .andExpect(jsonPath("$.authorName").value("손님"));
        mvc.perform(json(post("/api/rooms/" + id + "/events"), guest, Map.of(
                        "id", "e1", "title", "케이크 사기", "date", "2026-12-24T00:00:00.000",
                        "isAllDay", true, "participantUids", List.of(host.id(), "999999"), "isSharedGroupEvent", true)))
                .andExpect(jsonPath("$.participantUids.length()").value(1));

        mvc.perform(json(get("/api/rooms"), host, null))
                .andExpect(jsonPath("$.length()").value(1))
                .andExpect(jsonPath("$[0].members.length()").value(2))
                .andExpect(jsonPath("$[0].dates['2026-12-24'][0]").value(guest.id()))
                .andExpect(jsonPath("$[0].confirmedDate").value("2026-12-24"))
                .andExpect(jsonPath("$[0].meetingComments[0].content").value("좋아요!"))
                .andExpect(jsonPath("$[0].events[0].title").value("케이크 사기"))
                .andExpect(jsonPath("$[0].events[0].isAllDay").value(true));
    }

    @Test
    @DisplayName("권한: 비멤버는 방 조회/쓰기 404, 일반 멤버는 확정·코드재발급·삭제 403, 남의 일정 삭제 403")
    void accessControl() throws Exception {
        Account host = signup("주인");
        Account guest = signup("멤버");
        Account outsider = signup("외부인");
        JsonNode room = createRoom(host);
        String id = room.get("id").asText();
        join(guest, room.get("inviteCode").asText(), "joined");

        mvc.perform(json(get("/api/rooms/" + id), outsider, null))
                .andExpect(status().isNotFound()).andExpect(jsonPath("$.code").value("R001"));
        mvc.perform(json(post("/api/rooms/" + id + "/comments"), outsider, Map.of("content", "침입")))
                .andExpect(status().isNotFound());
        mvc.perform(json(get("/api/rooms"), outsider, null)).andExpect(jsonPath("$.length()").value(0));

        mvc.perform(json(put("/api/rooms/" + id + "/confirmed-date"), guest, Map.of("date", "2026-12-24")))
                .andExpect(status().isForbidden()).andExpect(jsonPath("$.code").value("R002"));
        mvc.perform(json(post("/api/rooms/" + id + "/invite-code"), guest, null)).andExpect(status().isForbidden());
        mvc.perform(json(delete("/api/rooms/" + id), guest, null)).andExpect(status().isForbidden());

        mvc.perform(json(post("/api/rooms/" + id + "/events"), host, Map.of("id", "hostEvent", "title", "방장 일정",
                "date", "2026-12-20T00:00:00", "isAllDay", true)));
        mvc.perform(json(delete("/api/rooms/" + id + "/events/hostEvent"), guest, null)).andExpect(status().isForbidden());
        mvc.perform(json(delete("/api/rooms/" + id + "/events/hostEvent"), host, null)).andExpect(status().isNoContent());

        mvc.perform(json(delete("/api/rooms/" + id + "/members/me"), host, null))
                .andExpect(status().isBadRequest()).andExpect(jsonPath("$.code").value("R003"));
        mvc.perform(json(delete("/api/rooms/" + id + "/members/me"), guest, null)).andExpect(status().isNoContent());
        mvc.perform(json(get("/api/rooms/" + id), guest, null)).andExpect(status().isNotFound());
    }

    @Test
    @DisplayName("초대코드: 없는 코드 notFound, 재발급하면 새 코드로 참가, 삭제된 방은 참가 불가")
    void inviteCodes() throws Exception {
        Account host = signup("코드방장");
        Account guest = signup("코드손님");
        JsonNode room = createRoom(host);
        String id = room.get("id").asText();
        join(guest, "HC-NOPE99", "notFound");

        String newCode = read(mvc.perform(json(post("/api/rooms/" + id + "/invite-code"), host, null)).andReturn())
                .get("inviteCode").asText();
        join(guest, newCode, "joined");

        Account late = signup("늦게");
        mvc.perform(json(delete("/api/rooms/" + id), host, null)).andExpect(status().isNoContent());
        join(late, newCode, "notFound");
        mvc.perform(json(get("/api/rooms"), guest, null)).andExpect(jsonPath("$.length()").value(0));
    }

    @Test
    @DisplayName("입력 검증: 잘못된 날짜/시간/색상 400, 방 안 내 프로필 수정")
    void validation() throws Exception {
        Account host = signup("검증방장");
        String id = createRoom(host).get("id").asText();
        mvc.perform(json(put("/api/rooms/" + id + "/availability/me"), host,
                Map.of("dates", Map.of("12/24", List.of())))).andExpect(status().isBadRequest());
        mvc.perform(json(put("/api/rooms/" + id + "/availability/me"), host,
                Map.of("dates", Map.of("2026-12-24", List.of(Map.of("start", "25:00", "end", "26:00")))))).andExpect(status().isBadRequest());
        mvc.perform(json(patch("/api/rooms/" + id), host, Map.of("sharedEventColorHex", "red"))).andExpect(status().isBadRequest());
        mvc.perform(json(post("/api/rooms/" + id + "/events"), host, Map.of("title", "x", "date", "어제")))
                .andExpect(status().isBadRequest());
        mvc.perform(json(patch("/api/rooms/" + id + "/members/me"), host, Map.of("name", "새이름", "colorHex", "#FFDDEE")))
                .andExpect(jsonPath("$.name").value("새이름"));
    }

    @Test
    @DisplayName("송금 정보: 본인 계좌·카카오페이 링크 등록 → 같은 방 멤버에게 보이고, 전부 비우면 삭제")
    void payoutVisibleToMembers() throws Exception {
        Account host = signup("받는사람");
        Account guest = signup("보내는사람");
        JsonNode room = createRoom(host);
        String id = room.get("id").asText();
        join(guest, room.get("inviteCode").asText(), "joined");

        mvc.perform(json(put("/api/rooms/" + id + "/members/me/payout"), host, Map.of(
                        "bankName", " 토스뱅크 ", "accountNumber", "1000-1234-5678", "accountHolder", "받는사람",
                        "kakaoPayLink", "https://qr.kakaopay.com/Ej8abc123")))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.payout.bankName").value("토스뱅크"));

        mvc.perform(json(get("/api/rooms/" + id), guest, null))
                .andExpect(jsonPath("$.members[?(@.uid=='" + host.id() + "')].payout.accountNumber").value("1000-1234-5678"))
                .andExpect(jsonPath("$.members[?(@.uid=='" + host.id() + "')].payout.kakaoPayLink").value("https://qr.kakaopay.com/Ej8abc123"))
                .andExpect(jsonPath("$.members[?(@.uid=='" + guest.id() + "')].payout").doesNotExist());

        mvc.perform(json(put("/api/rooms/" + id + "/members/me/payout"), host, Map.of()))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.payout").doesNotExist());
    }

    @Test
    @DisplayName("송금 정보 검증: 계좌 일부만·이상한 계좌번호·카카오페이 외 링크는 400, 비멤버는 404")
    void payoutValidation() throws Exception {
        Account host = signup("방장");
        Account outsider = signup("외부인");
        String id = createRoom(host).get("id").asText();
        String url = "/api/rooms/" + id + "/members/me/payout";

        mvc.perform(json(put(url), host, Map.of("bankName", "국민", "accountNumber", "123456789")))
                .andExpect(status().isBadRequest());
        mvc.perform(json(put(url), host, Map.of("bankName", "국민", "accountNumber", "12a-456", "accountHolder", "방장")))
                .andExpect(status().isBadRequest());
        mvc.perform(json(put(url), host, Map.of("kakaoPayLink", "https://evil.example.com/qr.kakaopay.com/x")))
                .andExpect(status().isBadRequest());
        mvc.perform(json(put(url), host, Map.of("kakaoPayLink", "http://qr.kakaopay.com/abc")))
                .andExpect(status().isBadRequest());
        mvc.perform(json(put(url), outsider, Map.of("kakaoPayLink", "https://qr.kakaopay.com/abc")))
                .andExpect(status().isNotFound());
    }
}
