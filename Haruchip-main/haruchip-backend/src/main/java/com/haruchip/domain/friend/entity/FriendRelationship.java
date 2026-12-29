package com.haruchip.domain.friend.entity;

import com.haruchip.domain.user.entity.User;
import com.haruchip.global.common.BaseTimeEntity;
import jakarta.persistence.Column;
import jakarta.persistence.Entity;
import jakarta.persistence.EnumType;
import jakarta.persistence.Enumerated;
import jakarta.persistence.FetchType;
import jakarta.persistence.ForeignKey;
import jakarta.persistence.GeneratedValue;
import jakarta.persistence.GenerationType;
import jakarta.persistence.Id;
import jakarta.persistence.Index;
import jakarta.persistence.JoinColumn;
import jakarta.persistence.ManyToOne;
import jakarta.persistence.Table;
import jakarta.persistence.UniqueConstraint;
import lombok.AccessLevel;
import org.hibernate.annotations.JdbcTypeCode;
import org.hibernate.type.SqlTypes;
import lombok.Builder;
import lombok.Getter;
import lombok.NoArgsConstructor;

/**
 * 친구 관계 — Flutter {@code FriendRelationship} / Firestore {@code users/{uid}/friend_requests}.
 *
 * <p>"내 입장에서 본 관계" 한 행. A→B 요청 시 (owner=A, target=B, PENDING) 와
 * (owner=B, target=A, INCOMING) 두 행을 만들고, 수락 시 둘 다 ACCEPTED 로 바꾼다.
 * alias(내가 붙인 별명)가 사람마다 다르기 때문에 양방향 단일 행 대신 이 구조를 쓴다.
 */
@Getter
@Entity
@NoArgsConstructor(access = AccessLevel.PROTECTED)
@Table(name = "friend_relationships",
        uniqueConstraints = @UniqueConstraint(name = "uk_friend_owner_target", columnNames = {"owner_id", "target_id"}),
        indexes = @Index(name = "idx_friend_owner_status", columnList = "owner_id, status"))
public class FriendRelationship extends BaseTimeEntity {

    @Id
    @GeneratedValue(strategy = GenerationType.IDENTITY)
    private Long id;

    @ManyToOne(fetch = FetchType.LAZY, optional = false)
    @JoinColumn(name = "owner_id", nullable = false, foreignKey = @ForeignKey(name = "fk_friend_owner"))
    private User owner;

    @ManyToOne(fetch = FetchType.LAZY, optional = false)
    @JoinColumn(name = "target_id", nullable = false, foreignKey = @ForeignKey(name = "fk_friend_target"))
    private User target;

    @Enumerated(EnumType.STRING)

    @JdbcTypeCode(SqlTypes.VARCHAR) // DB ENUM 대신 VARCHAR — 값 추가 시 ALTER 불필요
    @Column(nullable = false, length = 16)
    private FriendStatus status;

    @Column(length = 20)
    private String alias;

    /** 요청한 사람이 '다시 알림'을 마지막으로 누른 시각 (양쪽 행에 같이 기록) */
    @Column(name = "reminded_at")
    private java.time.LocalDateTime remindedAt;

    @Builder
    private FriendRelationship(User owner, User target, FriendStatus status, String alias) {
        this.owner = owner;
        this.target = target;
        this.status = status;
        this.alias = alias;
    }

    public void changeStatus(FriendStatus status) {
        this.status = status;
    }

    public void markReminded(java.time.LocalDateTime at) {
        this.remindedAt = at;
    }

    public void changeAlias(String alias) {
        this.alias = (alias == null || alias.isBlank()) ? null : alias.strip();
    }
}
