package com.haruchip.categoryshare;

import com.fasterxml.jackson.databind.JsonNode;
import com.haruchip.support.ApiTestSupport;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.boot.test.autoconfigure.web.servlet.AutoConfigureMockMvc;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.transaction.annotation.Transactional;

import java.util.HashMap;
import java.util.Map;
import java.util.stream.Stream;

import static org.assertj.core.api.Assertions.assertThat;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.delete;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.put;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

@SpringBootTest
@AutoConfigureMockMvc
@Transactional
class CategoryShareIntegrationTest extends ApiTestSupport {

    private static final String BASE = "/api/category-share-requests";

    private String pairCode(String prefix, Account a, Account b) {
        String[] ids = Stream.of(a.id(), b.id()).sorted().toArray(String[]::new);
        return prefix + "_" + ids[0] + "_" + ids[1];
    }

    private void befriend(Account a, Account b) throws Exception {
        mvc.perform(json(post("/api/friends/requests"), a, Map.of("targetUserId", b.id())));
        mvc.perform(json(post("/api/friends/" + a.id() + "/accept"), b, null));
    }

    private Map<String, Object> coupleBody(Account to, String code) {
        Map<String, Object> m = new HashMap<>();
        m.put("recipientUserId", to.id());
        m.put("categoryKey", "couple");
        m.put("shareScope", "CATEGORY");
        m.put("sourceCategoryId", "cat-1735000000000000-1");
        m.put("sourceCategoryName", "우리 커플");
        m.put("sharedRoomCode", code);
        m.put("snapshotPayload", Map.of("startDate", "2025-03-01"));
        return m;
    }

    private Map<String, Object> tripBody(Account to, String tripId, String code) {
        Map<String, Object> m = new HashMap<>();
        m.put("recipientUserId", to.id());
        m.put("categoryKey", "travel");
        m.put("shareScope", "TRIP");
        m.put("targetTripId", tripId);
        m.put("targetTripTitle", "제주도");
        m.put("sharedRoomCode", code);
        m.put("snapshotPayload", Map.of("id", tripId, "destination", "제주도"));
        return m;
    }

    @Test
    @DisplayName("보내기 → 양쪽 목록(방향 표시) → 수락 → 목록에서 사라짐, 수락 후 공유방 생성 가능")
    void sendListAccept() throws Exception {
        Account a = signup("연동에이");
        Account b = signup("연동비이");
        befriend(a, b);
        String code = pairCode("cat-1735000000000000-1", a, b);

        JsonNode created = read(mvc.perform(json(post(BASE), a, coupleBody(b, code)))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.status").value("PENDING"))
                .andExpect(jsonPath("$.shareScope").value("CATEGORY"))
                .andExpect(jsonPath("$.sharedRoomCode").value(code))
                .andExpect(jsonPath("$.direction").value("outgoing"))
                .andExpect(jsonPath("$.toUser.id").value(b.id()))
                .andReturn());
        String id = created.get("id").asText();
        assertThat(id).startsWith("csr_");

        mvc.perform(json(get(BASE), b, null)).andExpect(status().isOk())
                .andExpect(jsonPath("$[0].id").value(id))
                .andExpect(jsonPath("$[0].direction").value("incoming"))
                .andExpect(jsonPath("$[0].fromUser.id").value(a.id()))
                .andExpect(jsonPath("$[0].fromUser.tag").value(a.tag()))
                .andExpect(jsonPath("$[0].snapshotPayload.startDate").value("2025-03-01"));
        mvc.perform(json(get(BASE), a, null)).andExpect(jsonPath("$[0].direction").value("outgoing"));

        // 보낸 사람은 수락 불가, 받은 사람이 수락
        mvc.perform(json(post(BASE + "/" + id + "/accept"), a, null)).andExpect(status().isNotFound());
        mvc.perform(json(post(BASE + "/" + id + "/accept"), b, null)).andExpect(status().isOk())
                .andExpect(jsonPath("$.status").value("ACCEPTED"));
        mvc.perform(json(post(BASE + "/" + id + "/accept"), b, null)).andExpect(status().isNotFound()); // 한 번만
        mvc.perform(json(get(BASE), b, null)).andExpect(jsonPath("$.length()").value(0));

        // 앱이 수락 후 들어가는 공유방 (카테고리 인스턴스 ID 코드)
        mvc.perform(json(post("/api/shared-rooms/" + code + "/join"), b, Map.of("type", "CATEGORY_PARTNER", "partnerUserId", a.id())))
                .andExpect(status().isOk()).andExpect(jsonPath("$.roomCode").value(code));
        mvc.perform(json(get("/api/shared-rooms/" + code), a, null)).andExpect(status().isOk());
    }

    @Test
    @DisplayName("여행 1건: travel_trip_ 코드로 요청·수락·공유방 읽기/쓰기, 제3자 접근 불가")
    void travelTrip() throws Exception {
        Account a = signup("여행에이");
        Account b = signup("여행비이");
        Account c = signup("여행제삼");
        befriend(a, b);
        String code = pairCode("travel_trip_trip-1735000000000", a, b);

        String id = read(mvc.perform(json(post(BASE), a, tripBody(b, "trip-1735000000000", code)))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.shareScope").value("TRIP"))
                .andExpect(jsonPath("$.targetTripId").value("trip-1735000000000"))
                .andReturn()).get("id").asText();
        mvc.perform(json(post(BASE + "/" + id + "/accept"), b, null)).andExpect(status().isOk());

        mvc.perform(json(post("/api/shared-rooms/" + code + "/join"), b, Map.of("type", "CATEGORY_PARTNER", "partnerUserId", a.id())))
                .andExpect(status().isOk());
        mvc.perform(json(put("/api/shared-rooms/" + code + "/payload"), a,
                Map.of("payload", Map.of("sharedTrip", Map.of("destination", "제주도 2박")))))
                .andExpect(status().isOk());
        mvc.perform(json(get("/api/shared-rooms/" + code), b, null))
                .andExpect(jsonPath("$.payload.sharedTrip.destination").value("제주도 2박"));
        mvc.perform(json(get("/api/shared-rooms/" + code), c, null)).andExpect(status().isNotFound());
    }

    @Test
    @DisplayName("친구가 아니면 403, 여행인데 CATEGORY 코드/범위면 400, 남의 쌍 코드면 400")
    void validation() throws Exception {
        Account a = signup("검증에이");
        Account b = signup("검증비이");
        Account c = signup("검증씨이");
        mvc.perform(json(post(BASE), a, coupleBody(b, pairCode("couple", a, b))))
                .andExpect(status().isForbidden());
        befriend(a, b);

        // 여행인데 카테고리 전체 코드
        mvc.perform(json(post(BASE), a, tripBody(b, "trip-1", pairCode("travel", a, b))))
                .andExpect(status().isBadRequest());
        // 여행 1건인데 tripId 없음
        Map<String, Object> noTrip = tripBody(b, "trip-1", pairCode("travel_trip_trip-1", a, b));
        noTrip.remove("targetTripId");
        mvc.perform(json(post(BASE), a, noTrip)).andExpect(status().isBadRequest());
        // 커플인데 TRIP 범위
        Map<String, Object> wrongScope = coupleBody(b, pairCode("couple", a, b));
        wrongScope.put("shareScope", "TRIP");
        mvc.perform(json(post(BASE), a, wrongScope)).andExpect(status().isBadRequest());
        // 지원하지 않는 카테고리
        Map<String, Object> exam = coupleBody(b, pairCode("exam", a, b));
        exam.put("categoryKey", "exam");
        mvc.perform(json(post(BASE), a, exam)).andExpect(status().isBadRequest());
        // 코드가 a·b 쌍이 아님 (a·c)
        mvc.perform(json(post(BASE), a, coupleBody(b, pairCode("couple", a, c))))
                .andExpect(status().isBadRequest());
        // 자기 자신
        mvc.perform(json(post(BASE), a, coupleBody(a, pairCode("couple", a, b))))
                .andExpect(status().isBadRequest());
    }

    @Test
    @DisplayName("같은 요청 재전송은 기존 요청 반환, 취소는 보낸 사람만, 거절은 받은 사람만")
    void duplicateCancelReject() throws Exception {
        Account a = signup("취소에이");
        Account b = signup("취소비이");
        befriend(a, b);
        String code = pairCode("wedding", a, b);
        Map<String, Object> body = coupleBody(b, code);
        body.put("categoryKey", "wedding");

        String id1 = read(mvc.perform(json(post(BASE), a, body)).andReturn()).get("id").asText();
        String id2 = read(mvc.perform(json(post(BASE), a, body)).andReturn()).get("id").asText();
        assertThat(id2).isEqualTo(id1);

        mvc.perform(json(delete(BASE + "/" + id1), b, null)).andExpect(status().isNotFound());
        mvc.perform(json(delete(BASE + "/" + id1), a, null)).andExpect(status().isNoContent());
        mvc.perform(json(get(BASE), b, null)).andExpect(jsonPath("$.length()").value(0));

        String id3 = read(mvc.perform(json(post(BASE), a, body)).andReturn()).get("id").asText();
        assertThat(id3).isNotEqualTo(id1);
        mvc.perform(json(post(BASE + "/" + id3 + "/reject"), a, null)).andExpect(status().isNotFound());
        mvc.perform(json(post(BASE + "/" + id3 + "/reject"), b, null)).andExpect(status().isNoContent());
        mvc.perform(json(post(BASE + "/" + id3 + "/accept"), b, null)).andExpect(status().isNotFound());
    }

    @Test
    @DisplayName("친구 삭제하면 대기 요청이 취소되고, 이미 받은 요청도 수락할 수 없다")
    void unfriendCancelsPending() throws Exception {
        Account a = signup("삭제에이");
        Account b = signup("삭제비이");
        befriend(a, b);
        Map<String, Object> body = coupleBody(b, pairCode("military", a, b));
        body.put("categoryKey", "military");
        String id = read(mvc.perform(json(post(BASE), a, body)).andReturn()).get("id").asText();

        mvc.perform(json(delete("/api/friends/" + a.id()), b, null)).andExpect(status().isNoContent());
        mvc.perform(json(get(BASE), b, null)).andExpect(jsonPath("$.length()").value(0));
        mvc.perform(json(post(BASE + "/" + id + "/accept"), b, null)).andExpect(status().isNotFound());
    }

    @Test
    @DisplayName("로그인 없이 호출하면 401")
    void requiresLogin() throws Exception {
        mvc.perform(get(BASE)).andExpect(status().isUnauthorized());
    }
}
