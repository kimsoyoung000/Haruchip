package com.haruchip.domain.projection;

import com.fasterxml.jackson.core.JsonProcessingException;
import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;
import lombok.RequiredArgsConstructor;
import lombok.extern.slf4j.Slf4j;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.stereotype.Component;
import org.springframework.transaction.annotation.Propagation;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.transaction.event.TransactionalEventListener;

import java.time.LocalDate;
import java.util.List;
import java.util.Map;
import java.util.Optional;

/**
 * 앱이 저장한 JSON 을 명세서의 전용 테이블(커플·다이어리·커스텀 태그·덕질 프로필·일정-모임 연결)에 채운다.
 *
 * <p>원본은 여전히 {@code user_app_data}/{@code categories}/{@code schedule_items} 이고 전용 테이블은
 * 그것을 따라간다. 여기서 실패해도 사용자의 저장은 이미 끝난 뒤라 영향이 없다.
 * 위젯 설정은 앱이 기기에만 두는 값이라 서버에 오지 않는다.
 */
@Slf4j
@Component
@RequiredArgsConstructor
public class DomainProjection {

    static final String COUPLE = "haruchip.couple.v1";
    static final String DIARY = "haruchip.couple.y2kDiary.v1.";
    static final String TAGS = "haruchip.categories.customTags.v1.";

    private final JdbcTemplate jdbc;
    private final ObjectMapper mapper;

    @TransactionalEventListener
    @Transactional(propagation = Propagation.REQUIRES_NEW)
    public void on(DomainChanged.AppData e) {
        safely(e.key(), () -> project(e.userId(), e.key(), e.json()));
    }

    /** 카테고리보다 내용이 먼저 저장됐을 수 있어, 카테고리가 저장되면 관련 내용을 다시 반영한다 */
    @TransactionalEventListener
    @Transactional(propagation = Propagation.REQUIRES_NEW)
    public void on(DomainChanged.Category e) {
        safely("category " + e.categoryId(), () -> {
            var rows = jdbc.queryForList(
                    "SELECT category_key, name, metadata FROM categories WHERE id = ? AND user_id = ?",
                    e.categoryId(), e.userId());
            if (rows.isEmpty()) return;
            Map<String, Object> row = rows.get(0);
            String key = (String) row.get("category_key");
            if ("fandom".equals(key)) fandom(e.userId(), e.categoryId(), (String) row.get("name"), row.get("metadata"));
            replay(e.userId(), DIARY + e.categoryId());
            replay(e.userId(), TAGS + e.categoryId());
            replay(e.userId(), TAGS + key);
            if ("couple".equals(key)) {
                replay(e.userId(), COUPLE);
                replay(e.userId(), COUPLE + "." + e.categoryId());
                replay(e.userId(), DIARY + "default");
            }
        });
    }

    @TransactionalEventListener
    @Transactional(propagation = Propagation.REQUIRES_NEW)
    public void on(DomainChanged.Schedule e) {
        safely("schedule " + e.itemId(), () -> {
            jdbc.update("DELETE FROM schedule_item_room_links WHERE schedule_item_id = ?", e.itemId());
            // 내가 속한 모임에만 연결한다
            for (String roomId : e.roomIds().stream().distinct().toList()) {
                jdbc.update("""
                        INSERT INTO schedule_item_room_links (schedule_item_id, room_id)
                        SELECT s.id, m.room_id FROM schedule_items s
                          JOIN group_members m ON m.user_id = s.user_id AND m.room_id = ?
                         WHERE s.id = ? AND s.user_id = ?""", roomId, e.itemId(), e.userId());
            }
        });
    }

    private void replay(Long userId, String key) {
        jdbc.queryForList("SELECT json_value FROM user_app_data WHERE user_id = ? AND data_key = ?",
                        String.class, userId, key)
                .forEach(json -> safely(key, () -> project(userId, key, json)));
    }

    private void project(Long userId, String key, String json) {
        JsonNode node = read(json);
        if (json != null && node == null) return;
        if (key.startsWith(DIARY)) {
            String bucket = key.substring(DIARY.length());
            category(userId, "default".equals(bucket) ? "couple" : bucket).ifPresent(id -> diary(userId, id, node));
        } else if (key.startsWith(TAGS)) {
            category(userId, key.substring(TAGS.length())).ifPresent(id -> tags(userId, id, node));
        } else if (key.equals(COUPLE)) {
            category(userId, "couple").ifPresent(id -> couple(userId, id, node));
        } else if (key.startsWith(COUPLE + ".")) {
            category(userId, key.substring(COUPLE.length() + 1)).ifPresent(id -> couple(userId, id, node));
        }
    }

    /** 카테고리 ID 이거나, 카테고리 종류(couple 등)면 그 종류의 첫 번째 것 */
    private Optional<String> category(Long userId, String idOrKey) {
        return jdbc.queryForList("""
                        SELECT id FROM categories
                         WHERE user_id = ? AND (id = ? OR (category_key = ? AND is_deleted = FALSE))
                         ORDER BY CASE WHEN id = ? THEN 0 ELSE 1 END, created_at, id LIMIT 1""",
                String.class, userId, idOrKey, idOrKey, idOrKey).stream().findFirst();
    }

    private void couple(Long userId, String categoryId, JsonNode node) {
        jdbc.update("DELETE FROM couple_relationships WHERE category_id = ?", categoryId); // 재회 이력은 함께 삭제
        LocalDate start = node == null ? null : date(node.path("startDate"));
        if (start == null) return;
        jdbc.update("""
                        INSERT INTO couple_relationships (category_id, user_id, start_date, partner_name, partner_icon)
                        VALUES (?, ?, ?, ?, ?)""",
                categoryId, userId, start, text(node, "partnerName", 40), text(node, "partnerIcon", 64));
        for (JsonNode period : node.path("reunions")) {
            LocalDate breakup = date(period.path("breakupDate"));
            if (breakup == null) continue;
            jdbc.update("INSERT INTO couple_reunion_periods (category_id, breakup_date, reunite_date) VALUES (?, ?, ?)",
                    categoryId, breakup, date(period.path("reuniteDate")));
        }
    }

    private void diary(Long userId, String categoryId, JsonNode days) {
        jdbc.update("DELETE FROM y2k_diary_days WHERE category_id = ?", categoryId); // 투두는 함께 삭제
        if (days == null) return;
        days.fields().forEachRemaining(entry -> {
            String dateKey = entry.getKey();
            if (!dateKey.matches("\\d{4}-\\d{2}-\\d{2}")) return;
            JsonNode day = entry.getValue();
            jdbc.update("""
                            INSERT INTO y2k_diary_days (user_id, category_id, date_key, diary_text, stickers_json, sound_enabled)
                            VALUES (?, ?, ?, ?, ?, ?)""",
                    userId, categoryId, dateKey, text(day, "diaryText", 15000),
                    day.path("stickers").isArray() ? day.path("stickers").toString() : null,
                    day.path("soundEnabled").asBoolean(true));
            Long dayId = jdbc.queryForObject(
                    "SELECT id FROM y2k_diary_days WHERE category_id = ? AND date_key = ?", Long.class, categoryId, dateKey);
            for (JsonNode todo : day.path("todos")) {
                String id = cut(dayId + ":" + todo.path("id").asText(), 64);
                jdbc.update("INSERT IGNORE INTO y2k_diary_todos (id, diary_day_id, title, is_completed) VALUES (?, ?, ?, ?)",
                        id, dayId, text(todo, "title", 200), todo.path("isCompleted").asBoolean(false));
            }
        });
    }

    private void tags(Long userId, String categoryId, JsonNode list) {
        jdbc.update("DELETE FROM category_custom_tags WHERE category_id = ?", categoryId);
        if (list == null) return;
        int order = 0;
        for (JsonNode tag : list) {
            String label = cut(tag.asText("").strip(), 40);
            if (label.isEmpty()) continue;
            jdbc.update("INSERT IGNORE INTO category_custom_tags (user_id, category_id, tag_label, sort_order) VALUES (?, ?, ?, ?)",
                    userId, categoryId, label, order++);
        }
    }

    private void fandom(Long userId, String categoryId, String categoryName, Object metadata) {
        JsonNode meta = metadata == null ? null : read(metadata instanceof byte[] b
                ? new String(b, java.nio.charset.StandardCharsets.UTF_8) : metadata.toString());
        jdbc.update("DELETE FROM fandom_user_profiles WHERE category_id = ?", categoryId);
        if (meta == null || (!meta.has("fandomName") && !meta.has("groupId") && !meta.has("fandomStartDate"))) return;
        List<Map<String, Object>> group = jdbc.queryForList(
                "SELECT id, name_ko FROM fandom_catalog_groups WHERE id = ?", meta.path("groupId").asText(""));
        String groupId = group.isEmpty() ? null : (String) group.get(0).get("id");
        String groupName = group.isEmpty() ? categoryName : (String) group.get(0).get("name_ko");
        jdbc.update("""
                        INSERT INTO fandom_user_profiles (category_id, user_id, catalog_group_id, group_name,
                            fandom_name, debut_date, stan_start_date, topkku_config, album_photos)
                        VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)""",
                categoryId, userId, groupId, cut(groupName, 100), text(meta, "fandomName", 80),
                date(meta.path("debutDate")), date(meta.path("fandomStartDate")),
                meta.path("topkku").isObject() ? meta.path("topkku").toString() : null,
                meta.path("albumPhotos").isArray() ? meta.path("albumPhotos").toString() : null);
    }

    private JsonNode read(String json) {
        if (json == null) return null;
        try {
            return mapper.readTree(json);
        } catch (JsonProcessingException e) {
            return null;
        }
    }

    private static String text(JsonNode node, String field, int max) {
        return cut(node.path(field).asText(""), max);
    }

    private static String cut(String s, int max) {
        return s.length() <= max ? s : s.substring(0, max);
    }

    private static LocalDate date(JsonNode node) {
        String s = node.asText("");
        try {
            return s.length() < 10 ? null : LocalDate.parse(s.substring(0, 10));
        } catch (java.time.format.DateTimeParseException e) {
            return null;
        }
    }

    private static void safely(String what, Runnable work) {
        try {
            work.run();
        } catch (RuntimeException e) {
            log.warn("Projection skipped ({}): {}", what, e.getMessage());
        }
    }
}
