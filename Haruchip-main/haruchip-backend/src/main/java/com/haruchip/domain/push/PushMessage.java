package com.haruchip.domain.push;

/** 한 사용자의 모든 기기로 보낼 알림. DB 저장이 끝난(커밋된) 뒤에 발송된다. */
public record PushMessage(Long userId, String title, String body) {
}
