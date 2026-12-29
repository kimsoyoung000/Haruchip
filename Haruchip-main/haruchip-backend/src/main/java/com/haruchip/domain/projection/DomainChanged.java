package com.haruchip.domain.projection;

import java.util.List;

/** 저장이 끝난 앱 데이터를 전용 테이블에도 반영하라는 신호. */
public final class DomainChanged {

    private DomainChanged() {
    }

    /** app-data 저장/삭제 (json 이 null 이면 삭제) */
    public record AppData(Long userId, String key, String json) {
    }

    public record Category(Long userId, String categoryId) {
    }

    public record Schedule(Long userId, String itemId, List<String> roomIds) {
    }
}
