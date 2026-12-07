package com.haruchip.domain.group.entity;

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
import lombok.Builder;
import lombok.Getter;
import lombok.NoArgsConstructor;
import org.hibernate.annotations.JdbcTypeCode;
import org.hibernate.type.SqlTypes;

import java.util.Map;

/**
 * 모임방 멤버 — Flutter {@code GroupMember}/{@code RoomMember} + Firestore {@code scheduleRooms/{id}/members/{uid}}.
 * 방 안에서 쓰는 닉네임/아이콘/색은 계정 프로필과 별개로 방마다 다를 수 있다.
 */
@Getter
@Entity
@NoArgsConstructor(access = AccessLevel.PROTECTED)
@Table(name = "group_members",
        uniqueConstraints = @UniqueConstraint(name = "uk_group_member", columnNames = {"room_id", "user_id"}),
        indexes = @Index(name = "idx_group_member_user", columnList = "user_id"))
public class GroupMember extends BaseTimeEntity {

    @Id
    @GeneratedValue(strategy = GenerationType.IDENTITY)
    private Long id;

    @ManyToOne(fetch = FetchType.LAZY, optional = false)
    @JoinColumn(name = "room_id", nullable = false, foreignKey = @ForeignKey(name = "fk_group_member_room"))
    private GroupRoom room;

    @ManyToOne(fetch = FetchType.LAZY, optional = false)
    @JoinColumn(name = "user_id", nullable = false, foreignKey = @ForeignKey(name = "fk_group_member_user"))
    private User user;

    @Column(nullable = false, length = 20)
    private String nickname;

    @Column(nullable = false, length = 64)
    private String icon;

    @Column(name = "color_hex", nullable = false, length = 9)
    private String colorHex;

    @Column(name = "profile_image_url", length = 1024)
    private String profileImageUrl;

    @Column(name = "uses_custom_profile", nullable = false)
    private boolean usesCustomProfile;

    @Enumerated(EnumType.STRING)

    @JdbcTypeCode(SqlTypes.VARCHAR) // DB ENUM 대신 VARCHAR — 값 추가 시 ALTER 불필요
    @Column(nullable = false, length = 16)
    private GroupRole role;

    /** 참가 시 사용한 초대코드 (Firestore 규칙의 joinedWithCode 검증을 서버 로직으로 대체) */
    @Column(name = "joined_with_code", length = 16)
    private String joinedWithCode;

    /** 송금 받을 정보 (계좌/토스아이디/카카오페이 송금코드) — 같은 방 멤버만 조회 가능 */
    @JdbcTypeCode(SqlTypes.JSON)
    @Column(columnDefinition = "json")
    private Map<String, Object> payout;

    @Builder
    private GroupMember(GroupRoom room, User user, String nickname, String icon, String colorHex,
                        GroupRole role, String joinedWithCode) {
        this.room = room;
        this.user = user;
        this.nickname = nickname == null ? "멤버" : nickname;
        this.icon = icon == null ? "👤" : icon;
        this.colorHex = colorHex == null ? "#DFE7FD" : colorHex;
        this.role = role == null ? GroupRole.MEMBER : role;
        this.joinedWithCode = joinedWithCode;
    }

    public void updateProfile(String nickname, String icon, String colorHex) {
        if (nickname != null) this.nickname = nickname;
        if (icon != null) this.icon = icon;
        if (colorHex != null) this.colorHex = colorHex;
    }

    public void changeRole(GroupRole role) {
        this.role = role;
    }

    public void updatePayout(Map<String, Object> payout) {
        this.payout = payout;
    }
}
