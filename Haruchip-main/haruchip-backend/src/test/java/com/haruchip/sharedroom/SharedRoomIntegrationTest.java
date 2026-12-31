package com.haruchip.sharedroom;

import com.haruchip.support.ApiTestSupport;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.boot.test.autoconfigure.web.servlet.AutoConfigureMockMvc;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.transaction.annotation.Transactional;

import java.util.Map;
import java.util.stream.Stream;

import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.put;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

@SpringBootTest
@AutoConfigureMockMvc
@Transactional
class SharedRoomIntegrationTest extends ApiTestSupport {

    private String pairCode(String key, Account a, Account b) {
        String[] ids = Stream.of(a.id(), b.id()).sorted().toArray(String[]::new);
        return key + "_" + ids[0] + "_" + ids[1];
    }

    private void befriend(Account a, Account b) throws Exception {
        mvc.perform(json(post("/api/friends/requests"), a, Map.of("targetUserId", b.id())));
        mvc.perform(json(post("/api/friends/" + a.id() + "/accept"), b, null));
    }

    @Test
    @DisplayName("커플 파트너방: 친구끼리만 생성, 두 사람만 읽기/쓰기, merge 동작")
    void categoryPartner() throws Exception {
        Account a = signup("커플에이");
        Account b = signup("커플비이");
        Account c = signup("제삼자");
        String code = pairCode("couple", a, b);

        mvc.perform(json(post("/api/shared-rooms/" + code + "/join"), a, Map.of("type", "CATEGORY_PARTNER", "partnerUserId", b.id())))
                .andExpect(status().isNotFound());   // 아직 친구 아님
        befriend(a, b);
        // 친구여도 상대가 수락한 연동 요청이 없으면 방을 만들 수 없다
        mvc.perform(json(post("/api/shared-rooms/" + code + "/join"), a, Map.of("type", "CATEGORY_PARTNER", "partnerUserId", b.id())))
                .andExpect(status().isNotFound());
        acceptedShare(a, b, "couple", null, code);
        mvc.perform(json(post("/api/shared-rooms/" + code + "/join"), a, Map.of("type", "CATEGORY_PARTNER", "partnerUserId", b.id())))
                .andExpect(status().isOk()).andExpect(jsonPath("$.created").value(true));

        mvc.perform(json(put("/api/shared-rooms/" + code + "/payload"), a, Map.of("payload", Map.of("sharedMetadata", Map.of("startDate", "2025-03-01")))))
                .andExpect(status().isOk());
        mvc.perform(json(put("/api/shared-rooms/" + code + "/payload"), b, Map.of("payload", Map.of("updatedBy", b.id()))))
                .andExpect(status().isOk());
        mvc.perform(json(get("/api/shared-rooms/" + code), b, null))
                .andExpect(jsonPath("$.payload.sharedMetadata.startDate").value("2025-03-01"))
                .andExpect(jsonPath("$.payload.updatedBy").value(b.id()));

        mvc.perform(json(get("/api/shared-rooms/" + code), c, null)).andExpect(status().isNotFound());
        mvc.perform(json(post("/api/shared-rooms/" + code + "/join"), c, Map.of("type", "CATEGORY_PARTNER", "partnerUserId", a.id())))
                .andExpect(status().isNotFound());
    }

    @Test
    @DisplayName("커플 파트너방: 남의 ID 조합 코드로는 생성 불가 (코드 선점 방지)")
    void pairCodeMustMatch() throws Exception {
        Account a = signup("선점에이");
        Account b = signup("선점비이");
        befriend(a, b);
        mvc.perform(json(post("/api/shared-rooms/couple_1_2/join"), a, Map.of("type", "CATEGORY_PARTNER", "partnerUserId", b.id())))
                .andExpect(status().isBadRequest());
    }

    @Test
    @DisplayName("군대 공유방: 코드를 아는 사람은 참가, 버전 불일치 409, 잘못된 코드 형식 400")
    void military() throws Exception {
        Account soldier = signup("군인");
        Account gomsin = signup("곰신");
        String code = "MIL-AB23-CD45";
        mvc.perform(json(post("/api/shared-rooms/" + code + "/join"), soldier, Map.of("type", "MILITARY"))).andExpect(status().isOk());
        mvc.perform(json(put("/api/shared-rooms/" + code + "/payload"), soldier,
                Map.of("payload", Map.of("dischargeDate", "2027-06-01"), "merge", false))).andExpect(status().isOk());
        mvc.perform(json(get("/api/shared-rooms/" + code), gomsin, null)).andExpect(status().isNotFound());
        mvc.perform(json(post("/api/shared-rooms/" + code + "/join"), gomsin, Map.of("type", "MILITARY")))
                .andExpect(jsonPath("$.payload.dischargeDate").value("2027-06-01"));
        mvc.perform(json(put("/api/shared-rooms/" + code + "/payload"), gomsin,
                Map.of("payload", Map.of("x", 1), "expectedVersion", 999))).andExpect(status().isConflict());
        mvc.perform(json(post("/api/shared-rooms/NOTMIL/join"), soldier, Map.of("type", "MILITARY"))).andExpect(status().isBadRequest());
        mvc.perform(json(get("/api/shared-rooms/..%2F..%2Fetc"), soldier, null)).andExpect(status().is4xxClientError());
    }
}
