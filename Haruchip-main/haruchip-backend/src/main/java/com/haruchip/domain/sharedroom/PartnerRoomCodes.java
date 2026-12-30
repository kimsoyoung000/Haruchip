package com.haruchip.domain.sharedroom;

import java.util.stream.Stream;

/**
 * 커플/결혼 파트너 공유방 코드 규칙: "{prefix}_{작은ID}_{큰ID}" (두 ID 는 클라이언트와 같은 문자열 정렬).
 *
 * <p>prefix 는 세 가지다.
 * <ul>
 *   <li>카테고리 키: {@code couple}, {@code wedding} 등 (소문자·밑줄 2~32자)</li>
 *   <li>카테고리 인스턴스 ID: {@code cat-1735...-1} (앱이 카테고리별로 따로 연결할 때)</li>
 *   <li>여행 1건: {@code travel_trip_{여행ID}} (여행은 일정 1개만 공유)</li>
 * </ul>
 * ID 부분에는 밑줄이 없어서 마지막 두 사용자 ID 와 헷갈리지 않는다.
 */
public final class PartnerRoomCodes {

    /** 저장 가능한 최대 길이 (shared_sync_rooms.room_code, category_share_requests.shared_room_code) */
    public static final int MAX_LENGTH = 64;

    public static final String TRIP_PREFIX = "travel_trip_";

    /** 정규식 조각 — 앞뒤에 다른 패턴을 붙여 쓴다 */
    public static final String PREFIX_REGEX =
            "(?:[a-z_]{2,32}|cat-[A-Za-z0-9-]{1,36}|travel_trip_[A-Za-z0-9-]{1,32})";

    private PartnerRoomCodes() {
    }

    public static String pairSuffix(Long a, Long b) {
        String[] ids = Stream.of(String.valueOf(a), String.valueOf(b)).sorted().toArray(String[]::new);
        return "_" + ids[0] + "_" + ids[1];
    }

    public static boolean isPairCode(String code, Long a, Long b) {
        String suffix = pairSuffix(a, b);
        return code.length() <= MAX_LENGTH && code.endsWith(suffix) && code.length() > suffix.length()
                && code.substring(0, code.length() - suffix.length()).matches("^" + PREFIX_REGEX + "$");
    }

    public static boolean isTripCode(String code) {
        return code.startsWith(TRIP_PREFIX);
    }
}
