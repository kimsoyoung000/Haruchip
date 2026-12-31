package com.haruchip.domain.categoryshare.entity;

import com.haruchip.domain.user.entity.User;
import com.haruchip.global.common.BaseTimeEntity;
import jakarta.persistence.Column;
import jakarta.persistence.Entity;
import jakarta.persistence.EnumType;
import jakarta.persistence.Enumerated;
import jakarta.persistence.FetchType;
import jakarta.persistence.ForeignKey;
import jakarta.persistence.Id;
import jakarta.persistence.Index;
import jakarta.persistence.JoinColumn;
import jakarta.persistence.ManyToOne;
import jakarta.persistence.Table;
import jakarta.persistence.Version;
import lombok.AccessLevel;
import lombok.Builder;
import lombok.Getter;
import lombok.NoArgsConstructor;
import org.hibernate.annotations.JdbcTypeCode;
import org.hibernate.type.SqlTypes;

import java.time.LocalDateTime;
import java.util.Map;

/**
 * 카테고리 연동 요청 (V9). A(requester)가 친구 B(recipient)에게 커플·군대·결혼준비 카테고리 전체,
 * 또는 여행 1건 공유를 요청한다. 수락하면 앱이 {@code sharedRoomCode} 공유방에 들어가 데이터를 맞춘다.
 */
@Getter
@Entity
@NoArgsConstructor(access = AccessLevel.PROTECTED)
@Table(name = "category_share_requests", indexes = {
        @Index(name = "idx_csr_recipient_status", columnList = "recipient_id, status, created_at"),
        @Index(name = "idx_csr_requester_status", columnList = "requester_id, status, created_at"),
        @Index(name = "idx_csr_room_code", columnList = "shared_room_code"),
        @Index(name = "idx_csr_target_trip", columnList = "target_trip_id")
})
public class CategoryShareRequest extends BaseTimeEntity {

    @Id
    @Column(length = 64)
    private String id;

    @ManyToOne(fetch = FetchType.LAZY, optional = false)
    @JoinColumn(name = "requester_id", nullable = false, foreignKey = @ForeignKey(name = "fk_csr_requester"))
    private User requester;

    @ManyToOne(fetch = FetchType.LAZY, optional = false)
    @JoinColumn(name = "recipient_id", nullable = false, foreignKey = @ForeignKey(name = "fk_csr_recipient"))
    private User recipient;

    @Column(name = "category_key", nullable = false, length = 32)
    private String categoryKey;

    @Enumerated(EnumType.STRING)
    @JdbcTypeCode(SqlTypes.VARCHAR)
    @Column(name = "share_scope", nullable = false, length = 16)
    private CategoryShareScope shareScope;

    @Column(name = "source_category_id", length = 64)
    private String sourceCategoryId;

    @Column(name = "source_category_name", length = 50)
    private String sourceCategoryName;

    @Column(name = "target_trip_id", length = 64)
    private String targetTripId;

    @Column(name = "target_trip_title", length = 200)
    private String targetTripTitle;

    /** 서버 내부 형식 코드 ({prefix}_{내부ID}_{내부ID}) */
    @Column(name = "shared_room_code", nullable = false, length = 64)
    private String sharedRoomCode;

    @Enumerated(EnumType.STRING)
    @JdbcTypeCode(SqlTypes.VARCHAR)
    @Column(nullable = false, length = 16)
    private CategoryShareStatus status;

    @JdbcTypeCode(SqlTypes.JSON)
    @Column(name = "snapshot_payload", columnDefinition = "json")
    private Map<String, Object> snapshotPayload;

    @Version
    @Column(nullable = false)
    private Long version;

    @Column(name = "responded_at")
    private LocalDateTime respondedAt;

    /** 요청자(A)가 ACCEPTED 결과를 확인한 시각 — 이 전까지는 목록에 계속 내려준다 (V10) */
    @Column(name = "acked_at")
    private LocalDateTime ackedAt;

    @Builder
    private CategoryShareRequest(String id, User requester, User recipient, String categoryKey,
                                 CategoryShareScope shareScope, String sourceCategoryId, String sourceCategoryName,
                                 String targetTripId, String targetTripTitle, String sharedRoomCode,
                                 Map<String, Object> snapshotPayload) {
        this.id = id;
        this.requester = requester;
        this.recipient = recipient;
        this.categoryKey = categoryKey;
        this.shareScope = shareScope;
        this.sourceCategoryId = sourceCategoryId;
        this.sourceCategoryName = sourceCategoryName;
        this.targetTripId = targetTripId;
        this.targetTripTitle = targetTripTitle;
        this.sharedRoomCode = sharedRoomCode;
        this.snapshotPayload = snapshotPayload;
        this.status = CategoryShareStatus.PENDING;
    }

    public boolean isPending() {
        return status == CategoryShareStatus.PENDING;
    }

    public void ack(LocalDateTime now) {
        if (ackedAt == null) this.ackedAt = now;
    }

    /** PENDING 에서만 바뀐다 (수락·거절·취소는 한 번만) */
    public void respond(CategoryShareStatus next, LocalDateTime now) {
        this.status = next;
        this.respondedAt = now;
    }
}
