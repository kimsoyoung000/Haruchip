package com.haruchip.domain.retention;

import com.haruchip.domain.file.entity.UploadedFile;
import com.haruchip.domain.file.service.FileStorageService;
import com.haruchip.domain.group.entity.GroupRoom;
import com.haruchip.domain.sharedroom.entity.SharedSyncRoom;
import com.haruchip.domain.user.entity.User;
import jakarta.persistence.EntityManager;
import lombok.RequiredArgsConstructor;
import lombok.extern.slf4j.Slf4j;
import org.springframework.stereotype.Component;
import org.springframework.transaction.annotation.Propagation;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.transaction.support.TransactionSynchronization;
import org.springframework.transaction.support.TransactionSynchronizationManager;

import java.util.ArrayList;
import java.util.List;

/**
 * 탈퇴한 지 보관 기간이 지난 사용자 1명을 <b>완전히</b> 지운다 (소은 결정 2026-12-09: 사용자 행까지 삭제).
 *
 * <p>사용자마다 별도 트랜잭션(REQUIRES_NEW) — 한 명이 실패해도 다른 사람 삭제는 계속된다.
 * 외래키 순서대로: 이 사람이 방장인 (이미 삭제된) 모임방 → 다른 방에 남긴 글·일정·초대코드·가능시간·멤버십 →
 * 친구 관계 → 공유방 → 업로드 파일 → 토큰·로그인 기록·앱 데이터·카테고리·일정·휴지통 → 사용자 행.
 *
 * <p>안전장치: 아직 다른 사람이 쓰는 모임방의 방장으로 남아 있으면(탈퇴 시 위임이 안 된 비정상 상태)
 * 남의 방을 지우지 않도록 이 사용자는 건너뛰고 로그를 남긴다.
 */
@Slf4j
@Component
@RequiredArgsConstructor
public class WithdrawnUserPurger {

    private final EntityManager em;
    private final FileStorageService fileStorage;

    public enum Result { PURGED, SKIPPED_ACTIVE_HOST, NOT_WITHDRAWN }

    @Transactional(propagation = Propagation.REQUIRES_NEW)
    public Result purge(Long userId) {
        return purgeInCurrentTransaction(userId);
    }

    /** 즉시 탈퇴는 계정 비활성화와 파기를 같은 트랜잭션에서 수행한다. */
    @Transactional(propagation = Propagation.MANDATORY)
    public Result purgeInCurrentTransaction(Long userId) {
        User user = em.find(User.class, userId);
        if (user == null || !user.isDeleted()) return Result.NOT_WITHDRAWN;

        List<GroupRoom> hosted = em.createQuery("select r from GroupRoom r where r.host.id = :u", GroupRoom.class)
                .setParameter("u", userId).getResultList();
        boolean hostsLiveRoom = hosted.stream().anyMatch(r -> !r.isDeleted()
                && r.getMembers().stream().anyMatch(m -> !m.getUser().getId().equals(userId) && !m.getUser().isDeleted()));
        if (hostsLiveRoom) {
            log.warn("Retention: user {} still hosts an active room — skipped (manual check needed)", userId);
            return Result.SKIPPED_ACTIVE_HOST;
        }

        // 1) 이 사람이 방장인 방(탈퇴 시 남은 사람이 없어 삭제 처리된 방) — 방과 그 안의 모든 것
        List<String> roomIds = hosted.stream().map(GroupRoom::getId).toList();
        if (!roomIds.isEmpty()) {
            for (String entity : List.of("RoomComment", "RoomSharedEvent", "RoomInviteCode", "RoomInvite", "RoomAvailability", "GroupMember")) {
                em.createQuery("delete from " + entity + " x where x.room.id in :rooms").setParameter("rooms", roomIds).executeUpdate();
            }
            em.createQuery("delete from GroupRoom r where r.id in :rooms").setParameter("rooms", roomIds).executeUpdate();
        }

        // 2) 다른 사람 방에 남긴 것
        bulk("delete from RoomComment x where x.author.id = :u", userId);
        bulk("delete from RoomSharedEvent x where x.author.id = :u", userId);
        bulk("delete from RoomInviteCode x where x.createdBy.id = :u", userId);
        bulk("delete from RoomInvite x where x.inviter.id = :u or x.target.id = :u", userId);
        bulk("delete from RoomAvailability x where x.user.id = :u", userId);
        bulk("delete from GroupMember x where x.user.id = :u", userId);

        // 3) 친구 관계 (내가 맺은 것, 남이 나를 맺은 것 모두)
        bulk("delete from CategoryShareRequest x where x.requester.id = :u or x.recipient.id = :u", userId);
        bulk("delete from FriendRelationship x where x.owner.id = :u or x.target.id = :u", userId);

        // 4) 공유방(커플·군대): 혼자 남았던 방은 삭제, 다른 사람이 있으면 멤버에서만 뺀다
        List<SharedSyncRoom> affected = em.createQuery(
                "select s from SharedSyncRoom s where s.ownerId = :u or s.updatedBy = :u or cast(s.memberUserIds as string) like :candidate",
                SharedSyncRoom.class)
                .setParameter("u", userId).setParameter("candidate", "%" + userId + "%").getResultList();
        for (SharedSyncRoom room : affected) {
            if (!room.isMember(userId) && !room.isOwner(userId) && !userId.equals(room.getUpdatedBy())) continue;
            room.removeDeletedUser(userId);
            if (room.getMemberUserIds().isEmpty()) em.remove(room);
        }

        // 5) 업로드 파일 — 디스크 파일까지
        List<UploadedFile> files = em.createQuery("select f from UploadedFile f where f.ownerId = :u", UploadedFile.class)
                .setParameter("u", userId).getResultList();
        List<String> fileNames = new ArrayList<>(files.stream().map(UploadedFile::getFileName).toList());
        bulk("delete from UploadedFile f where f.ownerId = :u", userId);

        // 6) 개인 데이터
        bulk("delete from RefreshToken x where x.user.id = :u", userId);
        bulk("delete from DeviceToken x where x.userId = :u", userId);
        bulk("delete from LoginHistory x where x.userId = :u", userId);
        bulk("delete from UserAppData x where x.user.id = :u", userId);
        bulk("delete from Category x where x.user.id = :u", userId);
        bulk("delete from ScheduleItem x where x.user.id = :u", userId);
        bulk("delete from TrashItem x where x.user.id = :u", userId);

        // 7) 사용자 행
        em.flush();
        em.createQuery("delete from User u where u.id = :u").setParameter("u", userId).executeUpdate();

        // 디스크 파일은 DB 삭제가 커밋된 뒤에만 지운다 (롤백되면 파일은 그대로 남아 데이터와 어긋나지 않음)
        TransactionSynchronizationManager.registerSynchronization(new TransactionSynchronization() {
            @Override
            public void afterCommit() {
                fileNames.forEach(fileStorage::deleteQuietly);
            }
        });
        log.info("Retention: purged withdrawn user {} ({} files)", userId, fileNames.size());
        return Result.PURGED;
    }

    private void bulk(String jpql, Long userId) {
        em.createQuery(jpql).setParameter("u", userId).executeUpdate();
    }
}
