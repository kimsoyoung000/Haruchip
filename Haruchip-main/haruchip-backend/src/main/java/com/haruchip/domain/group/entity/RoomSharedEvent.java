package com.haruchip.domain.group.entity;

import com.haruchip.domain.user.entity.User;
import com.haruchip.global.common.ClientIdEntity;
import jakarta.persistence.Column;
import jakarta.persistence.Entity;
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
import java.util.List;

/** 모임 공유 일정 — Firestore {@code scheduleRooms/{id}/events/{eventId}} / Flutter {@code RoomSharedEvent} */
@Getter
@Entity
@NoArgsConstructor(access = AccessLevel.PROTECTED)
@Table(name = "room_shared_events", indexes = @Index(name = "idx_room_event_room_date", columnList = "room_id, event_date"))
public class RoomSharedEvent extends ClientIdEntity {

    @ManyToOne(fetch = FetchType.LAZY, optional = false)
    @JoinColumn(name = "room_id", nullable = false, foreignKey = @ForeignKey(name = "fk_room_event_room"))
    private GroupRoom room;

    @ManyToOne(fetch = FetchType.LAZY, optional = false)
    @JoinColumn(name = "author_id", nullable = false, foreignKey = @ForeignKey(name = "fk_room_event_author"))
    private User author;

    @Column(nullable = false, length = 200)
    private String title;

    @Column(name = "event_date", nullable = false)
    private LocalDateTime date;

    @Column(name = "end_date")
    private LocalDateTime endDate;

    /** 'HH:mm' (종일이면 null) */
    @Column(name = "event_time", length = 5)
    private String time;

    @Column(name = "is_all_day", nullable = false)
    private boolean allDay;

    @Column(length = 200)
    private String location;

    @Column(length = 1000)
    private String memo;

    /** 참여자 사용자 ID 목록 (문자열 — 클라이언트 uid 규격 유지) */
    @JdbcTypeCode(SqlTypes.JSON)
    @Column(name = "participant_uids", columnDefinition = "json")
    private List<String> participantUids;

    @Column(name = "is_shared_group_event", nullable = false)
    private boolean sharedGroupEvent;

    /** V4: 개인 카테고리/일정과의 연결 */
    @Column(name = "linked_category_id", length = 64)
    private String linkedCategoryId;

    @Column(name = "linked_category_key", length = 64)
    private String linkedCategoryKey;

    @Column(name = "linked_entity_id", length = 64)
    private String linkedEntityId;

    @Column(name = "is_shared_owner", nullable = false)
    private boolean sharedOwner = true;

    @Column(name = "detached_from_shared", nullable = false)
    private boolean detachedFromShared;

    @Column(name = "is_deleted", nullable = false)
    private boolean deleted;

    @Column(name = "deleted_at")
    private LocalDateTime deletedAt;

    @Builder
    private RoomSharedEvent(String id, GroupRoom room, User author, String title, LocalDateTime date,
                            LocalDateTime endDate, String time, boolean allDay, String location, String memo,
                            List<String> participantUids, boolean sharedGroupEvent) {
        super(id);
        this.room = room;
        this.author = author;
        this.title = title;
        this.date = date;
        this.endDate = endDate;
        this.time = time;
        this.allDay = allDay;
        this.location = location;
        this.memo = memo;
        this.participantUids = participantUids;
        this.sharedGroupEvent = sharedGroupEvent;
    }

    public void linkTo(String categoryId, String categoryKey, String entityId,
                       boolean sharedOwner, boolean detachedFromShared) {
        this.linkedCategoryId = categoryId;
        this.linkedCategoryKey = categoryKey;
        this.linkedEntityId = entityId;
        this.sharedOwner = sharedOwner;
        this.detachedFromShared = detachedFromShared;
    }

    public void softDelete(LocalDateTime now) {
        this.deleted = true;
        this.deletedAt = now;
    }
}
