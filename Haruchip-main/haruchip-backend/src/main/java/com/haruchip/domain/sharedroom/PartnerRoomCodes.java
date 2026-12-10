package com.haruchip.domain.sharedroom;

import java.util.stream.Stream;

/** 커플/결혼 파트너 공유방 코드 규칙: "{categoryKey}_{작은ID}_{큰ID}" (두 ID 는 클라이언트와 같은 문자열 정렬) */
public final class PartnerRoomCodes {

    private PartnerRoomCodes() {
    }

    public static String pairSuffix(Long a, Long b) {
        String[] ids = Stream.of(String.valueOf(a), String.valueOf(b)).sorted().toArray(String[]::new);
        return "_" + ids[0] + "_" + ids[1];
    }

    public static boolean isPairCode(String code, Long a, Long b) {
        String suffix = pairSuffix(a, b);
        return code.endsWith(suffix) && code.length() > suffix.length()
                && code.substring(0, code.length() - suffix.length()).matches("^[a-z_]{2,32}$");
    }
}
