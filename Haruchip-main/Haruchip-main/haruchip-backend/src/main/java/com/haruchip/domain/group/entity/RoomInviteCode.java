package com.haruchip.domain.group.entity;

import com.haruchip.domain.user.entity.User;
import jakarta.persistence.Column;
import jakarta.persistence.Entity;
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

import java.time.LocalDateTime;

/**
 * 초대코드 — Firestore {@code inviteCodes/{code}}. 다회용 + 7일 만료 (2026-10 결정, CLAUDE.md §4).
 */
@Getter
@Entity
@NoArgsConstructor(access = AccessLevel.PROTECTED)
@Table(name = "room_invite_codes", indexes = @Index(name = "idx_invite_room", columnList = "room_id"))
public class RoomInviteCode {

    public static final int LIFETIME_DAYS = 7;

    @Id
    @Column(length = 16)
    private String code;

    @ManyToOne(fetch = FetchType.LAZY, optional = false)
    @JoinColumn(name = "room_id", nullable = false, foreignKey = @ForeignKey(name = "fk_invite_room"))
    private GroupRoom room;

    @ManyToOne(fetch = FetchType.LAZY, optional = false)
    @JoinColumn(name = "created_by", nullable = false, foreignKey = @ForeignKey(name = "fk_invite_creator"))
    private User createdBy;

    @Column(name = "expires_at", nullable = false)
    private LocalDateTime expiresAt;

    @Column(name = "created_at", nullable = false)
    private LocalDateTime createdAt;

    public RoomInviteCode(String code, GroupRoom room, User createdBy, LocalDateTime now) {
        this.code = code;
        this.room = room;
        this.createdBy = createdBy;
        this.createdAt = now;
        this.expiresAt = now.plusDays(LIFETIME_DAYS);
    }

    /** 즉시 만료 (방장이 코드를 폐기할 때) */
    public void expire(LocalDateTime now) {
        if (expiresAt.isAfter(now)) this.expiresAt = now;
    }

    public boolean isValidFor(String roomId, LocalDateTime now) {
        return room.getId().equals(roomId) && expiresAt.isAfter(now);
    }
}
