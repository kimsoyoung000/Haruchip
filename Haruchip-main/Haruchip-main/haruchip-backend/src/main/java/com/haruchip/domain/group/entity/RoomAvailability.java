package com.haruchip.domain.group.entity;

import com.haruchip.domain.user.entity.User;
import com.haruchip.global.common.BaseTimeEntity;
import jakarta.persistence.Column;
import jakarta.persistence.Entity;
import jakarta.persistence.FetchType;
import jakarta.persistence.ForeignKey;
import jakarta.persistence.GeneratedValue;
import jakarta.persistence.GenerationType;
import jakarta.persistence.Id;
import jakarta.persistence.JoinColumn;
import jakarta.persistence.ManyToOne;
import jakarta.persistence.Table;
import jakarta.persistence.UniqueConstraint;
import lombok.AccessLevel;
import lombok.Getter;
import lombok.NoArgsConstructor;
import org.hibernate.annotations.JdbcTypeCode;
import org.hibernate.type.SqlTypes;

import java.util.List;
import java.util.Map;

/**
 * 멤버별 가능 날짜/시간 — Firestore {@code scheduleRooms/{id}/availability/{uid}}.
 * dates = { "YYYY-MM-DD": [ {"start":"19:00","end":"22:00"}, ... ] }. 각자 자기 행만 쓴다.
 */
@Getter
@Entity
@NoArgsConstructor(access = AccessLevel.PROTECTED)
@Table(name = "room_availabilities",
        uniqueConstraints = @UniqueConstraint(name = "uk_room_availability", columnNames = {"room_id", "user_id"}))
public class RoomAvailability extends BaseTimeEntity {

    @Id
    @GeneratedValue(strategy = GenerationType.IDENTITY)
    private Long id;

    @ManyToOne(fetch = FetchType.LAZY, optional = false)
    @JoinColumn(name = "room_id", nullable = false, foreignKey = @ForeignKey(name = "fk_availability_room"))
    private GroupRoom room;

    @ManyToOne(fetch = FetchType.LAZY, optional = false)
    @JoinColumn(name = "user_id", nullable = false, foreignKey = @ForeignKey(name = "fk_availability_user"))
    private User user;

    @JdbcTypeCode(SqlTypes.JSON)
    @Column(nullable = false, columnDefinition = "json")
    private Map<String, List<Map<String, String>>> dates;

    public RoomAvailability(GroupRoom room, User user, Map<String, List<Map<String, String>>> dates) {
        this.room = room;
        this.user = user;
        this.dates = dates;
    }

    public void replaceDates(Map<String, List<Map<String, String>>> dates) {
        this.dates = dates;
    }
}
