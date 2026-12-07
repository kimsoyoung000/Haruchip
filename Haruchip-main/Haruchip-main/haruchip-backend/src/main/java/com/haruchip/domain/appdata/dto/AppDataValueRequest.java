package com.haruchip.domain.appdata.dto;

import jakarta.validation.constraints.NotNull;

/** PUT /api/users/me/app-data/{key} 본문: { "json": "<JSON 문자열>" } — Firestore 문서의 json 필드와 동일 */
public record AppDataValueRequest(@NotNull String json) {
}
