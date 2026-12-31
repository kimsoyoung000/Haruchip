package com.haruchip.retention;

import com.fasterxml.jackson.databind.JsonNode;
import com.haruchip.domain.retention.RetentionService;
import com.haruchip.domain.retention.WithdrawnUserPurger;
import com.haruchip.domain.sharedroom.repository.SharedSyncRoomRepository;
import com.haruchip.support.ApiTestSupport;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.autoconfigure.web.servlet.AutoConfigureMockMvc;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.jdbc.core.JdbcTemplate;

import java.time.LocalDateTime;
import java.util.Map;

import static org.assertj.core.api.Assertions.assertThat;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.delete;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.put;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

/**
 * 보관 기간 영구 삭제 (soyung.md §29) — 탈퇴 15일, 로그인 기록 30일, 휴지통 15일.
 * 삭제가 사용자별 별도 트랜잭션(REQUIRES_NEW)이라 테스트 트랜잭션으로 감싸지 않는다 (데이터가 실제로 커밋돼야 함).
 */
@SpringBootTest
@AutoConfigureMockMvc
class RetentionIntegrationTest extends ApiTestSupport {

    @Autowired RetentionService retention;
    @Autowired WithdrawnUserPurger purger;
    @Autowired JdbcTemplate jdbc;
    @Autowired SharedSyncRoomRepository sharedRooms;

    private long internalId(Account a) {
        return jdbc.queryForObject("select id from users where public_id = ?", Long.class, a.id());
    }

    private int count(String sql, Object... args) {
        return jdbc.queryForObject(sql, Integer.class, args);
    }

    private JsonNode createRoom(Account host, String name) throws Exception {
        return read(mvc.perform(json(post("/api/rooms"), host, Map.of(
                        "name", name, "categoryTag", "친구",
                        "member", Map.of("name", host.nickname(), "icon", "🐻", "colorHex", "#FFE699"))))
                .andExpect(status().isCreated()).andReturn());
    }

    private void join(Account who, String code) throws Exception {
        mvc.perform(json(post("/api/rooms/join"), who, Map.of("code", code,
                        "member", Map.of("name", who.nickname(), "icon", "🐰", "colorHex", "#DFE7FD"))))
                .andExpect(status().isOk());
    }

    private void saveCategory(Account who, String id, boolean deleted, String deletedAt) throws Exception {
        Map<String, Object> doc = new java.util.LinkedHashMap<>(Map.of("id", id, "categoryKey", "goal", "name", "목표", "isDeleted", deleted));
        if (deletedAt != null) doc.put("deletedAt", deletedAt);
        mvc.perform(json(put("/api/users/me/categories/" + id), who, doc)).andExpect(status().isOk());
    }

    @Test
    @DisplayName("v1 탈퇴 즉시 계정과 모든 개인 데이터 완전 삭제, 다른 사람 데이터·방은 보존")
    void purgesUserImmediately() throws Exception {
        Account a = signup("탈퇴자");
        Account b = signup("남는사람");
        long aId = internalId(a);
        long bId = internalId(b);

        // 친구
        mvc.perform(json(post("/api/friends/requests"), a, Map.of("targetUserId", b.id()))).andExpect(status().isOk());
        mvc.perform(json(post("/api/friends/" + a.id() + "/accept"), b, null)).andExpect(status().isOk());
        // 개인 데이터
        saveCategory(a, "ret-a-cat", false, null);
        saveCategory(b, "ret-b-cat", false, null);
        mvc.perform(json(put("/api/users/me/schedules/ret-a-plan"), a, Map.of("id", "ret-a-plan", "title", "시험", "date", "2026-12-20T00:00:00.000")))
                .andExpect(status().isOk());
        mvc.perform(json(put("/api/users/me/trash/ret-a-trash"), a, Map.of("id", "ret-a-trash", "entityType", "plan",
                "originalTitle", "x", "deletedAt", "2026-12-01T00:00:00.000"))).andExpect(status().isOk());
        mvc.perform(json(put("/api/users/me/app-data/haruchip.couple.v1"), a, Map.of("json", "{}"))).andExpect(status().isNoContent());
        // 모임방: 함께 쓰는 방(B 참여) + 혼자 있던 방
        JsonNode shared = createRoom(a, "같이 쓰는 방");
        String sharedId = shared.get("id").asText();
        join(b, shared.get("inviteCode").asText());
        mvc.perform(json(post("/api/rooms/" + sharedId + "/comments"), a, Map.of("id", "ret-cmt-a", "content", "탈퇴자 댓글"))).andExpect(status().isOk());
        mvc.perform(json(post("/api/rooms/" + sharedId + "/comments"), b, Map.of("id", "ret-cmt-b", "content", "남는 사람 댓글"))).andExpect(status().isOk());
        String soloId = createRoom(a, "혼자 방").get("id").asText();

        mvc.perform(json(delete("/api/v1/users/me"), a, null)).andExpect(status().isNoContent());
        assertThat(count("select count(*) from users where id = ?", aId)).isZero();
        for (String table : new String[]{"categories", "schedule_items", "trash_items", "user_app_data", "refresh_tokens"}) {
            assertThat(count("select count(*) from " + table + " where user_id = ?", aId)).as(table).isZero();
        }
        assertThat(count("select count(*) from login_histories where user_id = ?", aId)).isZero();
        assertThat(count("select count(*) from friend_relationships where owner_id = ? or target_id = ?", aId, aId)).isZero();
        assertThat(count("select count(*) from room_comments where author_id = ?", aId)).isZero();
        assertThat(count("select count(*) from group_members where user_id = ?", aId)).isZero();
        assertThat(count("select count(*) from group_rooms where id = ?", soloId)).as("혼자 있던 방 삭제").isZero();

        // 남는 사람: 그대로
        assertThat(count("select count(*) from users where id = ?", bId)).isEqualTo(1);
        assertThat(count("select count(*) from categories where id = 'ret-b-cat'")).isEqualTo(1);
        assertThat(jdbc.queryForObject("select host_id from group_rooms where id = ?", Long.class, sharedId))
                .as("함께 쓰던 방은 남고 방장은 B").isEqualTo(bId);
        assertThat(count("select count(*) from room_comments where id = 'ret-cmt-b'")).isEqualTo(1);
    }

    @Test
    @DisplayName("이전 정책으로 탈퇴 처리된 기존 계정은 15일 배치 파기 대상")
    void legacyWithdrawnUsersStillPurged() throws Exception {
        Account a = signup("이전탈퇴");
        long id = internalId(a);
        LocalDateTime withdrawn = LocalDateTime.now().minusDays(20);
        jdbc.update("update users set is_deleted=true, deleted_at=? where id=?", withdrawn, id);
        retention.run(withdrawn.plusDays(14));
        assertThat(count("select count(*) from users where id = ?", id)).isEqualTo(1);
        retention.run(withdrawn.plusDays(16));
        assertThat(count("select count(*) from users where id = ?", id)).isZero();
    }

    @Test
    @DisplayName("즉시 탈퇴: 내가 소유한 군대 공유방과 다른 사람이 소유한 방에서 탈퇴자 ID만 제거")
    void detachesFromBothOwnedAndJoinedSharedRooms() throws Exception {
        Account a = signup("공유탈퇴");
        Account b = signup("공유유지");
        long aId = internalId(a), bId = internalId(b);
        String owned = "MIL-DA23-CD45";
        String joined = "MIL-DB23-CD45";
        for (String code : new String[]{owned, joined}) {
            Account first = code.equals(owned) ? a : b;
            Account second = code.equals(owned) ? b : a;
            mvc.perform(json(post("/api/shared-rooms/" + code + "/join"), first, Map.of("type", "MILITARY"))).andExpect(status().isOk());
            mvc.perform(json(post("/api/shared-rooms/" + code + "/join"), second, Map.of("type", "MILITARY"))).andExpect(status().isOk());
        }
        mvc.perform(json(delete("/api/v1/users/me"), a, null)).andExpect(status().isNoContent());
        for (String code : new String[]{owned, joined}) {
            var room = sharedRooms.findById(code).orElseThrow();
            assertThat(room.getMemberUserIds()).containsExactly(bId);
            assertThat(room.getOwnerId()).isEqualTo(bId);
            assertThat(java.util.Objects.equals(room.getUpdatedBy(), aId)).isFalse();
        }
    }

    @Test
    @DisplayName("로그인 기록 30일, 휴지통 15일(목록 + 삭제 표시된 카테고리 원본) 지나면 삭제, 안 지난 건 보존")
    void purgesOldLoginHistoryAndTrash() throws Exception {
        Account c = signup("기록이");
        long cId = internalId(c);
        LocalDateTime now = LocalDateTime.of(2027, 3, 1, 4, 30);

        jdbc.update("insert into login_histories (new_user, success, created_at, user_id, event_type) values (false, true, ?, ?, 'LOGIN')",
                now.minusDays(31), cId);
        jdbc.update("insert into login_histories (new_user, success, created_at, user_id, event_type) values (false, true, ?, ?, 'LOGIN')",
                now.minusDays(29), cId);

        mvc.perform(json(put("/api/users/me/trash/ret-old-trash"), c, Map.of("id", "ret-old-trash", "entityType", "category",
                "originalTitle", "옛", "deletedAt", now.minusDays(31).toString()))).andExpect(status().isOk());
        mvc.perform(json(put("/api/users/me/trash/ret-new-trash"), c, Map.of("id", "ret-new-trash", "entityType", "category",
                "originalTitle", "새", "deletedAt", now.minusDays(5).toString()))).andExpect(status().isOk());
        mvc.perform(json(put("/api/users/me/trash/ret-16d-trash"), c, Map.of("id", "ret-16d-trash", "entityType", "category",
                "originalTitle", "16일", "deletedAt", now.minusDays(16).toString()))).andExpect(status().isOk());
        mvc.perform(json(put("/api/users/me/trash/ret-14d-trash"), c, Map.of("id", "ret-14d-trash", "entityType", "category",
                "originalTitle", "14일", "deletedAt", now.minusDays(14).toString()))).andExpect(status().isOk());
        saveCategory(c, "ret-old-deleted-cat", true, now.minusDays(31).toString());
        saveCategory(c, "ret-new-deleted-cat", true, now.minusDays(5).toString());
        saveCategory(c, "ret-live-cat", false, null);

        retention.run(now);

        assertThat(count("select count(*) from login_histories where user_id = ? and created_at < ?", cId, now.minusDays(30))).isZero();
        assertThat(count("select count(*) from login_histories where user_id = ? and created_at >= ?", cId, now.minusDays(30))).isGreaterThanOrEqualTo(1);
        assertThat(count("select count(*) from trash_items where id = 'ret-old-trash'")).isZero();
        assertThat(count("select count(*) from trash_items where id = 'ret-new-trash'")).isEqualTo(1);
        assertThat(count("select count(*) from trash_items where id = 'ret-16d-trash'")).as("15일 지난 휴지통 항목은 서버에서도 삭제").isZero();
        assertThat(count("select count(*) from trash_items where id = 'ret-14d-trash'")).as("15일 안 지난 항목은 보존").isEqualTo(1);
        assertThat(count("select count(*) from categories where id = 'ret-old-deleted-cat'")).isZero();
        assertThat(count("select count(*) from categories where id = 'ret-new-deleted-cat'")).isEqualTo(1);
        assertThat(count("select count(*) from categories where id = 'ret-live-cat'")).as("휴지통에 없는 카테고리는 날짜와 무관하게 보존").isEqualTo(1);
    }

    @Test
    @DisplayName("안전장치: 다른 사람이 쓰는 방의 방장으로 남은 비정상 탈퇴자는 건너뛰고, 자동 실행은 기본 꺼짐")
    void skipsActiveHostAndIsDisabledByDefault() throws Exception {
        Account host = signup("방장님");
        Account member = signup("멤버님");
        long hostId = internalId(host);
        JsonNode room = createRoom(host, "살아있는 방");
        join(member, room.get("inviteCode").asText());

        // 위임 없이 탈퇴 표시만 된 비정상 상태를 직접 만든다
        jdbc.update("update users set is_deleted = true, deleted_at = ? where id = ?", LocalDateTime.now().minusDays(40), hostId);

        // 기본 설정(enabled=false)에서는 스케줄 실행이 아무것도 하지 않는다
        retention.scheduled();
        assertThat(count("select count(*) from users where id = ?", hostId)).isEqualTo(1);

        assertThat(purger.purge(hostId)).isEqualTo(WithdrawnUserPurger.Result.SKIPPED_ACTIVE_HOST);
        assertThat(count("select count(*) from users where id = ?", hostId)).isEqualTo(1);
        assertThat(count("select count(*) from group_rooms where id = ?", room.get("id").asText())).isEqualTo(1);

        // 정리 후 다른 테스트에 영향 없게 복구
        jdbc.update("update users set is_deleted = false, deleted_at = null where id = ?", hostId);
    }
}
