package com.haruchip.domain.group.service;

import com.haruchip.domain.group.dto.RoomDtos.AvailabilityRequest;
import com.haruchip.domain.group.dto.RoomDtos.CommentRequest;
import com.haruchip.domain.group.dto.RoomDtos.CommentResponse;
import com.haruchip.domain.group.dto.RoomDtos.CreateRoomRequest;
import com.haruchip.domain.group.dto.RoomDtos.EventRequest;
import com.haruchip.domain.group.dto.RoomDtos.EventResponse;
import com.haruchip.domain.group.dto.RoomDtos.InviteCodeResponse;
import com.haruchip.domain.group.dto.RoomDtos.JoinRoomRequest;
import com.haruchip.domain.group.dto.RoomDtos.JoinRoomResponse;
import com.haruchip.domain.group.dto.RoomDtos.MemberProfile;
import com.haruchip.domain.group.dto.RoomDtos.MemberResponse;
import com.haruchip.domain.group.dto.RoomDtos.PayoutRequest;
import com.haruchip.domain.group.dto.RoomDtos.PayoutResponse;
import com.haruchip.domain.group.dto.RoomDtos.RoomResponse;
import com.haruchip.domain.group.dto.RoomDtos.UpdateMemberRequest;
import com.haruchip.domain.group.entity.GroupMember;
import com.haruchip.domain.group.entity.GroupRole;
import com.haruchip.domain.group.entity.GroupRoom;
import com.haruchip.domain.group.entity.RoomAvailability;
import com.haruchip.domain.group.entity.RoomComment;
import com.haruchip.domain.group.entity.RoomInviteCode;
import com.haruchip.domain.group.entity.RoomSharedEvent;
import com.haruchip.domain.group.repository.GroupRoomRepository;
import com.haruchip.domain.group.repository.RoomAvailabilityRepository;
import com.haruchip.domain.group.repository.RoomCommentRepository;
import com.haruchip.domain.group.repository.RoomInviteCodeRepository;
import com.haruchip.domain.group.repository.RoomSharedEventRepository;
import com.haruchip.domain.user.entity.User;
import com.haruchip.domain.user.service.UserService;
import com.haruchip.global.error.BusinessException;
import com.haruchip.global.error.ErrorCode;
import lombok.RequiredArgsConstructor;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

import java.security.SecureRandom;
import java.time.Clock;
import java.time.LocalDateTime;
import java.time.OffsetDateTime;
import java.time.ZoneOffset;
import java.time.format.DateTimeParseException;
import java.util.ArrayList;
import java.util.Comparator;
import java.util.HashSet;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Locale;
import java.util.Map;
import java.util.Set;
import java.util.TreeMap;
import java.util.UUID;

/**
 * 모임방 — Firestore scheduleRooms/inviteCodes + firestore.rules 의 접근 제어를 서버 로직으로 옮김.
 *
 * <ul>
 *   <li>모든 조회·수정은 "그 방 멤버"만. 멤버가 아니면 방 존재 여부도 숨기려고 404(R001)를 준다.</li>
 *   <li>방 설정 변경(확정일·색·초대코드 재발급·삭제)은 방장/부방장만.</li>
 *   <li>가능 시간·내 프로필은 각자 자기 것만.</li>
 *   <li>초대코드는 여러 명이 쓸 수 있고 7일 후 만료.</li>
 * </ul>
 */
@Service
@RequiredArgsConstructor
@Transactional(readOnly = true)
public class RoomService {

    private static final String CODE_CHARS = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789";
    private static final SecureRandom RANDOM = new SecureRandom();

    private final GroupRoomRepository roomRepository;
    private final RoomInviteCodeRepository codeRepository;
    private final RoomAvailabilityRepository availabilityRepository;
    private final RoomCommentRepository commentRepository;
    private final RoomSharedEventRepository eventRepository;
    private final UserService userService;
    private final Clock clock;
    private final com.haruchip.domain.user.repository.UserRepository users;
    private final com.haruchip.domain.group.repository.RoomInviteRepository inviteRepository;

    // ───────────── 조회 ─────────────

    public List<RoomResponse> myRooms(Long meId) {
        return roomRepository.findAllByMemberUserId(meId).stream().map(this::toResponse).toList();
    }

    public RoomResponse get(Long meId, String roomId) {
        return toResponse(memberRoom(meId, roomId));
    }

    // ───────────── 방 생성 / 참가 / 나가기 / 삭제 ─────────────

    @Transactional
    public RoomResponse create(Long meId, CreateRoomRequest req) {
        User me = userService.getActiveUser(meId);
        String code = newCode();
        GroupRoom room = GroupRoom.builder()
                .title(req.name().strip())
                .description(req.description())
                .categoryTag(req.categoryTag())
                .host(me)
                .inviteCode(code)
                .build();
        MemberProfile p = req.member();
        room.addMember(me, p.name(), p.icon(), p.colorHex(), GroupRole.HOST, null);
        roomRepository.save(room);
        codeRepository.save(new RoomInviteCode(code, room, me, now()));
        return toResponse(room);
    }

    @Transactional
    public JoinRoomResponse join(Long meId, JoinRoomRequest req) {
        String code = req.code().strip().toUpperCase(Locale.ROOT);
        RoomInviteCode invite = codeRepository.findById(code).orElse(null);
        if (invite == null || invite.getRoom().isDeleted()) return new JoinRoomResponse("notFound", null);
        GroupRoom room = invite.getRoom();
        if (!invite.isValidFor(room.getId(), now())) return new JoinRoomResponse("expired", null);
        var pendingInvite = inviteRepository.findPending(room.getId(), meId);
        if (room.isMember(meId)) {
            pendingInvite.ifPresent(i -> i.respond(com.haruchip.domain.group.entity.RoomInvite.Status.ACCEPTED, now()));
            return new JoinRoomResponse("alreadyMember", room.getId());
        }
        // 강퇴된 사람은 존재 자체를 숨긴다 — 단, 방장이 다시 초대한 사람은 합류할 수 있다
        if (room.isBanned(meId) && pendingInvite.isEmpty()) return new JoinRoomResponse("notFound", null);
        room.unban(meId);
        User me = userService.getActiveUser(meId);
        MemberProfile p = req.member();
        room.addMember(me, p.name(), p.icon(), p.colorHex(), GroupRole.MEMBER, code);
        pendingInvite.ifPresent(i -> i.respond(com.haruchip.domain.group.entity.RoomInvite.Status.ACCEPTED, now()));
        return new JoinRoomResponse("joined", room.getId());
    }

    @Transactional
    public void leave(Long meId, String roomId) {
        GroupRoom room = memberRoom(meId, roomId);
        if (room.isHost(meId)) throw new BusinessException(ErrorCode.ROOM_HOST_CANNOT_LEAVE);
        room.getMembers().removeIf(m -> m.getUser().getId().equals(meId));
        availabilityRepository.findByRoomIdAndUserId(roomId, meId).ifPresent(availabilityRepository::delete);
    }

    /** 방 삭제(방장) — Soft Delete. 목록에서 사라지고 초대코드로도 못 들어온다. */
    @Transactional
    public void delete(Long meId, String roomId) {
        GroupRoom room = memberRoom(meId, roomId);
        if (!room.isHost(meId)) throw new BusinessException(ErrorCode.ROOM_FORBIDDEN);
        room.softDelete(now());
    }

    /**
     * 멤버 내보내기 — 방장은 누구든(자기 제외), 부방장은 일반 멤버만 (보안 리뷰 M-8).
     * 예전엔 화면에서만 지워지고 서버에는 멤버로 남아 데이터를 계속 볼 수 있었다.
     */
    @Transactional
    public void kick(Long meId, String roomId, Long targetId) {
        GroupRoom room = managedRoom(meId, roomId);
        GroupMember me = room.findMember(meId).orElseThrow();
        GroupMember target = room.findMember(targetId)
                .orElseThrow(() -> new BusinessException(ErrorCode.ROOM_MEMBER_NOT_FOUND));
        if (meId.equals(targetId) || target.getRole() == GroupRole.HOST
                || (me.getRole() != GroupRole.HOST && target.getRole() == GroupRole.SUB_HOST)) {
            throw new BusinessException(ErrorCode.ROOM_CANNOT_MANAGE_TARGET);
        }
        room.removeMember(targetId);
        room.ban(targetId);   // 같은 코드로 바로 재입장하지 못하게 차단 목록에 기록
        availabilityRepository.findByRoomIdAndUserId(roomId, targetId).ifPresent(availabilityRepository::delete);
    }

    /** 부방장 지정/해제 — 방장만 */
    @Transactional
    public MemberResponse changeRole(Long meId, String roomId, Long targetId, String role) {
        GroupRoom room = memberRoom(meId, roomId);
        if (!room.isHost(meId)) throw new BusinessException(ErrorCode.ROOM_FORBIDDEN);
        GroupMember target = room.findMember(targetId)
                .orElseThrow(() -> new BusinessException(ErrorCode.ROOM_MEMBER_NOT_FOUND));
        if (target.getRole() == GroupRole.HOST) throw new BusinessException(ErrorCode.ROOM_CANNOT_MANAGE_TARGET);
        target.changeRole(GroupRole.valueOf(role));
        return toMember(target, room);
    }

    /** 방장 위임 — 방장만 */
    @Transactional
    public void transferHost(Long meId, String roomId, Long newHostId) {
        GroupRoom room = memberRoom(meId, roomId);
        if (!room.isHost(meId)) throw new BusinessException(ErrorCode.ROOM_FORBIDDEN);
        if (meId.equals(newHostId)) return;
        GroupMember target = room.findMember(newHostId)
                .orElseThrow(() -> new BusinessException(ErrorCode.ROOM_MEMBER_NOT_FOUND));
        room.transferHost(target);
    }

    /** 초대코드 즉시 폐기 — 유출됐을 때 (방장/부방장). 새 코드는 재발급 API 로 */
    @Transactional
    public void revokeCode(Long meId, String roomId) {
        GroupRoom room = managedRoom(meId, roomId);
        if (room.getInviteCode() != null) {
            codeRepository.findById(room.getInviteCode()).ifPresent(c -> c.expire(now()));
            room.clearInviteCode();
        }
    }

    @Transactional
    public InviteCodeResponse reissueCode(Long meId, String roomId) {
        GroupRoom room = managedRoom(meId, roomId);
        String code = newCode();
        RoomInviteCode invite = codeRepository.save(new RoomInviteCode(code, room, userService.getActiveUser(meId), now()));
        // 이전 코드는 즉시 무효화 (예전엔 재발급해도 옛 코드가 7일간 계속 유효했다)
        if (room.getInviteCode() != null) codeRepository.findById(room.getInviteCode()).ifPresent(c -> c.expire(now()));
        room.rotateInviteCode(code);
        return new InviteCodeResponse(code, invite.getExpiresAt().toInstant(ZoneOffset.UTC));
    }

    // ───────────── 방 안의 데이터 ─────────────

    @Transactional
    public void setMyAvailability(Long meId, String roomId, AvailabilityRequest req) {
        GroupRoom room = memberRoom(meId, roomId);
        Map<String, List<Map<String, String>>> dates = new TreeMap<>();
        if (req.dates() == null) throw new BusinessException(ErrorCode.INVALID_INPUT);
        req.dates().forEach((date, slots) -> {
            List<Map<String, String>> list = new ArrayList<>();
            if (slots != null) {
                for (var s : slots) {
                    // null 슬롯/null 시각은 Map.of 에서 NPE(500)가 되므로 400 으로 거절
                    if (s == null || s.start() == null || s.end() == null) throw new BusinessException(ErrorCode.INVALID_INPUT);
                    list.add(Map.of("start", s.start(), "end", s.end()));
                }
            }
            dates.put(date, list);
        });
        availabilityRepository.findByRoomIdAndUserId(roomId, meId).ifPresentOrElse(
                a -> a.replaceDates(dates),
                () -> availabilityRepository.save(new RoomAvailability(room, userService.getActiveUser(meId), dates)));
    }

    @Transactional
    public void confirmDate(Long meId, String roomId, String date) {
        managedRoom(meId, roomId).confirmDate(date);
    }

    @Transactional
    public void changeColor(Long meId, String roomId, String hex) {
        if (hex != null) managedRoom(meId, roomId).changeCommonColor(hex.toUpperCase(Locale.ROOT));
    }

    @Transactional
    public MemberResponse updateMyMember(Long meId, String roomId, UpdateMemberRequest req) {
        GroupRoom room = memberRoom(meId, roomId);
        GroupMember m = room.findMember(meId).orElseThrow();
        m.updateProfile(req.name() == null ? null : req.name().strip(), req.icon(), req.colorHex());
        return toMember(m, room);
    }

    /**
     * 내가 송금 받을 정보 — 본인 것만 바꿀 수 있다(토큰 기준). 계좌 3칸은 모두 채우거나 모두 비운다.
     * 하루칩은 돈을 직접 다루지 않는다: 같은 방 멤버에게 표시·복사·송금 앱 열기에만 쓴다.
     */
    @Transactional
    public MemberResponse updateMyPayout(Long meId, String roomId, PayoutRequest req) {
        GroupRoom room = memberRoom(meId, roomId);
        GroupMember m = room.findMember(meId).orElseThrow();
        String bank = blankToNull(req.bankName());
        String account = blankToNull(req.accountNumber());
        String holder = blankToNull(req.accountHolder());
        String kakao = blankToNull(req.kakaoPayLink());
        int filled = (bank == null ? 0 : 1) + (account == null ? 0 : 1) + (holder == null ? 0 : 1);
        if (filled != 0 && filled != 3) throw new BusinessException(ErrorCode.INVALID_INPUT);

        Map<String, Object> payout = new LinkedHashMap<>();
        if (filled == 3) {
            payout.put("bankName", bank);
            payout.put("accountNumber", account);
            payout.put("accountHolder", holder);
        }
        if (kakao != null) payout.put("kakaoPayLink", kakao);
        m.updatePayout(payout.isEmpty() ? null : payout);
        return toMember(m, room);
    }

    private static String blankToNull(String v) {
        if (v == null) return null;
        String t = v.strip();
        return t.isEmpty() ? null : t;
    }

    @Transactional
    public CommentResponse addComment(Long meId, String roomId, CommentRequest req) {
        GroupRoom room = memberRoom(meId, roomId);
        GroupMember m = room.findMember(meId).orElseThrow();
        String id = freeId(req.id(), commentRepository.existsById(nullSafe(req.id())));
        // 작성자 이름/아이콘은 요청 본문이 아니라 서버의 멤버 정보로 채운다 (사칭 방지)
        RoomComment c = commentRepository.save(RoomComment.builder()
                .id(id).room(room).author(m.getUser())
                .authorName(m.getNickname()).authorIcon(m.getIcon())
                .content(req.content().strip())
                .build());
        return toComment(c);
    }

    @Transactional
    public EventResponse addEvent(Long meId, String roomId, EventRequest req) {
        GroupRoom room = memberRoom(meId, roomId);
        Set<String> memberIds = new HashSet<>();
        room.getMembers().forEach(mm -> memberIds.add(mm.getUser().getPublicId()));
        List<String> participants = req.participantUids() == null ? List.of()
                : req.participantUids().stream().filter(memberIds::contains).distinct().toList();
        String id = freeId(req.id(), eventRepository.existsById(nullSafe(req.id())));
        RoomSharedEvent e = eventRepository.save(RoomSharedEvent.builder()
                .id(id).room(room).author(room.findMember(meId).orElseThrow().getUser())
                .title(req.title().strip())
                .date(parseWallClock(req.date()))
                .endDate(req.endDate() == null || req.endDate().isBlank() ? null : parseWallClock(req.endDate()))
                .time(req.isAllDay() ? null : req.time())
                .allDay(req.isAllDay())
                .location(req.location()).memo(req.memo())
                .participantUids(participants)
                .sharedGroupEvent(req.isSharedGroupEvent())
                .build());
        e.linkTo(req.linkedCategoryId(), req.linkedCategoryKey(), req.linkedEntityId(),
                req.isSharedOwner() == null || req.isSharedOwner(), req.detachedFromShared());
        return toEvent(e);
    }

    /** 일정 삭제 — 작성자 또는 방장/부방장만 */
    @Transactional
    public void removeEvent(Long meId, String roomId, String eventId) {
        GroupRoom room = memberRoom(meId, roomId);
        RoomSharedEvent e = eventRepository.findById(eventId)
                .filter(ev -> ev.getRoom().getId().equals(roomId) && !ev.isDeleted())
                .orElseThrow(() -> new BusinessException(ErrorCode.ROOM_EVENT_NOT_FOUND));
        boolean manager = room.findMember(meId).map(m -> m.getRole().canManageRoom()).orElse(false);
        if (!e.getAuthor().getId().equals(meId) && !manager) throw new BusinessException(ErrorCode.ROOM_FORBIDDEN);
        e.softDelete(now());
    }

    // ───────────── 내부 ─────────────

    private GroupRoom memberRoom(Long meId, String roomId) {
        return roomRepository.findById(roomId)
                .filter(r -> !r.isDeleted() && r.isMember(meId))
                .orElseThrow(() -> new BusinessException(ErrorCode.ROOM_NOT_FOUND));
    }

    private GroupRoom managedRoom(Long meId, String roomId) {
        GroupRoom room = memberRoom(meId, roomId);
        boolean manager = room.findMember(meId).map(m -> m.getRole().canManageRoom()).orElse(false);
        if (!manager) throw new BusinessException(ErrorCode.ROOM_FORBIDDEN);
        return room;
    }

    private String newCode() {
        for (int i = 0; i < 20; i++) {
            StringBuilder sb = new StringBuilder("HC-");
            for (int j = 0; j < 6; j++) sb.append(CODE_CHARS.charAt(RANDOM.nextInt(CODE_CHARS.length())));
            if (!codeRepository.existsById(sb.toString())) return sb.toString();
        }
        throw new IllegalStateException("invite code space exhausted");
    }

    /** 클라이언트가 만든 ID 를 쓰되, 이미 있으면(다른 방/사용자와 충돌) 서버가 새로 만든다 */
    private static String freeId(String requested, boolean exists) {
        return (requested == null || requested.isBlank() || exists) ? UUID.randomUUID().toString() : requested;
    }

    private static String nullSafe(String id) {
        return id == null ? "" : id;
    }

    /** Dart toIso8601String() (오프셋 없음) 또는 'Z'/오프셋 포함 문자열 → 벽시계 시각 */
    static LocalDateTime parseWallClock(String raw) {
        try {
            return LocalDateTime.parse(raw);
        } catch (DateTimeParseException e) {
            try {
                return OffsetDateTime.parse(raw).toLocalDateTime();
            } catch (DateTimeParseException e2) {
                throw new BusinessException(ErrorCode.INVALID_INPUT, "날짜 형식이 올바르지 않습니다.");
            }
        }
    }

    private LocalDateTime now() {
        return LocalDateTime.now(clock);
    }

    private RoomResponse toResponse(GroupRoom room) {
        List<MemberResponse> members = room.getMembers().stream()
                .sorted(Comparator.comparing((GroupMember m) -> m.getRole() != GroupRole.HOST)
                        .thenComparing(GroupMember::getId, Comparator.nullsLast(Comparator.naturalOrder())))
                .map(m -> toMember(m, room)).toList();

        Map<String, Map<String, List<Map<String, String>>>> availability = new LinkedHashMap<>();
        Map<String, List<String>> dates = new TreeMap<>();
        Set<Long> memberIds = new HashSet<>();
        room.getMembers().forEach(m -> memberIds.add(m.getUser().getId()));
        for (RoomAvailability a : availabilityRepository.findAllByRoomId(room.getId())) {
            if (!memberIds.contains(a.getUser().getId())) continue;   // 나간 멤버의 기록은 숨김
            String uid = a.getUser().getPublicId();
            availability.put(uid, a.getDates());
            a.getDates().keySet().forEach(d -> dates.computeIfAbsent(d, k -> new ArrayList<>()).add(uid));
        }
        String code = room.getInviteCode();
        var expires = code == null ? null : codeRepository.findById(code)
                .map(c -> c.getExpiresAt().toInstant(ZoneOffset.UTC)).orElse(null);
        return new RoomResponse(
                room.getId(), room.getTitle(), room.getDescription(), room.getCategoryTag(), code, expires,
                room.getCommonColorHex(), room.getHost().getPublicId(), room.getConfirmedDate(),
                room.getCreatedAt() == null ? null : room.getCreatedAt().toInstant(ZoneOffset.UTC),
                members, dates, availability,
                recentComments(room.getId()),
                eventRepository.findTop500ByRoomIdAndDeletedFalseOrderByDateAsc(room.getId()).stream().map(this::toEvent).toList());
    }

    /** 최근 200개 댓글을 오래된 순으로 */
    private List<CommentResponse> recentComments(String roomId) {
        List<CommentResponse> list = new ArrayList<>(commentRepository.findTop200ByRoomIdOrderByCreatedAtDesc(roomId)
                .stream().map(this::toComment).toList());
        java.util.Collections.reverse(list);
        return list;
    }

    private MemberResponse toMember(GroupMember m, GroupRoom room) {
        return new MemberResponse(m.getUser().getPublicId(), m.getNickname(), m.getIcon(), m.getColorHex(),
                m.getRole() == GroupRole.HOST, m.getRole() == GroupRole.SUB_HOST, m.getRole().name().toLowerCase(Locale.ROOT),
                toPayout(m.getPayout()));
    }

    private static PayoutResponse toPayout(Map<String, Object> p) {
        if (p == null || p.isEmpty()) return null;
        return new PayoutResponse(str(p.get("bankName")), str(p.get("accountNumber")),
                str(p.get("accountHolder")), str(p.get("kakaoPayLink")));
    }

    private static String str(Object v) {
        return v instanceof String s && !s.isBlank() ? s : null;
    }

    private CommentResponse toComment(RoomComment c) {
        return new CommentResponse(c.getId(), c.getAuthor().getPublicId(), c.getAuthorName(), c.getAuthorIcon(),
                c.getContent(), c.getCreatedAt() == null ? null : c.getCreatedAt().toInstant(ZoneOffset.UTC));
    }

    private List<String> publicParticipants(RoomSharedEvent event) {
        if (event.getParticipantUids() == null) return List.of();
        return event.getParticipantUids().stream().flatMap(uid -> {
            if (uid.matches("[0-9]{1,19}")) {
                try { return users.findById(Long.valueOf(uid)).stream().map(u -> u.getPublicId()); }
                catch (NumberFormatException ignored) { return java.util.stream.Stream.<String>empty(); }
            }
            return uid.matches(com.haruchip.domain.user.service.PublicUserIds.PATTERN)
                    ? java.util.stream.Stream.of(uid) : java.util.stream.Stream.<String>empty();
        }).toList();
    }

    private EventResponse toEvent(RoomSharedEvent e) {
        return new EventResponse(e.getId(), e.getRoom().getId(), e.getTitle(), e.getAuthor().getPublicId(),
                e.getDate().toString(), e.getEndDate() == null ? null : e.getEndDate().toString(), e.getTime(),
                e.isAllDay(), e.getLocation(), e.getMemo(), publicParticipants(e),
                e.isSharedGroupEvent(), e.isDeleted(),
                e.getLinkedCategoryId(), e.getLinkedCategoryKey(), e.getLinkedEntityId(),
                e.isSharedOwner(), e.isDetachedFromShared());
    }
}
