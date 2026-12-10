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

/** 확정 댓글(meetingComments) — Firestore {@code scheduleRooms/{id}/comments/{commentId}} / Flutter {@code NoticeComment} */
@Getter
@Entity
@NoArgsConstructor(access = AccessLevel.PROTECTED)
@Table(name = "room_comments", indexes = @Index(name = "idx_room_comment_room", columnList = "room_id, created_at"))
public class RoomComment extends ClientIdEntity {

    @ManyToOne(fetch = FetchType.LAZY, optional = false)
    @JoinColumn(name = "room_id", nullable = false, foreignKey = @ForeignKey(name = "fk_room_comment_room"))
    private GroupRoom room;

    @ManyToOne(fetch = FetchType.LAZY, optional = false)
    @JoinColumn(name = "author_id", nullable = false, foreignKey = @ForeignKey(name = "fk_room_comment_author"))
    private User author;

    @Column(name = "author_name", nullable = false, length = 20)
    private String authorName;

    @Column(name = "author_icon", length = 64)
    private String authorIcon;

    @Column(nullable = false, length = 1000)
    private String content;

    @Builder
    private RoomComment(String id, GroupRoom room, User author, String authorName, String authorIcon, String content) {
        super(id);
        this.room = room;
        this.author = author;
        this.authorName = authorName;
        this.authorIcon = authorIcon;
        this.content = content;
    }
}
