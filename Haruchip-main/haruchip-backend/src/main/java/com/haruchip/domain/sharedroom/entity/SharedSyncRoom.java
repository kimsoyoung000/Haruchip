package com.haruchip.domain.sharedroom.entity;

import com.haruchip.global.common.BaseTimeEntity;
import jakarta.persistence.Column;
import jakarta.persistence.Entity;
import jakarta.persistence.EnumType;
import jakarta.persistence.Enumerated;
import jakarta.persistence.Id;
import jakarta.persistence.Table;
import jakarta.persistence.Version;
import lombok.AccessLevel;
import lombok.Getter;
import lombok.NoArgsConstructor;
import org.hibernate.annotations.JdbcTypeCode;
import org.hibernate.type.SqlTypes;

import java.util.HashSet;
import java.util.Map;
import java.util.Set;

/**
 * 두 사람 이상이 같은 JSON 문서를 공유·동기화하던 Firestore 컬렉션(카테고리 파트너방, 군대 공유방)의 대체.
 * 동시 수정은 {@code @Version} 낙관적 락으로 감지한다 (Firestore merge 덮어쓰기 문제 해결).
 */
@Getter
@Entity
@NoArgsConstructor(access = AccessLevel.PROTECTED)
@Table(name = "shared_sync_rooms")
public class SharedSyncRoom extends BaseTimeEntity {

    @Id
    @Column(name = "room_code", length = 64)
    private String roomCode;

    @Enumerated(EnumType.STRING)

    @JdbcTypeCode(SqlTypes.VARCHAR) // DB ENUM 대신 VARCHAR — 값 추가 시 ALTER 불필요
    @Column(name = "room_type", nullable = false, length = 32)
    private SharedRoomType roomType;

    @JdbcTypeCode(SqlTypes.JSON)
    @Column(columnDefinition = "json")
    private Map<String, Object> payload;

    /** 이 방을 읽고 쓸 수 있는 사용자 ID 목록 (Firestore 엔 없던 접근 제어 — §9-1) */
    @JdbcTypeCode(SqlTypes.JSON)
    @Column(name = "member_user_ids", columnDefinition = "json")
    private Set<Long> memberUserIds = new HashSet<>();

    /** 강퇴된 사용자 — 유출된 코드로 다시 들어오지 못하게 한다 (V10) */
    @JdbcTypeCode(SqlTypes.JSON)
    @Column(name = "banned_user_ids", columnDefinition = "json")
    private Set<Long> bannedUserIds = new HashSet<>();

    @Column(name = "updated_by")
    private Long updatedBy;

    /** 방을 처음 만든 사람 — 군대 공유방에서 멤버를 내보낼 수 있는 유일한 사람 (보안 리뷰 M-8) */
    @Column(name = "owner_id")
    private Long ownerId;

    @Version
    private Long version;

    public SharedSyncRoom(String roomCode, SharedRoomType roomType, Long creatorId) {
        this.roomCode = roomCode;
        this.roomType = roomType;
        this.memberUserIds.add(creatorId);
        this.updatedBy = creatorId;
        this.ownerId = creatorId;
    }

    public boolean isOwner(Long userId) {
        return ownerId != null && ownerId.equals(userId);
    }

    /** 나를 뺀 다른 멤버들 */
    public java.util.Set<Long> othersThan(Long userId) {
        java.util.Set<Long> others = new HashSet<>(memberUserIds);
        others.remove(userId);
        return others;
    }

    public boolean isBanned(Long userId) {
        return bannedUserIds != null && bannedUserIds.contains(userId);
    }

    /** 강퇴: 멤버에서 빼고 차단 목록에 올린다 */
    public void kickAndBan(Long userId) {
        memberUserIds.remove(userId);
        Set<Long> banned = bannedUserIds == null ? new HashSet<>() : new HashSet<>(bannedUserIds);
        banned.add(userId);
        this.bannedUserIds = banned;
    }

    public boolean isMember(Long userId) {
        return memberUserIds.contains(userId);
    }

    public void join(Long userId) {
        memberUserIds.add(userId);
    }

    public void updatePayload(Map<String, Object> payload, Long userId) {
        this.payload = payload;
        this.updatedBy = userId;
    }

    /** Firestore set(merge: true) 와 같은 의미 — 최상위 키 단위로 덮어쓴다 */
    public void mergePayload(Map<String, Object> patch, Long userId) {
        Map<String, Object> merged = new java.util.LinkedHashMap<>();
        if (this.payload != null) merged.putAll(this.payload);
        merged.putAll(patch);
        this.payload = merged;
        this.updatedBy = userId;
    }

    public void leave(Long userId) {
        memberUserIds.remove(userId);
    }

    /** 삭제되는 계정 ID를 공유방 소유·수정 기록에서 제거하고 남은 멤버의 접근권은 유지한다. */
    public void removeDeletedUser(Long userId) {
        leave(userId);
        if (userId.equals(ownerId)) ownerId = memberUserIds.stream().min(Long::compareTo).orElse(null);
        if (userId.equals(updatedBy)) updatedBy = null;
    }
}
