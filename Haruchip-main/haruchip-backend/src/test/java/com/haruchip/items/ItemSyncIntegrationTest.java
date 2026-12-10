package com.haruchip.items;

import com.fasterxml.jackson.databind.JsonNode;
import com.haruchip.support.ApiTestSupport;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.boot.test.autoconfigure.web.servlet.AutoConfigureMockMvc;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.transaction.annotation.Transactional;

import java.util.ArrayList;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;

import static org.assertj.core.api.Assertions.assertThat;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.delete;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.put;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

/** 카테고리·일정·휴지통 항목별 API — 앱 문서 왕복, 계정 격리, 타인 ID 덮어쓰기 차단, 입력 검증 */
@SpringBootTest
@AutoConfigureMockMvc
@Transactional
class ItemSyncIntegrationTest extends ApiTestSupport {

    private static Map<String, Object> category(String id, String name) {
        Map<String, Object> c = new LinkedHashMap<>();
        c.put("id", id);
        c.put("categoryKey", "couple");
        c.put("name", name);
        c.put("icon", "simple_heart");
        c.put("createdAt", "2026-11-01T10:00:00.000");
        c.put("typography", Map.of("fontFamily", "Pretendard", "fontSize", 16, "position", "center"));
        c.put("background", Map.of("type", "solid", "colorValues", List.of(4294967295L)));
        c.put("metadata", Map.of("startDate", "2024-05-01", "partnerName", "하루"));
        c.put("isDashboardHidden", false);
        c.put("isDeleted", false);
        return c;
    }

    private static Map<String, Object> plan(String id, String date) {
        Map<String, Object> p = new LinkedHashMap<>();
        p.put("id", id);
        p.put("title", "수능");
        p.put("date", date);
        p.put("categoryKey", "exam");
        p.put("categoryInstanceId", "cat-exam-1");
        p.put("displayMode", "dday");
        p.put("reminder", "oneDayBefore");
        p.put("isAllDay", true);
        p.put("repeatConfig", Map.of("type", "none"));
        p.put("calendarSync", Map.of("google", true, "naver", false, "haruchip", true));
        p.put("examTimeline", List.of(Map.of("label", "원서접수", "date", "2026-09-01T00:00:00.000")));
        p.put("futureField", "앱이 나중에 추가한 필드도 그대로 보존");
        return p;
    }

    @Test
    @DisplayName("카테고리: 저장 → 수정 → 조회 → 삭제, 다른 계정에는 안 보임")
    void categoryCrudAndIsolation() throws Exception {
        Account a = signup("카테에이");
        Account b = signup("카테비이");

        mvc.perform(json(put("/api/users/me/categories/cat-1"), a, category("cat-1", "우리 커플")))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.name").value("우리 커플"))
                .andExpect(jsonPath("$.metadata.partnerName").value("하루"));

        Map<String, Object> edited = category("cat-1", "이름 바꿈");
        edited.put("isDeleted", true);
        edited.put("deletedAt", "2026-12-02T09:30:00.000");
        mvc.perform(json(put("/api/users/me/categories/cat-1"), a, edited)).andExpect(status().isOk());

        mvc.perform(json(get("/api/users/me/categories"), a, null))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.length()").value(1))
                .andExpect(jsonPath("$[0].name").value("이름 바꿈"))
                .andExpect(jsonPath("$[0].isDeleted").value(true))
                .andExpect(jsonPath("$[0].deletedAt").value("2026-12-02T09:30:00.000"))
                .andExpect(jsonPath("$[0].typography.fontFamily").value("Pretendard"));
        mvc.perform(json(get("/api/users/me/categories"), b, null))
                .andExpect(jsonPath("$.length()").value(0));

        // 다른 계정이 내 항목을 지우려 해도 아무 일 없음
        mvc.perform(json(delete("/api/users/me/categories/cat-1"), b, null)).andExpect(status().isNoContent());
        mvc.perform(json(get("/api/users/me/categories"), a, null)).andExpect(jsonPath("$.length()").value(1));

        mvc.perform(json(delete("/api/users/me/categories/cat-1"), a, null)).andExpect(status().isNoContent());
        mvc.perform(json(delete("/api/users/me/categories/cat-1"), a, null)).andExpect(status().isNoContent());
        mvc.perform(json(get("/api/users/me/categories"), a, null)).andExpect(jsonPath("$.length()").value(0));
    }

    @Test
    @DisplayName("보안: 다른 사용자의 항목 ID 로 저장하면 409, 원래 주인의 데이터는 그대로")
    void cannotOverwriteOthersItemById() throws Exception {
        Account owner = signup("주인님");
        Account attacker = signup("공격자");

        mvc.perform(json(put("/api/users/me/categories/shared-id"), owner, category("shared-id", "내 것")))
                .andExpect(status().isOk());
        mvc.perform(json(put("/api/users/me/categories/shared-id"), attacker, category("shared-id", "덮어쓰기")))
                .andExpect(status().isConflict())
                .andExpect(jsonPath("$.code").value("D001"));
        mvc.perform(json(put("/api/users/me/categories"), attacker, List.of(category("shared-id", "일괄 덮어쓰기"))))
                .andExpect(status().isConflict());

        mvc.perform(json(put("/api/users/me/schedules/plan-x"), owner, plan("plan-x", "2026-11-19T00:00:00.000")))
                .andExpect(status().isOk());
        mvc.perform(json(put("/api/users/me/schedules/plan-x"), attacker, plan("plan-x", "2027-01-01T00:00:00.000")))
                .andExpect(status().isConflict());

        mvc.perform(json(get("/api/users/me/categories"), owner, null))
                .andExpect(jsonPath("$[0].name").value("내 것"));
        mvc.perform(json(get("/api/users/me/schedules"), owner, null))
                .andExpect(jsonPath("$[0].date").value("2026-11-19T00:00:00.000"));
        mvc.perform(json(get("/api/users/me/schedules"), attacker, null))
                .andExpect(jsonPath("$.length()").value(0));
    }

    @Test
    @DisplayName("일정: 앱 문서 원본(모르는 필드 포함)을 손실 없이 돌려주고, 기간 조회가 동작")
    void scheduleRoundTripAndRange() throws Exception {
        Account a = signup("일정이");

        JsonNode saved = read(mvc.perform(json(put("/api/users/me/schedules/p1"), a, plan("p1", "2026-11-19T00:00:00.000")))
                .andExpect(status().isOk()).andReturn());
        assertThat(saved.get("futureField").asText()).isEqualTo("앱이 나중에 추가한 필드도 그대로 보존");
        assertThat(saved.get("examTimeline").get(0).get("label").asText()).isEqualTo("원서접수");
        assertThat(saved.get("calendarSync").get("google").asBoolean()).isTrue();

        // UTC 표기("Z")로 온 날짜도 날짜가 바뀌지 않게 저장
        Map<String, Object> utc = plan("p2", "2026-12-24T15:00:00.000Z");
        mvc.perform(json(put("/api/users/me/schedules"), a, List.of(utc))).andExpect(status().isNoContent());

        mvc.perform(json(get("/api/users/me/schedules"), a, null))
                .andExpect(jsonPath("$.length()").value(2))
                .andExpect(jsonPath("$[0].id").value("p1"))
                .andExpect(jsonPath("$[1].date").value("2026-12-24T15:00:00.000Z"));

        mvc.perform(json(get("/api/users/me/schedules?from=2026-12-01T00:00:00&to=2027-01-01T00:00:00"), a, null))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.length()").value(1))
                .andExpect(jsonPath("$[0].id").value("p2"));
        mvc.perform(json(get("/api/users/me/schedules?from=2027-01-01T00:00:00&to=2026-12-01T00:00:00"), a, null))
                .andExpect(status().isBadRequest());
    }

    @Test
    @DisplayName("휴지통: 저장 → 조회(최근 삭제순) → 복구 시 제거")
    void trashFlow() throws Exception {
        Account a = signup("휴지통이");
        Map<String, Object> t1 = new LinkedHashMap<>(Map.of(
                "id", "t1", "entityType", "category", "originalTitle", "옛 카테고리",
                "deletedAt", "2026-11-20T08:00:00.000", "originalData", category("cat-old", "옛 카테고리"),
                "categoryKey", "couple"));
        Map<String, Object> t2 = new LinkedHashMap<>(Map.of(
                "id", "t2", "entityType", "plan", "originalTitle", "지운 일정",
                "deletedAt", "2026-12-01T08:00:00.000", "originalData", plan("p-old", "2026-10-01T00:00:00.000")));

        mvc.perform(json(put("/api/users/me/trash"), a, List.of(t1, t2))).andExpect(status().isNoContent());
        mvc.perform(json(get("/api/users/me/trash"), a, null))
                .andExpect(jsonPath("$.length()").value(2))
                .andExpect(jsonPath("$[0].id").value("t2"))
                .andExpect(jsonPath("$[1].originalData.name").value("옛 카테고리"));

        mvc.perform(json(delete("/api/users/me/trash/t1"), a, null)).andExpect(status().isNoContent());
        mvc.perform(json(get("/api/users/me/trash"), a, null)).andExpect(jsonPath("$.length()").value(1));
    }

    @Test
    @DisplayName("검증: 잘못된 ID·경로/본문 ID 불일치·필수값 누락·잘못된 날짜·모르는 종류 400, 501개 일괄 400, 비로그인 401")
    void guards() throws Exception {
        Account a = signup("검증이");

        mvc.perform(json(put("/api/users/me/categories/bad id!"), a, category("bad id!", "x"))).andExpect(status().isBadRequest());
        mvc.perform(json(put("/api/users/me/categories/c-1"), a, category("c-2", "x"))).andExpect(status().isBadRequest());

        Map<String, Object> noName = category("c-3", "x");
        noName.remove("name");
        mvc.perform(json(put("/api/users/me/categories/c-3"), a, noName)).andExpect(status().isBadRequest());
        mvc.perform(json(put("/api/users/me/categories/c-4"), a, category("c-4", "가".repeat(51)))).andExpect(status().isBadRequest());

        mvc.perform(json(put("/api/users/me/schedules/p-1"), a, plan("p-1", "어제"))).andExpect(status().isBadRequest());
        Map<String, Object> noDate = plan("p-2", "2026-01-01");
        noDate.remove("date");
        mvc.perform(json(put("/api/users/me/schedules/p-2"), a, noDate)).andExpect(status().isBadRequest());

        mvc.perform(json(put("/api/users/me/trash/t-1"), a, Map.of("id", "t-1", "entityType", "hacker",
                "originalTitle", "x", "deletedAt", "2026-12-01T00:00:00"))).andExpect(status().isBadRequest());

        List<Map<String, Object>> tooMany = new ArrayList<>();
        for (int i = 0; i < 501; i++) tooMany.add(category("bulk-" + i, "n" + i));
        mvc.perform(json(put("/api/users/me/categories"), a, tooMany))
                .andExpect(status().isBadRequest()).andExpect(jsonPath("$.code").value("D002"));

        // 실패한 요청은 아무것도 남기지 않음
        mvc.perform(json(get("/api/users/me/categories"), a, null)).andExpect(jsonPath("$.length()").value(0));

        mvc.perform(get("/api/users/me/categories")).andExpect(status().isUnauthorized());
        mvc.perform(get("/api/users/me/schedules")).andExpect(status().isUnauthorized());
        mvc.perform(get("/api/users/me/trash")).andExpect(status().isUnauthorized());
    }
}
