package com.haruchip.global.error;

import com.fasterxml.jackson.annotation.JsonInclude;

import java.time.Instant;
import java.util.List;

/**
 * 모든 에러 응답의 공통 형태.
 * <pre>{ "status": 401, "code": "A002", "message": "...", "errors": [...], "timestamp": "..." }</pre>
 */
@JsonInclude(JsonInclude.Include.NON_EMPTY)
public record ErrorResponse(
        int status,
        String code,
        String message,
        List<FieldError> errors,
        Instant timestamp
) {
    public record FieldError(String field, String reason) {
    }

    public static ErrorResponse of(ErrorCode errorCode) {
        return of(errorCode, errorCode.getMessage(), List.of());
    }

    public static ErrorResponse of(ErrorCode errorCode, String message, List<FieldError> errors) {
        return new ErrorResponse(errorCode.getStatus().value(), errorCode.getCode(), message, errors, Instant.now());
    }
}
