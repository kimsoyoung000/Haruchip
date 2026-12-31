package com.haruchip.domain.trash.entity;

import com.haruchip.domain.user.entity.User;
import com.haruchip.global.common.ClientIdEntity;
import jakarta.persistence.Column;
import jakarta.persistence.Entity;
import jakarta.persistence.EnumType;
import jakarta.persistence.Enumerated;
import jakarta.persistence.FetchType;
import jakarta.persistence.ForeignKey;
import jakarta.persistence.Index;
import jakarta.persistence.JoinColumn;
import jakarta.persistence.ManyToOne;
import jakarta.persistence.Table;
import lombok.AccessLevel;
import lombok.Builder;
import lombok.Getter;
import lombok.NoArgsConstructor;
import org.hibernate.annotations.JdbcTypeCode;
import org.hibernate.type.SqlTypes;

import java.time.LocalDateTime;
import java.util.Map;

/**
 * 휴지통 — Flutter {@code TrashItem}. 삭제 시점 원본을 originalData(JSON)에 스냅샷으로 보관해 30일 내 복구한다.
 * 30일 경과분 영구삭제는 "사람 확인 후 실행" 원칙(CLAUDE.md ⑤)에 따라 아직 배치로 만들지 않았다.
 */
@Getter
@Entity
@NoArgsConstructor(access = AccessLevel.PROTECTED)
@Table(name = "trash_items", indexes = @Index(name = "idx_trash_user_deleted", columnList = "user_id, deleted_at"))
public class TrashItem extends ClientIdEntity {

    public static final int RETENTION_DAYS = 30;

    @ManyToOne(fetch = FetchType.LAZY, optional = false)
    @JoinColumn(name = "user_id", nullable = false, foreignKey = @ForeignKey(name = "fk_trash_user"))
    private User user;

    @Enumerated(EnumType.STRING)

    @JdbcTypeCode(SqlTypes.VARCHAR) // DB ENUM 대신 VARCHAR — 값 추가 시 ALTER 불필요
    @Column(name = "entity_type", nullable = false, length = 16)
    private TrashEntityType entityType;

    @Column(name = "original_title", nullable = false, length = 200)
    private String originalTitle;

    @Column(name = "deleted_at", nullable = false)
    private LocalDateTime deletedAt;

    @JdbcTypeCode(SqlTypes.JSON)
    @Column(name = "original_data", columnDefinition = "json")
    private Map<String, Object> originalData;

    @Column(name = "category_key", length = 64)
    private String categoryKey;

    @Column(name = "room_id", length = 64)
    private String roomId;

    @Column(name = "author_name", length = 50)
    private String authorName;

    /** V4: 삭제된 항목이 속했던 카테고리 인스턴스 / 소유자 / 범위 / 공유 해제 여부 */
    @Column(name = "category_id", length = 64)
    private String categoryId;

    @Column(name = "owner_user_id")
    private Long ownerUserId;

    @Column(name = "trash_scope", length = 32)
    private String trashScope;

    @Column(name = "detached_from_shared", nullable = false)
    private boolean detachedFromShared;

    @Builder
    private TrashItem(String id, User user, TrashEntityType entityType, String originalTitle,
                      LocalDateTime deletedAt, Map<String, Object> originalData,
                      String categoryKey, String roomId, String authorName) {
        super(id);
        this.user = user;
        this.entityType = entityType;
        this.originalTitle = originalTitle;
        this.deletedAt = deletedAt;
        this.originalData = originalData;
        this.categoryKey = categoryKey;
        this.roomId = roomId;
        this.authorName = authorName;
    }

    /** 항목별 동기화 API — 앱 TrashItem 문서로 교체 */
    public void replace(TrashEntityType entityType, String originalTitle, LocalDateTime deletedAt,
                        Map<String, Object> originalData, String categoryKey, String roomId, String authorName) {
        this.entityType = entityType;
        this.originalTitle = originalTitle;
        this.deletedAt = deletedAt;
        this.originalData = originalData;
        this.categoryKey = categoryKey;
        this.roomId = roomId;
        this.authorName = authorName;
    }

    /** V4 추가 4종 — 앱 문서의 categoryId / ownerUserId / trashScope / detachedFromShared */
    public void replaceExtras(String categoryId, Long ownerUserId, String trashScope, boolean detachedFromShared) {
        this.categoryId = categoryId;
        this.ownerUserId = ownerUserId;
        this.trashScope = trashScope;
        this.detachedFromShared = detachedFromShared;
    }

    public LocalDateTime purgeAt() {
        return deletedAt.plusDays(RETENTION_DAYS);
    }
}
