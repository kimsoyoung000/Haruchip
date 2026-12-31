package com.haruchip.domain.group.entity;

import com.haruchip.domain.user.entity.User;
import com.haruchip.global.common.ClientIdEntity;
import jakarta.persistence.CascadeType;
import jakarta.persistence.Column;
import jakarta.persistence.Entity;
import jakarta.persistence.FetchType;
import jakarta.persistence.ForeignKey;
import jakarta.persistence.Index;
import jakarta.persistence.JoinColumn;
import jakarta.persistence.ManyToOne;
import jakarta.persistence.OneToMany;
import jakarta.persistence.Table;
import lombok.AccessLevel;
import lombok.Builder;
import lombok.Getter;
import lombok.NoArgsConstructor;
import org.hibernate.annotations.JdbcTypeCode;
import org.hibernate.type.SqlTypes;

import java.time.LocalDateTime;
import java.util.ArrayList;
import java.util.List;
import java.util.Map;
import java.util.Optional;

/**
 * 모임(일정·정산)방 — Flutter {@code GroupRoom}/{@code ScheduleRoom} + Firestore {@code scheduleRooms/{roomId}}.
 *
 * <p>Firestore 의 memberUids 배열 → {@link GroupMember} 테이블로 정규화.
 * 아직 기기 로컬에만 있던 공지/투표/정산(CLAUDE.md §4 구현상태)은 1차로 JSON 컬럼에 원형 보관하고,
 * 실시간 협업 API 를 만들 때 별도 테이블로 분해한다.
 */
@Getter
@Entity
@NoArgsConstructor(access = AccessLevel.PROTECTED)
@Table(name = "group_rooms", indexes = @Index(name = "idx_group_rooms_host", columnList = "host_id"))
public class GroupRoom extends ClientIdEntity {

    @Column(nullable = false, length = 50)
    private String title;

    @Column(length = 500)
    private String description;

    @Column(name = "category_tag", nullable = false, length = 20)
    private String categoryTag;

    /** 모임 공통 일정 라벨 색 (sharedEventColorHex / groupCommonColorHex) */
    @Column(name = "common_color_hex", nullable = false, length = 9)
    private String commonColorHex;

    @ManyToOne(fetch = FetchType.LAZY, optional = false)
    @JoinColumn(name = "host_id", nullable = false, foreignKey = @ForeignKey(name = "fk_group_rooms_host"))
    private User host;

    /** 확정 날짜 'YYYY-MM-DD' */
    @Column(name = "confirmed_date", length = 10)
    private String confirmedDate;

    /** 현재 유효한 초대코드 (이력/만료는 room_invite_codes) */
    @Column(name = "invite_code", length = 16)
    private String inviteCode;

    @JdbcTypeCode(SqlTypes.JSON)
    @Column(columnDefinition = "json")
    private Map<String, Object> payments;

    @Column(name = "settlement_confirmed_at")
    private LocalDateTime settlementConfirmedAt;

    @JdbcTypeCode(SqlTypes.JSON)
    @Column(columnDefinition = "json")
    private List<Map<String, Object>> notices;

    @JdbcTypeCode(SqlTypes.JSON)
    @Column(columnDefinition = "json")
    private List<Map<String, Object>> votes;

    @JdbcTypeCode(SqlTypes.JSON)
    @Column(name = "settlement_rounds", columnDefinition = "json")
    private List<Map<String, Object>> settlementRounds;

    @JdbcTypeCode(SqlTypes.JSON)
    @Column(name = "settlement_history", columnDefinition = "json")
    private List<Map<String, Object>> settlementHistory;

    @Column(name = "is_deleted", nullable = false)
    private boolean deleted;

    @Column(name = "deleted_at")
    private LocalDateTime deletedAt;

    /** 강퇴된 사용자 — 기존 초대코드로 재입장 불가 (V10). 방장이 다시 초대하면 해제된다. */
    @JdbcTypeCode(SqlTypes.JSON)
    @Column(name = "banned_user_ids", columnDefinition = "json")
    private java.util.Set<Long> bannedUserIds = new java.util.HashSet<>();

    @OneToMany(mappedBy = "room", cascade = CascadeType.ALL, orphanRemoval = true)
    private List<GroupMember> members = new ArrayList<>();

    @Builder
    private GroupRoom(String id, String title, String description, String categoryTag,
                      String commonColorHex, User host, String inviteCode) {
        super(id);
        this.title = title;
        this.description = description;
        this.categoryTag = categoryTag == null ? "모임" : categoryTag;
        this.commonColorHex = commonColorHex == null ? "#FFE699" : commonColorHex;
        this.host = host;
        this.inviteCode = inviteCode;
    }

    public GroupMember addMember(User user, String nickname, String icon, String colorHex,
                                 GroupRole role, String joinedWithCode) {
        GroupMember m = GroupMember.builder()
                .room(this).user(user).nickname(nickname).icon(icon)
                .colorHex(colorHex).role(role).joinedWithCode(joinedWithCode)
                .build();
        members.add(m);
        return m;
    }

    public Optional<GroupMember> findMember(Long userId) {
        return members.stream().filter(m -> m.getUser().getId().equals(userId)).findFirst();
    }

    public boolean isMember(Long userId) {
        return findMember(userId).isPresent();
    }

    public boolean isHost(Long userId) {
        return host.getId().equals(userId);
    }

    public boolean isBanned(Long userId) {
        return bannedUserIds != null && bannedUserIds.contains(userId);
    }

    public void ban(Long userId) {
        java.util.Set<Long> next = bannedUserIds == null ? new java.util.HashSet<>() : new java.util.HashSet<>(bannedUserIds);
        next.add(userId);
        this.bannedUserIds = next;
    }

    public void unban(Long userId) {
        if (bannedUserIds == null || !bannedUserIds.contains(userId)) return;
        java.util.Set<Long> next = new java.util.HashSet<>(bannedUserIds);
        next.remove(userId);
        this.bannedUserIds = next;
    }

    public boolean removeMember(Long userId) {
        return members.removeIf(m -> m.getUser().getId().equals(userId));
    }

    /** 방장 위임: 새 방장은 HOST, 기존 방장은 일반 멤버로 */
    public void transferHost(GroupMember newHost) {
        findMember(host.getId()).ifPresent(old -> old.changeRole(GroupRole.MEMBER));
        newHost.changeRole(GroupRole.HOST);
        this.host = newHost.getUser();
    }

    public void clearInviteCode() {
        this.inviteCode = null;
    }

    public void confirmDate(String date) {
        this.confirmedDate = date;
    }

    public void rotateInviteCode(String code) {
        this.inviteCode = code;
    }

    public void changeCommonColor(String hex) {
        this.commonColorHex = hex;
    }

    public void softDelete(LocalDateTime now) {
        this.deleted = true;
        this.deletedAt = now;
    }
}
