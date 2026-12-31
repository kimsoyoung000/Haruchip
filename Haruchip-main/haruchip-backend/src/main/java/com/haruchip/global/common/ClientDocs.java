package com.haruchip.global.common;

import com.haruchip.global.error.BusinessException;
import com.haruchip.global.error.ErrorCode;

import java.time.LocalDate;
import java.time.LocalDateTime;
import java.time.OffsetDateTime;
import java.time.format.DateTimeFormatter;
import java.time.format.DateTimeParseException;
import java.util.Map;
import java.util.regex.Pattern;

/**
 * 앱(Flutter) 모델의 {@code toJson()} 문서를 그대로 받는 항목별 API 공통 검증/변환 도우미.
 *
 * <p>앱 문서는 필드가 계속 늘어나므로 고정 DTO 대신 Map 으로 받고, 서버가 검색·정렬에 쓰는 값만 꺼내 검증한다.
 * 잘못된 값은 DB 오류(500)가 아니라 400 으로 돌려준다.
 */
public final class ClientDocs {

    /** ClientIdEntity PK(64자) — 앱이 만드는 UUID·타임스탬프 기반 ID 형식 */
    private static final Pattern ID_PATTERN = Pattern.compile("^[A-Za-z0-9._:-]{1,64}$");

    /** 한 번의 일괄 저장 요청에 담을 수 있는 최대 항목 수 (JSON 본문 1MB 제한과 함께 동작) */
    public static final int MAX_BULK_ITEMS = 500;

    /** Dart DateTime.toIso8601String() 과 같은 모양 (밀리초 3자리, 시간대 표기 없음) */
    private static final DateTimeFormatter DART_ISO = DateTimeFormatter.ofPattern("yyyy-MM-dd'T'HH:mm:ss.SSS");

    private ClientDocs() {
    }

    public static String requireId(String id) {
        if (id == null || !ID_PATTERN.matcher(id).matches()) throw invalid("id");
        return id;
    }

    /** 경로의 id 와 본문의 id 가 다르면 거부 (다른 항목을 덮어쓰는 실수 방지). 본문에 id 가 없으면 경로 값을 채운다. */
    public static String matchId(String pathId, Map<String, Object> doc) {
        requireId(pathId);
        Object bodyId = doc.get("id");
        if (bodyId != null && !pathId.equals(bodyId.toString())) throw invalid("id");
        return pathId;
    }

    public static String idOf(Map<String, Object> doc) {
        Object id = doc == null ? null : doc.get("id");
        return requireId(id == null ? null : id.toString());
    }

    public static String str(Map<String, Object> doc, String key, int maxLen, boolean required) {
        Object v = doc.get(key);
        if (v == null) {
            if (required) throw invalid(key);
            return null;
        }
        if (!(v instanceof String s)) throw invalid(key);
        if (s.length() > maxLen) throw invalid(key);
        return s;
    }

    public static boolean bool(Map<String, Object> doc, String key, boolean fallback) {
        Object v = doc.get(key);
        if (v == null) return fallback;
        if (v instanceof Boolean b) return b;
        throw invalid(key);
    }

    /** 정수 필드 — 없으면 fallback, 숫자가 아니거나 범위를 벗어나면 400 */
    public static int integer(Map<String, Object> doc, String key, int fallback, int min, int max) {
        Object v = doc.get(key);
        if (v == null) return fallback;
        if (v instanceof Number n && n.doubleValue() == Math.rint(n.doubleValue())
                && n.longValue() >= min && n.longValue() <= max) return n.intValue();
        throw invalid(key);
    }

    @SuppressWarnings("unchecked")
    public static Map<String, Object> map(Map<String, Object> doc, String key) {
        Object v = doc.get(key);
        if (v == null) return null;
        if (v instanceof Map<?, ?> m) return (Map<String, Object>) m;
        throw invalid(key);
    }

    /**
     * Dart {@code DateTime.toIso8601String()} 값을 받는다.
     * 로컬 시각("2026-12-02T09:00:00.000")은 그대로, UTC/오프셋 표기("…Z", "…+09:00")는 그 표기의 벽시계 시각으로,
     * 날짜만("2026-12-02") 오면 자정으로 해석한다. 시간대 변환을 하지 않아 앱이 보낸 날짜가 하루 밀리지 않는다.
     */
    public static LocalDateTime dateTime(Map<String, Object> doc, String key, boolean required) {
        Object v = doc.get(key);
        if (v == null) {
            if (required) throw invalid(key);
            return null;
        }
        if (!(v instanceof String s)) throw invalid(key);
        try {
            return LocalDateTime.parse(s);
        } catch (DateTimeParseException ignored) {
            // 다음 형식 시도
        }
        try {
            return OffsetDateTime.parse(s).toLocalDateTime();
        } catch (DateTimeParseException ignored) {
            // 다음 형식 시도
        }
        try {
            return LocalDate.parse(s).atStartOfDay();
        } catch (DateTimeParseException e) {
            throw invalid(key);
        }
    }

    public static String iso(LocalDateTime t) {
        return t == null ? null : t.format(DART_ISO);
    }

    private static BusinessException invalid(String field) {
        return new BusinessException(ErrorCode.INVALID_INPUT, "입력값이 올바르지 않습니다: " + field);
    }
}
