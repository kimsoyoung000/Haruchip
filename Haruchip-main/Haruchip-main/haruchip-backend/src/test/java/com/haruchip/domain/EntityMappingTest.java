package com.haruchip.domain;

import com.haruchip.domain.category.entity.Category;
import com.haruchip.domain.category.repository.CategoryRepository;
import com.haruchip.domain.friend.entity.FriendRelationship;
import com.haruchip.domain.friend.entity.FriendStatus;
import com.haruchip.domain.friend.repository.FriendRelationshipRepository;
import com.haruchip.domain.group.entity.GroupRole;
import com.haruchip.domain.group.entity.GroupRoom;
import com.haruchip.domain.group.entity.RoomAvailability;
import com.haruchip.domain.group.entity.RoomInviteCode;
import com.haruchip.domain.group.repository.GroupRoomRepository;
import com.haruchip.domain.group.repository.RoomAvailabilityRepository;
import com.haruchip.domain.group.repository.RoomInviteCodeRepository;
import com.haruchip.domain.schedule.entity.ScheduleItem;
import com.haruchip.domain.schedule.repository.ScheduleItemRepository;
import com.haruchip.domain.sharedroom.entity.SharedRoomType;
import com.haruchip.domain.sharedroom.entity.SharedSyncRoom;
import com.haruchip.domain.sharedroom.repository.SharedSyncRoomRepository;
import com.haruchip.domain.trash.entity.TrashEntityType;
import com.haruchip.domain.trash.entity.TrashItem;
import com.haruchip.domain.trash.repository.TrashItemRepository;
import com.haruchip.domain.user.entity.AuthProvider;
import com.haruchip.domain.user.entity.User;
import com.haruchip.domain.user.repository.UserRepository;
import jakarta.persistence.EntityManager;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.transaction.annotation.Transactional;

import java.time.LocalDateTime;
import java.util.List;
import java.util.Map;

import static org.assertj.core.api.Assertions.assertThat;

/** Firestore → JPA 엔티티 매핑이 JSON 컬럼 포함해 손실 없이 저장·조회되는지 확인 */
@SpringBootTest
@Transactional
class EntityMappingTest {

    @Autowired EntityManager em;
    @Autowired UserRepository users;
    @Autowired CategoryRepository categories;
    @Autowired ScheduleItemRepository schedules;
    @Autowired GroupRoomRepository rooms;
    @Autowired RoomInviteCodeRepository inviteCodes;
    @Autowired RoomAvailabilityRepository availabilities;
    @Autowired FriendRelationshipRepository friends;
    @Autowired TrashItemRepository trash;
    @Autowired SharedSyncRoomRepository sharedRooms;

    private User user(String pid, String nick, String tag) {
        return users.save(User.builder().provider(AuthProvider.GOOGLE).providerId(pid).nickname(nick).tag(tag).build());
    }

    private void flushClear() {
        em.flush();
        em.clear();
    }

    @Test
    @DisplayName("Category: 클라이언트 ID 보존 + 동적 metadata JSON 왕복")
    void categoryJsonRoundTrip() {
        User u = user("g1", "소영", "AB23");
        categories.save(Category.builder().id("cat_baby_1").user(u).categoryKey("baby").name("우리 아기")
                .icon("simple_baby_bottle")
                .metadata(Map.of("babyProfile", Map.of("name", "하루", "birthDate", "2026-05-01"),
                        "vaccines", List.of("BCG", "B형간염")))
                .background(Map.of("type", "solid", "colorValues", List.of(4294967295L)))
                .build());
        flushClear();

        Category c = categories.findByIdAndUserId("cat_baby_1", u.getId()).orElseThrow();
        assertThat(c.getName()).isEqualTo("우리 아기");
        assertThat(((Map<?, ?>) c.getMetadata().get("babyProfile")).get("name")).isEqualTo("하루");
        assertThat(c.getMetadata().get("vaccines")).isEqualTo(List.of("BCG", "B형간염"));
        assertThat(categories.findAllByUserIdAndDeletedFalseOrderByCreatedAtAsc(u.getId())).hasSize(1);
    }

    @Test
    @DisplayName("ScheduleItem: 기간 겹침 조회(여러 날 일정 포함), end<start 자동 보정")
    void scheduleOverlap() {
        User u = user("g2", "일정", "CD45");
        schedules.save(ScheduleItem.builder().id("p1").user(u).title("여행").categoryKey("travel")
                .startAt(LocalDateTime.of(2026, 11, 28, 0, 0)).endAt(LocalDateTime.of(2026, 12, 3, 0, 0)).allDay(true).build());
        schedules.save(ScheduleItem.builder().id("p2").user(u).title("시험")
                .startAt(LocalDateTime.of(2026, 12, 15, 9, 0)).endAt(LocalDateTime.of(2026, 12, 15, 8, 0)).build());
        schedules.save(ScheduleItem.builder().id("p3").user(u).title("지난달")
                .startAt(LocalDateTime.of(2026, 10, 1, 0, 0)).build());
        flushClear();

        List<ScheduleItem> dec = schedules.findOverlapping(u.getId(),
                LocalDateTime.of(2026, 12, 1, 0, 0), LocalDateTime.of(2027, 1, 1, 0, 0));
        assertThat(dec).extracting(ScheduleItem::getId).containsExactly("p1", "p2");
        assertThat(dec.get(1).getEndAt()).isEqualTo(dec.get(1).getStartAt());
        assertThat(dec.get(0).getDdayType()).isEqualTo("none");
    }

    @Test
    @DisplayName("GroupRoom: 멤버/초대코드/가능시간 + 내 방 목록 조회")
    void groupRoom() {
        User host = user("g3", "방장", "EF67");
        User guest = user("g4", "손님", "GH89");
        GroupRoom room = GroupRoom.builder().id("room1").title("연말 모임").host(host).inviteCode("ABCD2345").build();
        room.addMember(host, "방장", "🐻", "#FFE699", GroupRole.HOST, null);
        room.addMember(guest, "손님", "🐰", "#DFE7FD", GroupRole.MEMBER, "ABCD2345");
        rooms.save(room);
        LocalDateTime now = LocalDateTime.of(2026, 12, 1, 12, 0);
        inviteCodes.save(new RoomInviteCode("ABCD2345", room, host, now));
        availabilities.save(new RoomAvailability(room, guest,
                Map.of("2026-12-24", List.of(Map.of("start", "19:00", "end", "22:00")))));
        flushClear();

        assertThat(rooms.findAllByMemberUserId(guest.getId())).extracting(GroupRoom::getId).containsExactly("room1");
        GroupRoom loaded = rooms.findById("room1").orElseThrow();
        assertThat(loaded.getMembers()).hasSize(2);
        assertThat(loaded.isHost(host.getId())).isTrue();
        assertThat(loaded.findMember(guest.getId()).orElseThrow().getRole().canManageRoom()).isFalse();
        RoomInviteCode code = inviteCodes.findById("ABCD2345").orElseThrow();
        assertThat(code.isValidFor("room1", now.plusDays(6))).isTrue();
        assertThat(code.isValidFor("room1", now.plusDays(8))).isFalse();
        assertThat(availabilities.findByRoomIdAndUserId("room1", guest.getId()).orElseThrow()
                .getDates().get("2026-12-24").get(0).get("end")).isEqualTo("22:00");
    }

    @Test
    @DisplayName("Friend / Trash / SharedSyncRoom 매핑")
    void friendTrashShared() {
        User a = user("g5", "에이", "JK23");
        User b = user("g6", "비이", "LM45");
        friends.save(FriendRelationship.builder().owner(a).target(b).status(FriendStatus.PENDING).build());
        friends.save(FriendRelationship.builder().owner(b).target(a).status(FriendStatus.INCOMING).alias("친구A").build());
        LocalDateTime deletedAt = LocalDateTime.of(2026, 11, 20, 10, 0);
        trash.save(TrashItem.builder().id("t1").user(a).entityType(TrashEntityType.exam).originalTitle("토익")
                .deletedAt(deletedAt).originalData(Map.of("score", 900)).build());
        SharedSyncRoom shared = new SharedSyncRoom("MIL-1234", SharedRoomType.MILITARY, a.getId());
        shared.join(b.getId());
        shared.updatePayload(Map.of("dischargeDate", "2027-06-01"), b.getId());
        sharedRooms.save(shared);
        flushClear();

        assertThat(friends.findAllByOwnerIdAndStatus(b.getId(), FriendStatus.INCOMING))
                .singleElement().satisfies(f -> {
                    assertThat(f.getAlias()).isEqualTo("친구A");
                    assertThat(f.getTarget().getNickname()).isEqualTo("에이");
                });
        TrashItem t = trash.findByIdAndUserId("t1", a.getId()).orElseThrow();
        assertThat(t.purgeAt()).isEqualTo(deletedAt.plusDays(30));
        assertThat(t.getOriginalData().get("score")).isEqualTo(900);
        SharedSyncRoom s = sharedRooms.findById("MIL-1234").orElseThrow();
        assertThat(s.isMember(b.getId())).isTrue();
        assertThat(s.getPayload().get("dischargeDate")).isEqualTo("2027-06-01");
    }
}
