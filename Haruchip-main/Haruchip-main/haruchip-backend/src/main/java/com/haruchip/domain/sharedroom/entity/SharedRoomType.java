package com.haruchip.domain.sharedroom.entity;

/**
 * CATEGORY_PARTNER : Firestore {@code category_partner_rooms/{roomId}} — 커플/아기 등 카테고리 파트너 공유
 * MILITARY         : Firestore {@code military_shared_rooms/{roomCode}} — 군대 전역일/휴가 공유
 */
public enum SharedRoomType {
    CATEGORY_PARTNER, MILITARY
}
