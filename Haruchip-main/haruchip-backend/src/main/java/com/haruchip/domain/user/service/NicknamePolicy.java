package com.haruchip.domain.user.service;

import com.haruchip.domain.user.entity.User;
import com.haruchip.domain.user.repository.UserRepository;
import com.haruchip.global.error.BusinessException;
import com.haruchip.global.error.ErrorCode;
import lombok.RequiredArgsConstructor;
import org.springframework.stereotype.Component;

import java.security.SecureRandom;
import java.util.List;

/**
 * 닉네임 검증 + 4자리 배틀태그 발급.
 * Flutter {@code generateBattleTag()} / {@code isValidBattleTag()} 와 같은 문자셋(혼동 문자 0,O,1,I 제외)을 쓴다.
 */
@Component
@RequiredArgsConstructor
public class NicknamePolicy {

    static final String TAG_CHARS = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789";
    private static final int MAX_ATTEMPTS = 30;
    private static final SecureRandom RANDOM = new SecureRandom();

    private final UserRepository userRepository;

    /**
     * 금칙어·예약어 — 클라이언트 {@code HaruInputSanitizer._kForbiddenNicknameTokens} 와 같은 목록.
     * API 를 직접 호출해 클라이언트 검사를 우회하는 것을 막는다 (보안 리뷰 L-2).
     */
    static final List<String> FORBIDDEN_TOKENS = List.of(
            "운영자", "관리자", "admin", "administrator", "root",
            "시발", "씨발", "병신", "개새끼", "미친", "존나", "야동", "섹스", "성인", "음란");

    public boolean isAllowed(String nickname) {
        String compact = nickname.replaceAll("\\s+", "").toLowerCase(java.util.Locale.ROOT);
        return FORBIDDEN_TOKENS.stream().noneMatch(compact::contains);
    }

    public void assertAllowed(String nickname) {
        if (!isAllowed(nickname)) throw new BusinessException(ErrorCode.FORBIDDEN_NICKNAME);
    }

    /** 소셜 프로필 이름처럼 사용자가 고르지 않은 값 — 금칙어가 있으면 기본 닉네임으로 대체 */
    public String normalizeAllowed(String raw) {
        String n = normalize(raw);
        return isAllowed(n) ? n : User.DEFAULT_NICKNAME;
    }

    /** 공백 제거 후 2~10자. 비어 있으면 기본 닉네임. */
    public String normalize(String raw) {
        if (raw == null || raw.isBlank()) return User.DEFAULT_NICKNAME;
        String trimmed = raw.strip();
        if (trimmed.length() > 10) trimmed = trimmed.substring(0, 10).strip();
        return trimmed.length() < 2 ? User.DEFAULT_NICKNAME : trimmed;
    }

    /** 사용자가 직접 바꾸는 닉네임은 자르지 않고 엄격하게 검증한다. */
    public String validateStrict(String raw) {
        if (raw == null) throw new BusinessException(ErrorCode.INVALID_NICKNAME);
        String trimmed = raw.strip();
        if (trimmed.length() < 2 || trimmed.length() > 10 || trimmed.chars().anyMatch(Character::isWhitespace)) {
            throw new BusinessException(ErrorCode.INVALID_NICKNAME);
        }
        return trimmed;
    }

    /** (nickname, tag) 조합이 비어 있는 태그를 찾는다. */
    public String issueTag(String nickname) {
        for (int i = 0; i < MAX_ATTEMPTS; i++) {
            String tag = randomTag();
            if (!userRepository.existsByNicknameAndTag(nickname, tag)) return tag;
        }
        throw new BusinessException(ErrorCode.TAG_EXHAUSTED);
    }

    static String randomTag() {
        StringBuilder sb = new StringBuilder(4);
        for (int i = 0; i < 4; i++) sb.append(TAG_CHARS.charAt(RANDOM.nextInt(TAG_CHARS.length())));
        return sb.toString();
    }
}
