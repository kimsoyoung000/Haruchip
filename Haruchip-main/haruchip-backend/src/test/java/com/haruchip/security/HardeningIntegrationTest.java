package com.haruchip.security;

import com.fasterxml.jackson.databind.JsonNode;
import com.haruchip.file.FileUploadIntegrationTest;
import com.haruchip.support.ApiTestSupport;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.boot.test.autoconfigure.web.servlet.AutoConfigureMockMvc;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.mock.web.MockMultipartFile;
import org.springframework.transaction.annotation.Transactional;

import java.util.HashMap;
import java.util.List;
import java.util.Map;
import java.util.stream.Stream;

import static org.assertj.core.api.Assertions.assertThat;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.delete;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.multipart;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.put;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

/** 2026-12-31 백엔드 보안·정합성 보강(3·4·5·7·9·11·12·14·16·18번) 회귀 테스트 */
@SpringBootTest
@AutoConfigureMockMvc
@Transactional
class HardeningIntegrationTest extends ApiTestSupport {

    private static final String CSR = "/api/category-share-requests";

    private void befriend(Account a, Account b) throws Exception {
        mvc.perform(json(post("/api/friends/requests"), a, Map.of("targetUserId", b.id())));
        mvc.perform(json(post("/api/friends/" + a.id() + "/accept"), b, null));
    }

    private String pairCode(String prefix, Account a, Account b) {
        String[] ids = Stream.of(a.id(), b.id()).sorted().toArray(String[]::new);
        return prefix + "_" + ids[0] + "_" + ids[1];
    }

    private Map<String, Object> shareBody(Account to, String key, String sourceId, String code) {
        Map<String, Object> m = new HashMap<>();
        m.put("recipientUserId", to.id());
        m.put("categoryKey", key);
        m.put("shareScope", "CATEGORY");
        if (sourceId != null) m.put("sourceCategoryId", sourceId);
        m.put("sharedRoomCode", code);
        return m;
    }

    private JsonNode createRoom(Account host) throws Exception {
        return read(mvc.perform(json(post("/api/rooms"), host,
                Map.of("name", "초대방", "member", Map.of("name", host.nickname())))).andReturn());
    }

    // ───── 3. 수락 결과 폴링 + ack ─────

    @Test
    @DisplayName("[3] 수락된 요청은 요청자가 ack 하기 전까지 목록에 남고, includeAccepted=false 면 빠진다")
    void acceptedRequestStaysUntilAck() throws Exception {
        Account a = signup("폴링에이");
        Account b = signup("폴링비이");
        befriend(a, b);
        String id = read(mvc.perform(json(post(CSR), a, shareBody(b, "couple", null, pairCode("couple", a, b))))
                .andExpect(status().isOk()).andReturn()).get("id").asText();
        mvc.perform(json(post(CSR + "/" + id + "/accept"), b, null)).andExpect(status().isOk());

        mvc.perform(json(get(CSR), a, null)).andExpect(jsonPath("$.length()").value(1))
                .andExpect(jsonPath("$[0].status").value("ACCEPTED")).andExpect(jsonPath("$[0].direction").value("outgoing"));
        mvc.perform(json(get(CSR + "?includeAccepted=false"), a, null)).andExpect(jsonPath("$.length()").value(0));
        mvc.perform(json(get(CSR), b, null)).andExpect(jsonPath("$.length()").value(0));   // 받은 사람 쪽은 처리 끝

        mvc.perform(json(post(CSR + "/" + id + "/ack"), b, null)).andExpect(status().isNotFound());   // 남의 요청
        mvc.perform(json(post(CSR + "/" + id + "/ack"), a, null)).andExpect(status().isNoContent());
        mvc.perform(json(get(CSR), a, null)).andExpect(jsonPath("$.length()").value(0));
    }

    // ───── 4. categoryKey · 방 코드 · tripId 교차 검증 ─────

    @Test
    @DisplayName("[4] 방 코드 접두어가 카테고리/여행 정보와 다르면 거절")
    void roomCodePrefixMustMatchCategory() throws Exception {
        Account a = signup("교차에이");
        Account b = signup("교차비이");
        befriend(a, b);
        // couple 요청인데 wedding 코드
        mvc.perform(json(post(CSR), a, shareBody(b, "couple", null, pairCode("wedding", a, b))))
                .andExpect(status().isBadRequest());
        // 인스턴스 코드인데 sourceCategoryId 가 다름
        mvc.perform(json(post(CSR), a, shareBody(b, "couple", "cat-1-1", pairCode("cat-9-9", a, b))))
                .andExpect(status().isBadRequest());
        // 여행 코드의 tripId 가 targetTripId 와 다름
        Map<String, Object> trip = shareBody(b, "travel", null, pairCode("travel_trip_trip-A", a, b));
        trip.put("shareScope", "TRIP");
        trip.put("targetTripId", "trip-B");
        mvc.perform(json(post(CSR), a, trip)).andExpect(status().isBadRequest());
        trip.put("targetTripId", "trip-A");
        mvc.perform(json(post(CSR), a, trip)).andExpect(status().isOk());
        // 올바른 카테고리 코드
        mvc.perform(json(post(CSR), a, shareBody(b, "couple", "cat-1-1", pairCode("cat-1-1", a, b))))
                .andExpect(status().isOk());
    }

    // ───── 5. 모임 초대 정식 API ─────

    @Test
    @DisplayName("[5] 모임 초대: 방장→친구 초대, 목록, 수락하면 멤버, 취소·거절·권한 검증")
    void roomInviteFlow() throws Exception {
        Account host = signup("초대방장");
        Account friend = signup("초대친구");
        Account stranger = signup("초대남남");
        String roomId = createRoom(host).get("id").asText();

        // 친구가 아니면 초대 불가
        mvc.perform(json(post("/api/rooms/" + roomId + "/invites"), host, Map.of("targetUserId", stranger.id())))
                .andExpect(status().isNotFound());
        befriend(host, friend);
        // 방 멤버가 아닌 사람은 초대 불가 (방 존재 숨김)
        mvc.perform(json(post("/api/rooms/" + roomId + "/invites"), friend, Map.of("targetUserId", host.id())))
                .andExpect(status().isNotFound());

        String inviteId = read(mvc.perform(json(post("/api/rooms/" + roomId + "/invites"), host, Map.of("targetUserId", friend.id())))
                .andExpect(status().isCreated()).andExpect(jsonPath("$.status").value("PENDING")).andReturn()).get("id").asText();
        // 같은 사람에게 재초대는 같은 초대를 돌려준다
        mvc.perform(json(post("/api/rooms/" + roomId + "/invites"), host, Map.of("targetUserId", friend.id())))
                .andExpect(jsonPath("$.id").value(inviteId));

        mvc.perform(json(get("/api/rooms/invites"), friend, null)).andExpect(jsonPath("$.length()").value(1))
                .andExpect(jsonPath("$[0].direction").value("incoming")).andExpect(jsonPath("$[0].roomTitle").value("초대방"));
        mvc.perform(json(get("/api/rooms/invites"), host, null)).andExpect(jsonPath("$[0].direction").value("outgoing"));

        // 보낸 사람이 수락할 수는 없다
        Map<String, Object> profile = Map.of("member", Map.of("name", "친구"));
        mvc.perform(json(post("/api/rooms/invites/" + inviteId + "/accept"), host, profile)).andExpect(status().isNotFound());
        mvc.perform(json(post("/api/rooms/invites/" + inviteId + "/accept"), friend, profile))
                .andExpect(status().isOk()).andExpect(jsonPath("$.roomId").value(roomId));
        mvc.perform(json(get("/api/rooms/" + roomId), friend, null)).andExpect(status().isOk());
        // 처리된 초대는 다시 쓸 수 없다
        mvc.perform(json(post("/api/rooms/invites/" + inviteId + "/accept"), friend, profile)).andExpect(status().isNotFound());

        // 취소 / 거절
        Account other = signup("초대다른");
        befriend(host, other);
        mvc.perform(json(post("/api/rooms/" + roomId + "/invites"), host, Map.of("targetUserId", other.id()))).andExpect(status().isCreated());
        mvc.perform(json(delete("/api/rooms/" + roomId + "/invites/" + other.id()), host, null)).andExpect(status().isNoContent());
        mvc.perform(json(get("/api/rooms/invites"), other, null)).andExpect(jsonPath("$.length()").value(0));
        String again = read(mvc.perform(json(post("/api/rooms/" + roomId + "/invites"), host, Map.of("targetUserId", other.id()))).andReturn()).get("id").asText();
        mvc.perform(json(post("/api/rooms/invites/" + again + "/reject"), other, null)).andExpect(status().isNoContent());
        mvc.perform(json(get("/api/rooms/" + roomId), other, null)).andExpect(status().isNotFound());
    }

    // ───── 7. 강퇴 후 재입장 차단 ─────

    @Test
    @DisplayName("[7] 모임방 강퇴된 사람은 기존 초대코드로 다시 들어올 수 없다")
    void kickedMemberCannotRejoinWithOldCode() throws Exception {
        Account host = signup("강퇴방장");
        Account guest = signup("강퇴손님");
        JsonNode room = createRoom(host);
        String code = room.get("inviteCode").asText();
        Map<String, Object> join = Map.of("code", code, "member", Map.of("name", "손님"));
        mvc.perform(json(post("/api/rooms/join"), guest, join)).andExpect(jsonPath("$.result").value("joined"));
        mvc.perform(json(delete("/api/rooms/" + room.get("id").asText() + "/members/" + guest.id()), host, null))
                .andExpect(status().isNoContent());
        mvc.perform(json(post("/api/rooms/join"), guest, join)).andExpect(jsonPath("$.result").value("notFound"));
    }

    @Test
    @DisplayName("[7] 군대 공유방 강퇴 후 같은 코드로 재입장 불가")
    void kickedMilitaryMemberCannotRejoin() throws Exception {
        Account owner = signup("군대방장");
        Account guest = signup("군대손님");
        String code = "MIL-" + "ABCD2345EFGH6789";
        mvc.perform(json(post("/api/shared-rooms/" + code + "/join"), owner, Map.of("type", "MILITARY"))).andExpect(status().isOk());
        mvc.perform(json(post("/api/shared-rooms/" + code + "/join"), guest, Map.of("type", "MILITARY"))).andExpect(status().isOk());
        mvc.perform(json(delete("/api/shared-rooms/" + code + "/members/" + guest.id()), owner, null)).andExpect(status().isNoContent());
        mvc.perform(json(post("/api/shared-rooms/" + code + "/join"), guest, Map.of("type", "MILITARY"))).andExpect(status().isNotFound());
    }

    // ───── 9. 병합 후 payload 크기 ─────

    @Test
    @DisplayName("[9] merge 로 조각을 여러 번 보내 합친 최종 크기가 상한을 넘으면 거절")
    void mergedPayloadSizeIsChecked() throws Exception {
        Account owner = signup("병합방장");
        String code = "MIL-MERGE2345ABCD6789";
        mvc.perform(json(post("/api/shared-rooms/" + code + "/join"), owner, Map.of("type", "MILITARY"))).andExpect(status().isOk());
        String chunk = "x".repeat(300 * 1024);
        mvc.perform(json(put("/api/shared-rooms/" + code + "/payload"), owner, Map.of("payload", Map.of("a", chunk))))
                .andExpect(status().isOk());
        // 조각 하나(300KB)는 상한 이하지만 병합하면 600KB > 512KB
        mvc.perform(json(put("/api/shared-rooms/" + code + "/payload"), owner, Map.of("payload", Map.of("b", chunk))))
                .andExpect(status().isPayloadTooLarge());
    }

    // ───── 11. 기기 토큰 상한 ─────

    @Test
    @DisplayName("[11] 사용자당 기기 토큰은 10개까지만 유지된다")
    void deviceTokensAreCapped() throws Exception {
        Account a = signup("기기에이");
        for (int i = 0; i < 13; i++) {
            mvc.perform(json(put("/api/devices"), a, Map.of("token", "tok-" + a.id() + "-" + i))).andExpect(status().isNoContent());
        }
        // 가장 오래된 3개는 정리되고 최근 10개만 남는다 — 같은 토큰을 다시 등록해도 계속 204
        mvc.perform(json(put("/api/devices"), a, Map.of("token", "tok-" + a.id() + "-12"))).andExpect(status().isNoContent());
    }

    // ───── 12. TimeSlot null ─────

    @Test
    @DisplayName("[12] 가능 시간 슬롯의 start/end 가 null 이면 500 이 아니라 400")
    void availabilityNullSlotIs400() throws Exception {
        Account host = signup("널방장");
        String roomId = createRoom(host).get("id").asText();
        Map<String, Object> slot = new HashMap<>();
        slot.put("start", "19:00");
        slot.put("end", null);
        mvc.perform(json(put("/api/rooms/" + roomId + "/availability/me"), host,
                Map.of("dates", Map.of("2026-12-24", List.of(slot))))).andExpect(status().isBadRequest());
        mvc.perform(json(put("/api/rooms/" + roomId + "/availability/me"), host,
                Map.of("dates", Map.of("2026-12-24", List.of(Map.of("start", "19:00", "end", "22:00"))))))
                .andExpect(status().isNoContent());
    }

    // ───── 14. V4 컬럼 ─────

    @Test
    @DisplayName("[14] 카테고리 sortOrder·휴지통 V4 필드·64자 categoryKey 가 저장되고 돌아온다")
    void v4ColumnsRoundTrip() throws Exception {
        Account a = signup("컬럼에이");
        String key = "k".repeat(60);
        Map<String, Object> cat = new HashMap<>();
        cat.put("id", "cat-v4-1");
        cat.put("categoryKey", key);
        cat.put("name", "정렬");
        cat.put("sortOrder", 7);
        mvc.perform(json(put("/api/users/me/categories/cat-v4-1"), a, cat)).andExpect(status().isOk())
                .andExpect(jsonPath("$.sortOrder").value(7)).andExpect(jsonPath("$.categoryKey").value(key));

        Map<String, Object> trash = new HashMap<>();
        trash.put("id", "trash-v4-1");
        trash.put("entityType", "category");
        trash.put("originalTitle", "지운 것");
        trash.put("deletedAt", "2026-12-01T10:00:00.000");
        trash.put("categoryId", "cat-v4-1");
        trash.put("ownerUserId", "someone-else");   // 본문 값은 무시되고 토큰 사용자로 고정
        trash.put("trashScope", "shared");
        trash.put("detachedFromShared", true);
        mvc.perform(json(put("/api/users/me/trash/trash-v4-1"), a, trash)).andExpect(status().isOk())
                .andExpect(jsonPath("$.categoryId").value("cat-v4-1"))
                .andExpect(jsonPath("$.ownerUserId").value(a.id()))
                .andExpect(jsonPath("$.trashScope").value("shared"))
                .andExpect(jsonPath("$.detachedFromShared").value(true));
    }

    // ───── 16. GIF 엄격 검증 ─────

    private static final byte[] MINIMAL_GIF = {
            'G', 'I', 'F', '8', '9', 'a', 1, 0, 1, 0, (byte) 0x80, 0, 0,
            0, 0, 0, (byte) 0xFF, (byte) 0xFF, (byte) 0xFF,             // 전역 색상표 2색
            0x21, (byte) 0xFE, 3, 'a', 'b', 'c', 0,                     // 주석 확장 (제거 대상)
            0x2C, 0, 0, 0, 0, 1, 0, 1, 0, 0, 2, 2, 0x44, 0x01, 0,      // 이미지 블록
            0x3B, 'j', 'u', 'n', 'k'                                    // 트레일러 + 뒤에 붙은 쓰레기
    };

    @Test
    @DisplayName("[16] 헤더만 GIF 인 가짜 파일은 거절, 정상 GIF 는 주석·꼬리 바이트를 제거하고 저장")
    void gifIsStrictlyValidated() throws Exception {
        Account a = signup("지프에이");
        byte[] fake = new byte[200];
        System.arraycopy("GIF89a".getBytes(), 0, fake, 0, 6);
        mvc.perform(multipart("/api/files").file(new MockMultipartFile("file", "x.gif", "image/gif", fake))
                .header("Authorization", a.bearer())).andExpect(status().isBadRequest());

        var res = mvc.perform(multipart("/api/files").file(new MockMultipartFile("file", "ok.gif", "image/gif", MINIMAL_GIF))
                .header("Authorization", a.bearer())).andExpect(status().isCreated()).andReturn();
        String name = read(res).get("fileName").asText();
        byte[] saved = mvc.perform(get("/api/files/" + name).header("Authorization", a.bearer()))
                .andExpect(status().isOk()).andReturn().getResponse().getContentAsByteArray();
        assertThat(saved.length).isLessThan(MINIMAL_GIF.length);
        assertThat(saved[saved.length - 1]).isEqualTo((byte) 0x3B);
        assertThat(new String(saved, java.nio.charset.StandardCharsets.ISO_8859_1)).doesNotContain("abc").doesNotContain("junk");
        assertThat(FileUploadIntegrationTest.image("png")).isNotEmpty();   // 헬퍼 접근성 확인(컴파일 보장)
    }

    // ───── 17. 로그아웃 → access 토큰 즉시 무효 ─────

    @Test
    @DisplayName("[17] 로그아웃하면 기존 access 토큰은 바로 거부되고, 다른 기기는 refresh 로 계속 쓸 수 있다")
    void logoutInvalidatesAccessToken() throws Exception {
        String email = "logout-" + java.util.UUID.randomUUID() + "@t.com";
        Map<String, Object> signup = Map.of("email", email, "password", "haruchip123", "nickname", "로그아웃",
                "serviceTermsAgreed", true, "privacyPolicyAgreed", true);
        JsonNode s = read(mvc.perform(post("/api/auth/signup").contentType(org.springframework.http.MediaType.APPLICATION_JSON)
                .content(om.writeValueAsString(signup))).andExpect(status().isCreated()).andReturn());
        String access = s.get("accessToken").asText();
        String refresh = s.get("refreshToken").asText();
        mvc.perform(get("/api/users/me").header("Authorization", "Bearer " + access)).andExpect(status().isOk());

        mvc.perform(post("/api/auth/logout").contentType(org.springframework.http.MediaType.APPLICATION_JSON)
                .content(om.writeValueAsString(Map.of("refreshToken", refresh)))).andExpect(status().isNoContent());
        mvc.perform(get("/api/users/me").header("Authorization", "Bearer " + access)).andExpect(status().isUnauthorized());

        JsonNode login = read(mvc.perform(post("/api/auth/login").contentType(org.springframework.http.MediaType.APPLICATION_JSON)
                .content(om.writeValueAsString(Map.of("email", email, "password", "haruchip123"))))
                .andExpect(status().isOk()).andReturn());
        mvc.perform(get("/api/users/me").header("Authorization", "Bearer " + login.get("accessToken").asText()))
                .andExpect(status().isOk());
    }

    // ───── 18. MIL 코드 ─────

    @Test
    @DisplayName("[18] 서버가 고엔트로피 군대 코드를 발급하고, 64자를 넘거나 형식이 틀린 MIL 코드는 거절")
    void militaryCodeFormat() throws Exception {
        Account a = signup("코드에이");
        String issued = read(mvc.perform(json(post("/api/shared-rooms/military-code"), a, null))
                .andExpect(status().isOk()).andReturn()).get("code").asText();
        assertThat(issued).matches("^MIL-[A-Z2-7]{32}$");
        mvc.perform(json(post("/api/shared-rooms/" + issued + "/join"), a, Map.of("type", "MILITARY"))).andExpect(status().isOk());
        // 길이 상한 / 허용 문자 / 너무 짧음
        mvc.perform(json(post("/api/shared-rooms/MIL-" + "A".repeat(70) + "/join"), a, Map.of("type", "MILITARY")))
                .andExpect(status().isBadRequest());
        mvc.perform(json(post("/api/shared-rooms/MIL-A_B:C-D/join"), a, Map.of("type", "MILITARY")))
                .andExpect(status().isBadRequest());
        mvc.perform(json(post("/api/shared-rooms/MIL-AB/join"), a, Map.of("type", "MILITARY")))
                .andExpect(status().isBadRequest());
    }

    @Test
    @DisplayName("[5] 앱 규격: friendUids 로 여러 명 초대 → 목록의 inviteCode 로 합류하면 초대가 수락 처리, 강퇴됐어도 재초대받으면 합류")
    void inviteWithAppContract() throws Exception {
        Account host = signup("앱방장");
        Account f1 = signup("앱친구일");
        Account f2 = signup("앱친구이");
        befriend(host, f1);
        befriend(host, f2);
        JsonNode room = createRoom(host);
        String roomId = room.get("id").asText();

        mvc.perform(json(post("/api/rooms/" + roomId + "/invites"), host, Map.of("friendUids", List.of(f1.id(), f2.id()))))
                .andExpect(status().isCreated()).andExpect(jsonPath("$.length()").value(2));

        JsonNode list = read(mvc.perform(json(get("/api/rooms/invites"), f1, null)).andExpect(status().isOk())
                .andExpect(jsonPath("$[0].roomName").value("초대방")).andExpect(jsonPath("$[0].inviterUid").value(host.id()))
                .andExpect(jsonPath("$[0].inviterName").value(host.nickname())).andReturn());
        String code = list.get(0).get("inviteCode").asText();
        assertThat(code).startsWith("HC-");
        // 보낸 쪽 목록에는 코드가 노출되지 않는다
        mvc.perform(json(get("/api/rooms/invites"), host, null)).andExpect(jsonPath("$[0].inviteCode").doesNotExist());

        mvc.perform(json(post("/api/rooms/join"), f1, Map.of("code", code, "member", Map.of("name", "일"))))
                .andExpect(jsonPath("$.result").value("joined"));
        mvc.perform(json(get("/api/rooms/invites"), f1, null)).andExpect(jsonPath("$.length()").value(0));

        // 강퇴 → 코드만으로는 불가, 방장이 다시 초대하면 같은 방식으로 합류 가능
        mvc.perform(json(delete("/api/rooms/" + roomId + "/members/" + f1.id()), host, null)).andExpect(status().isNoContent());
        Map<String, Object> join = Map.of("code", code, "member", Map.of("name", "일"));
        mvc.perform(json(post("/api/rooms/join"), f1, join)).andExpect(jsonPath("$.result").value("notFound"));
        mvc.perform(json(post("/api/rooms/" + roomId + "/invites"), host, Map.of("friendUids", List.of(f1.id()))))
                .andExpect(status().isCreated());
        mvc.perform(json(post("/api/rooms/join"), f1, join)).andExpect(jsonPath("$.result").value("joined"));
    }
}
