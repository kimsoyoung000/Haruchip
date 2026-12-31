package com.haruchip.domain.group.entity;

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
import lombok.AccessLevel;
import lombok.Getter;
import lombok.NoArgsConstructor;
import org.hibernate.annotations.JdbcTypeCode;
import org.hibernate.type.SqlTypes;

import java.time.LocalDateTime;

/** 모임 초대 (V10 room_invites) — 방장/부방장이 친구 1명을 지정해 초대한다. */
@Getter
@Entity
@NoArgsConstructor(access = AccessLevel.PROTECTED)
@Table(name = "room_invites", indexes = {
        @Index(name = "idx_room_invites_target_status", columnList = "target_id, status, created_at"),
        @Index(name = "idx_room_invites_room_status", columnList = "room_id, status")
})
public class RoomInvite extends BaseTimeEntity {

    public enum Status { PENDING, ACCEPTED, REJECTED, CANCELED }

    @Id
    @Column(length = 64)
    private String id;

    @ManyToOne(fetch = FetchType.LAZY, optional = false)
    @JoinColumn(name = "room_id", nullable = false, foreignKey = @ForeignKey(name = "fk_room_invites_room"))
    private GroupRoom room;

    @ManyToOne(fetch = FetchType.LAZY, optional = false)
    @JoinColumn(name = "inviter_id", nullable = false, foreignKey = @ForeignKey(name = "fk_room_invites_inviter"))
    private User inviter;

    @ManyToOne(fetch = FetchType.LAZY, optional = false)
    @JoinColumn(name = "target_id", nullable = false, foreignKey = @ForeignKey(name = "fk_room_invites_target"))
    private User target;

    @Enumerated(EnumType.STRING)
    @JdbcTypeCode(SqlTypes.VARCHAR)
    @Column(nullable = false, length = 16)
    private Status status;

    @Column(name = "responded_at")
    private LocalDateTime respondedAt;

    public RoomInvite(String id, GroupRoom room, User inviter, User target) {
        this.id = id;
        this.room = room;
        this.inviter = inviter;
        this.target = target;
        this.status = Status.PENDING;
    }

    public boolean isPending() {
        return status == Status.PENDING;
    }

    public void respond(Status next, LocalDateTime now) {
        this.status = next;
        this.respondedAt = now;
    }
}
