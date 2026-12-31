package com.haruchip.domain.group.dto;

import com.fasterxml.jackson.annotation.JsonInclude;
import com.fasterxml.jackson.annotation.JsonProperty;
import jakarta.validation.Valid;
import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.NotNull;
import jakarta.validation.constraints.Pattern;
import jakarta.validation.constraints.Size;

import java.time.Instant;
import java.util.List;
import java.util.Map;

/** 모임방 API 요청/응답 DTO 모음 (Flutter ScheduleRoom / RoomMember / NoticeComment / RoomSharedEvent 규격) */
public final class RoomDtos {

    private RoomDtos() {
    }

    public static final String COLOR_HEX = "^#([0-9A-Fa-f]{6}|[0-9A-Fa-f]{8})$";

    /** 방 안에서 쓸 내 프로필 */
    public record MemberProfile(
            @NotBlank @Size(max = 20) String name,
            @Size(max = 64) String icon,
            @Pattern(regexp = COLOR_HEX) String colorHex
    ) {
    }

    public record CreateRoomRequest(
            @NotBlank @Size(max = 50) String name,
            @Size(max = 500) String description,
            @Size(max = 20) String categoryTag,
            @NotNull @Valid MemberProfile member
    ) {
    }

    public record JoinRoomRequest(
            @NotBlank @Size(max = 16) String code,
            @NotNull @Valid MemberProfile member
    ) {
    }

    /** result: joined | alreadyMember | notFound | expired (Flutter JoinRoomResult 이름과 동일) */
    public record JoinRoomResponse(String result, String roomId) {
    }

    public record TimeSlot(
            @NotNull @Pattern(regexp = "^([01]\\d|2[0-3]):[0-5]\\d|24:00$") String start,
            @NotNull @Pattern(regexp = "^([01]\\d|2[0-3]):[0-5]\\d|24:00$") String end
    ) {
    }

    /** dates: {"2026-12-24": [{"start":"19:00","end":"22:00"}]} — [] 는 하루 종일 */
    public record AvailabilityRequest(
            @NotNull @Size(max = 400) Map<
                    @Pattern(regexp = "^\\d{4}-\\d{2}-\\d{2}$") String,
                    @Size(max = 24) List<@Valid TimeSlot>> dates
    ) {
    }

    /** date 가 null 이면 확정 취소 */
    public record ConfirmDateRequest(@Pattern(regexp = "^\\d{4}-\\d{2}-\\d{2}$") String date) {
    }

    public record CommentRequest(
            @Size(max = 64) String id,
            @NotBlank @Size(max = 1000) String content
    ) {
    }

    public record EventRequest(
            @Size(max = 64) String id,
            @NotBlank @Size(max = 200) String title,
            @NotBlank @Size(max = 40) String date,
            @Size(max = 40) String endDate,
            @Pattern(regexp = "^([01]\\d|2[0-3]):[0-5]\\d$") String time,
            @JsonProperty("isAllDay") boolean isAllDay,
            @Size(max = 200) String location,
            @Size(max = 1000) String memo,
            @Size(max = 100) List<@Size(max = 36) String> participantUids,
            @JsonProperty("isSharedGroupEvent") boolean isSharedGroupEvent,
            @Size(max = 64) String linkedCategoryId,
            @Size(max = 64) String linkedCategoryKey,
            @Size(max = 64) String linkedEntityId,
            /** 생략하면 true (기본: 내가 만든 일정의 주인) */
            @JsonProperty("isSharedOwner") Boolean isSharedOwner,
            @JsonProperty("detachedFromShared") boolean detachedFromShared
    ) {
    }

    public record UpdateMemberRequest(
            @Size(min = 1, max = 20) String name,
            @Size(max = 64) String icon,
            @Pattern(regexp = COLOR_HEX) String colorHex
    ) {
    }

    /**
     * PUT /api/rooms/{id}/members/me/payout — 내가 송금 받을 정보.
     * 하루칩은 돈을 다루지 않는다: 표시·복사·토스/카카오페이 앱 열기에만 쓴다.
     * 계좌 3칸은 모두 채우거나 모두 비워야 하고, 전부 비우면 등록 정보를 지운다.
     */
    public record PayoutRequest(
            @Size(max = 20) String bankName,
            @Pattern(regexp = "^[0-9-]{6,30}$") String accountNumber,
            @Size(max = 20) String accountHolder,
            @Pattern(regexp = KAKAOPAY_LINK) String kakaoPayLink
    ) {
    }

    /** 카카오페이 송금코드 링크 — 이 형식만 허용 (임의 URL 을 앱이 열지 않도록) */
    public static final String KAKAOPAY_LINK = "^https://qr\\.kakaopay\\.com/[A-Za-z0-9]{1,64}$";

    @JsonInclude(JsonInclude.Include.NON_NULL)
    public record PayoutResponse(String bankName, String accountNumber, String accountHolder, String kakaoPayLink) {
    }

    /** PUT /api/rooms/{id}/members/{uid}/role — "SUB_HOST" 또는 "MEMBER" */
    public record RoleRequest(@NotBlank @Pattern(regexp = "^(SUB_HOST|MEMBER)$") String role) {
    }

    /** POST /api/rooms/{id}/host — 새 방장 */
    public record TransferHostRequest(@NotBlank @Pattern(regexp = com.haruchip.domain.user.service.PublicUserIds.PATTERN) String newHostUid) {
    }

    public record UpdateRoomRequest(@Pattern(regexp = COLOR_HEX) String sharedEventColorHex) {
    }

    public record InviteCodeResponse(String inviteCode, Instant expiresAt) {
    }

    // ── 응답 ──

    @JsonInclude(JsonInclude.Include.NON_NULL)
    public record MemberResponse(String uid, String name, String icon, String colorHex,
                                 @JsonProperty("isHost") boolean isHost,
                                 @JsonProperty("isCoHost") boolean isCoHost, String role,
                                 @JsonInclude(JsonInclude.Include.NON_NULL) PayoutResponse payout) {
    }

    @JsonInclude(JsonInclude.Include.NON_NULL)
    public record CommentResponse(String id, String authorUid, String authorName, String authorIcon,
                                  String content, Instant createdAt) {
    }

    @JsonInclude(JsonInclude.Include.NON_NULL)
    public record EventResponse(String id, String roomId, String title, String authorUid,
                                String date, String endDate, String time,
                                @JsonProperty("isAllDay") boolean isAllDay,
                                String location, String memo, List<String> participantUids,
                                @JsonProperty("isSharedGroupEvent") boolean isSharedGroupEvent,
                                @JsonProperty("isDeleted") boolean isDeleted,
                                String linkedCategoryId, String linkedCategoryKey, String linkedEntityId,
                                @JsonProperty("isSharedOwner") boolean isSharedOwner,
                                @JsonProperty("detachedFromShared") boolean detachedFromShared) {
    }

    /**
     * Flutter ScheduleRoom 로 바로 변환 가능한 방 전체 스냅샷.
     * dates = {날짜: [가능한 멤버 uid...]} (화면용), availability = {uid: {날짜: [시간대]}} (상세)
     */
    @JsonInclude(JsonInclude.Include.NON_NULL)
    public record RoomResponse(
            String id, String name, String description, String categoryTag, String inviteCode,
            Instant inviteCodeExpiresAt, String sharedEventColorHex, String hostUid, String confirmedDate,
            Instant createdAt, List<MemberResponse> members, Map<String, List<String>> dates,
            Map<String, Map<String, List<Map<String, String>>>> availability,
            List<CommentResponse> meetingComments, List<EventResponse> events
    ) {
    }

    // ───────────── 모임 초대 (정식 API) ─────────────

    /**
     * 방장/부방장이 친구를 초대 — 공개 ID 로 지정한다.
     * 앱은 {@code friendUids}(여러 명)를 보내고, 한 명만 지정할 땐 {@code targetUserId} 도 쓸 수 있다.
     */
    public record InviteRequest(
            @Size(max = 64) String targetUserId,
            @Size(max = 50) List<@NotBlank @Size(max = 64) String> friendUids
    ) {
        public List<String> targets() {
            java.util.LinkedHashSet<String> all = new java.util.LinkedHashSet<>();
            if (targetUserId != null && !targetUserId.isBlank()) all.add(targetUserId.strip());
            if (friendUids != null) friendUids.forEach(u -> all.add(u.strip()));
            return List.copyOf(all);
        }
    }

    /** 수락할 때 방 안에서 쓸 내 프로필 */
    public record AcceptInviteRequest(@NotNull @Valid MemberProfile member) {
    }

    @JsonInclude(JsonInclude.Include.NON_NULL)
    public record InviteResponse(
            String id,
            String roomId,
            String roomTitle,
            /** 앱 규격 이름 (roomTitle 과 같은 값) */
            String roomName,
            String categoryTag,
            String inviterName,
            String inviterUid,
            /** 받은 초대에만: 이 코드로 /api/rooms/join 하면 합류하고 초대가 수락 처리된다 */
            String inviteCode,
            String status,
            /** incoming(내가 받음) | outgoing(내가 보냄) */
            String direction,
            com.haruchip.domain.user.dto.PublicUserResponse inviter,
            com.haruchip.domain.user.dto.PublicUserResponse target,
            Instant createdAt
    ) {
    }
}
