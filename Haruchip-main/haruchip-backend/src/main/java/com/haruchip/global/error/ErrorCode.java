package com.haruchip.global.error;

import lombok.Getter;
import lombok.RequiredArgsConstructor;
import org.springframework.http.HttpStatus;

/**
 * 클라이언트가 {@code code} 값으로 분기할 수 있도록 고정된 에러 코드.
 * (메시지는 사용자에게 그대로 보여줘도 되는 한국어 문구)
 */
@Getter
@RequiredArgsConstructor
public enum ErrorCode {

    // 공통
    INVALID_INPUT(HttpStatus.BAD_REQUEST, "C001", "입력값이 올바르지 않습니다."),
    UNAUTHORIZED(HttpStatus.UNAUTHORIZED, "C002", "로그인이 필요합니다."),
    FORBIDDEN(HttpStatus.FORBIDDEN, "C003", "접근 권한이 없습니다."),
    NOT_FOUND(HttpStatus.NOT_FOUND, "C004", "요청한 리소스를 찾을 수 없습니다."),
    PAYLOAD_TOO_LARGE(HttpStatus.PAYLOAD_TOO_LARGE, "C005", "저장 가능한 데이터 크기를 초과했습니다."),
    TOO_MANY_REQUESTS(HttpStatus.TOO_MANY_REQUESTS, "C006", "요청이 너무 많아요. 잠시 후 다시 시도해주세요."),
    INTERNAL_ERROR(HttpStatus.INTERNAL_SERVER_ERROR, "C999", "서버 오류가 발생했습니다."),

    // 인증
    EMAIL_ALREADY_EXISTS(HttpStatus.CONFLICT, "A001", "이미 가입된 이메일입니다."),
    INVALID_CREDENTIALS(HttpStatus.UNAUTHORIZED, "A002", "이메일 또는 비밀번호가 올바르지 않습니다."),
    INVALID_TOKEN(HttpStatus.UNAUTHORIZED, "A003", "유효하지 않은 토큰입니다."),
    EXPIRED_TOKEN(HttpStatus.UNAUTHORIZED, "A004", "토큰이 만료되었습니다."),
    INVALID_REFRESH_TOKEN(HttpStatus.UNAUTHORIZED, "A005", "다시 로그인해주세요."),
    SOCIAL_TOKEN_INVALID(HttpStatus.UNAUTHORIZED, "A006", "소셜 로그인 인증에 실패했습니다."),
    UNSUPPORTED_PROVIDER(HttpStatus.BAD_REQUEST, "A007", "지원하지 않는 로그인 방식입니다."),
    SOCIAL_PROVIDER_NOT_CONFIGURED(HttpStatus.SERVICE_UNAVAILABLE, "A008", "소셜 로그인 설정이 아직 완료되지 않았습니다."),
    WITHDRAWN_USER(HttpStatus.FORBIDDEN, "A009", "탈퇴한 계정입니다."),
    TAG_EXHAUSTED(HttpStatus.CONFLICT, "A010", "해당 닉네임으로 사용할 수 있는 태그가 없습니다. 다른 닉네임을 사용해주세요."),
    LOGIN_LOCKED(HttpStatus.TOO_MANY_REQUESTS, "A011", "로그인 실패가 너무 많아요. 15분 후 다시 시도해주세요."),

    // 사용자
    USER_NOT_FOUND(HttpStatus.NOT_FOUND, "U001", "사용자를 찾을 수 없습니다."),
    INVALID_NICKNAME(HttpStatus.BAD_REQUEST, "U002", "닉네임은 공백 없이 2~10자로 입력해주세요."),
    REQUIRED_CONSENT_MISSING(HttpStatus.BAD_REQUEST, "U003", "필수 약관에 모두 동의해주세요."),
    HANDLE_TAKEN(HttpStatus.CONFLICT, "U004", "이미 사용 중인 닉네임#태그입니다."),
    INVALID_TAG(HttpStatus.BAD_REQUEST, "U005", "태그는 영문 대문자 또는 숫자 4자리입니다."),
    INVALID_PROFILE_IMAGE(HttpStatus.BAD_REQUEST, "U006", "프로필 사진은 하루칩에 직접 올린 사진만 사용할 수 있습니다."),
    FORBIDDEN_NICKNAME(HttpStatus.BAD_REQUEST, "U007", "사용할 수 없는 금칙어 또는 예약어가 포함되어 있습니다."),

    // 친구
    FRIEND_SELF(HttpStatus.BAD_REQUEST, "F001", "자기 자신에게는 친구 요청을 할 수 없습니다."),
    FRIEND_BLOCKED(HttpStatus.FORBIDDEN, "F002", "친구 요청을 보낼 수 없는 사용자입니다."),
    FRIEND_REQUEST_NOT_FOUND(HttpStatus.NOT_FOUND, "F003", "친구 요청을 찾을 수 없습니다."),
    FRIEND_REMIND_TOO_SOON(HttpStatus.TOO_MANY_REQUESTS, "F004", "알림은 10분에 한 번만 다시 보낼 수 있어요."),

    // 모임방
    ROOM_NOT_FOUND(HttpStatus.NOT_FOUND, "R001", "모임방을 찾을 수 없습니다."),
    ROOM_FORBIDDEN(HttpStatus.FORBIDDEN, "R002", "방장만 할 수 있는 작업입니다."),
    ROOM_HOST_CANNOT_LEAVE(HttpStatus.BAD_REQUEST, "R003", "방장은 방을 나갈 수 없습니다. 방장을 위임하거나 방을 삭제해주세요."),
    ROOM_EVENT_NOT_FOUND(HttpStatus.NOT_FOUND, "R004", "일정을 찾을 수 없습니다."),
    ROOM_MEMBER_NOT_FOUND(HttpStatus.NOT_FOUND, "R005", "방 멤버를 찾을 수 없습니다."),
    ROOM_CANNOT_MANAGE_TARGET(HttpStatus.FORBIDDEN, "R006", "방장이나 같은 권한의 멤버는 내보낼 수 없습니다."),

    // 공유방 (커플/군대 파트너)
    SHARED_ROOM_NOT_FOUND(HttpStatus.NOT_FOUND, "S001", "공유방을 찾을 수 없습니다."),
    SHARED_ROOM_CONFLICT(HttpStatus.CONFLICT, "S002", "다른 사람이 먼저 수정했습니다. 새로고침 후 다시 시도해주세요."),

    // 카테고리 연동 요청 (커플·여행·군대·결혼준비)
    CATEGORY_SHARE_NOT_FOUND(HttpStatus.NOT_FOUND, "CS01", "카테고리 연동 요청을 찾을 수 없습니다."),
    CATEGORY_SHARE_NOT_FRIEND(HttpStatus.FORBIDDEN, "CS02", "친구 목록에 있는 사람에게만 연동 요청을 보낼 수 있어요."),
    CATEGORY_SHARE_TOO_MANY(HttpStatus.TOO_MANY_REQUESTS, "CS03", "대기 중인 연동 요청이 너무 많아요. 기존 요청을 정리한 뒤 다시 시도해주세요."),

    // 항목별 데이터 (카테고리·일정·휴지통)
    ITEM_ID_CONFLICT(HttpStatus.CONFLICT, "D001", "이미 사용 중인 항목 ID입니다. 새 항목으로 다시 저장해주세요."),
    TOO_MANY_ITEMS(HttpStatus.BAD_REQUEST, "D002", "한 번에 저장할 수 있는 항목 수를 넘었습니다. 나눠서 저장해주세요."),

    // 파일
    FILE_INVALID(HttpStatus.BAD_REQUEST, "FL01", "jpg, png, webp, gif 이미지만 업로드할 수 있습니다."),
    FILE_QUOTA_EXCEEDED(HttpStatus.TOO_MANY_REQUESTS, "FL04", "업로드 한도를 넘었어요. 내일 다시 시도해주세요."),
    FILE_TOO_LARGE(HttpStatus.PAYLOAD_TOO_LARGE, "FL02", "이미지는 10MB 이하만 업로드할 수 있습니다."),
    FILE_NOT_FOUND(HttpStatus.NOT_FOUND, "FL03", "파일을 찾을 수 없습니다.");

    private final HttpStatus status;
    private final String code;
    private final String message;
}
