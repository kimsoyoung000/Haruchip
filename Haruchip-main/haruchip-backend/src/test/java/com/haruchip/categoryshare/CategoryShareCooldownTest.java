package com.haruchip.categoryshare;

import com.haruchip.support.ApiTestSupport;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.boot.test.autoconfigure.web.servlet.AutoConfigureMockMvc;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.test.context.TestPropertySource;
import org.springframework.transaction.annotation.Transactional;

import java.util.HashMap;
import java.util.Map;
import java.util.stream.Stream;

import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.delete;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

/** 같은 상대·같은 방에 취소 직후 바로 다시 요청하면 쿨다운(429) — 테스트 기본값(0=끔)을 30초로 켠다 */
@SpringBootTest
@AutoConfigureMockMvc
@Transactional
@TestPropertySource(properties = "haruchip.rate-limit.category-share-cooldown-seconds=30")
class CategoryShareCooldownTest extends ApiTestSupport {

    @Test
    @DisplayName("취소 직후 같은 대상에게 재요청하면 429, 중복 대기 요청은 쿨다운과 무관하게 기존 요청 반환")
    void cooldownAfterCancel() throws Exception {
        Account a = signup("쿨다운에이");
        Account b = signup("쿨다운비이");
        mvc.perform(json(post("/api/friends/requests"), a, Map.of("targetUserId", b.id())));
        mvc.perform(json(post("/api/friends/" + a.id() + "/accept"), b, null));
        String[] ids = Stream.of(a.id(), b.id()).sorted().toArray(String[]::new);
        Map<String, Object> body = new HashMap<>();
        body.put("recipientUserId", b.id());
        body.put("categoryKey", "couple");
        body.put("shareScope", "CATEGORY");
        body.put("sharedRoomCode", "couple_" + ids[0] + "_" + ids[1]);

        String id = read(mvc.perform(json(post("/api/category-share-requests"), a, body)).andExpect(status().isOk()).andReturn())
                .get("id").asText();
        mvc.perform(json(post("/api/category-share-requests"), a, body)).andExpect(status().isOk());   // 대기 중 중복 → 기존 요청
        mvc.perform(json(delete("/api/category-share-requests/" + id), a, null)).andExpect(status().isNoContent());
        mvc.perform(json(post("/api/category-share-requests"), a, body)).andExpect(status().isTooManyRequests());
    }
}
