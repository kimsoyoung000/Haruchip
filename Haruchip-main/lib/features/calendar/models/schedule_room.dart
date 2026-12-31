import 'package:flutter/material.dart';

import '../../../models/group/group_room.dart';

export '../../../models/group/group_room.dart';

const Object _unset = Object();

/// 50종 파스텔톤 프리셋 컬러 팔레트 (중복 방지 1인 1컬러 시스템)
const List<String> kPreset50PastelColors = [
  '#FFD1DC', '#FFE4E1', '#FFD8BE', '#FFE5D9', '#FFF1E6',
  '#FDE2E4', '#FAD2E1', '#E2ECE9', '#BEE1E6', '#DFE7FD',
  '#CDDAFD', '#C5D3E8', '#D0F4DE', '#A9DEF9', '#E4C1F9',
  '#F3C4FB', '#FFDFD3', '#E8DFF5', '#FCF6BD', '#D0F0C0',
  '#B5EAD7', '#C7CEEA', '#FFDAC1', '#FFB7B2', '#E2F0CB',
  '#B5E2FA', '#EDC9FF', '#F9F871', '#98D8AA', '#F7D060',
  '#FF6B6B', '#4D96FF', '#6BCB77', '#FFD93D', '#F47C7C',
  '#F4ABC4', '#59CE8F', '#E1AEFF', '#FFBD80', '#A8D1D1',
  '#9EA1D4', '#FD8A8A', '#F1F7B5', '#A8ECE7', '#8062D6',
  '#9288F8', '#FFB4B4', '#FFDEB4', '#FFF9CA', '#B5F1CC',
];

/// 하위 호환 Type Alias (`RoomMember` -> 단일 표준 `GroupMember`)
typedef RoomMember = GroupMember;

/// 친구로부터 받은 모임 초대 모델 (텍스트 코드 입력 없는 100% 초대 수락 방식)
@immutable
class RoomInvitation {
  const RoomInvitation({
    required this.id,
    required this.roomId,
    required this.roomName,
    required this.categoryTag,
    required this.inviterName,
    required this.createdAt,
    this.inviteCode,
    this.inviterUid,
    this.mailboxRoomCode,
    this.mailboxEntryKey,
  });

  final String id;
  final String roomId;
  final String roomName;
  final String categoryTag;
  final String inviterName;
  final DateTime createdAt;

  /// 서버 합류(`POST /api/rooms/join`)에 사용할 모임방 초대 코드 (온라인 초대 시 포함)
  final String? inviteCode;

  /// 초대를 보낸 친구 UID
  final String? inviterUid;

  /// 공유 우편함 폴백 경로(`/api/shared-rooms/{code}`) 사용 시 우편함 코드·엔트리 키
  final String? mailboxRoomCode;
  final String? mailboxEntryKey;
}

/// 내가 보낸 모임 요청 (수락 전 대기 상태 — 회색/흐린 스타일로 `OOO 요청중...` + [취소] 표시)
@immutable
class SentRoomInvite {
  const SentRoomInvite({
    required this.uid,
    required this.nickname,
    this.tag = '',
    this.avatarIcon = 'simple_chick',
    required this.invitedAt,
  });

  final String uid;
  final String nickname;
  final String tag;
  final String avatarIcon;
  final DateTime invitedAt;

  String get displayLabel => tag.isNotEmpty ? '$nickname#$tag' : nickname;

  Map<String, dynamic> toJson() => {
        'uid': uid,
        'nickname': nickname,
        if (tag.isNotEmpty) 'tag': tag,
        'avatarIcon': avatarIcon,
        'invitedAt': invitedAt.toIso8601String(),
      };

  factory SentRoomInvite.fromJson(Map<String, dynamic> json) {
    return SentRoomInvite(
      uid: json['uid'] as String? ?? '',
      nickname: json['nickname'] as String? ?? '친구',
      tag: json['tag'] as String? ?? '',
      avatarIcon: json['avatarIcon'] as String? ?? 'simple_chick',
      invitedAt: json['invitedAt'] != null
          ? (DateTime.tryParse(json['invitedAt'].toString()) ?? DateTime.now())
          : DateTime.now(),
    );
  }
}

/// 모임 공유 캘린더 전용 일정 모델
@immutable
class RoomSharedEvent {
  const RoomSharedEvent({
    required this.id,
    required this.roomId,
    required this.title,
    required this.authorUid,
    required this.date,
    this.endDate,
    this.time,
    this.isAllDay = false,
    this.location,
    this.memo,
    this.participantUids = const [],
    this.isSharedGroupEvent = false,
    this.linkedCategoryId,
    this.linkedCategoryKey,
    this.linkedEntityId,
    this.isSharedOwner = true,
    this.detachedFromShared = false,
    this.isDeleted = false,
    this.deletedAt,
  });

  final String id;
  final String roomId;
  final String title;
  final String authorUid;
  final DateTime date;
  final DateTime? endDate;
  final String? time;
  final bool isAllDay;
  final String? location;
  final String? memo;

  /// 이 일정에 함께 참여하는 멤버 UID 목록 (2인 이상 시 공통 모임 일정)
  final List<String> participantUids;

  /// 명시적 공통 모임 일정 플래그 (일정 조율 확정 또는 2인 이상 참여)
  final bool isSharedGroupEvent;

  /// 연동된 개인 카테고리 인스턴스 고유 ID (`roomId`와 분리 보관)
  final String? linkedCategoryId;

  /// 연동된 개인 카테고리 템플릿 키 (예: 'travel', 'exam', 'wedding')
  final String? linkedCategoryKey;

  /// `CalendarToCategoryRouter`가 생성/업데이트한 도메인 고유 엔티티 ID
  final String? linkedEntityId;

  /// 현재 사용자가 공유 원본의 작성/소유 주체인지 여부
  final bool isSharedOwner;

  /// 모임 탈퇴·보관 처리 등으로 공유 동기화에서 분리된 로컬 독립 사본 여부
  final bool detachedFromShared;

  /// 실제 캘린더 렌더링 시 공통 모임 대표 컬러를 적용할지 여부
  bool get isEffectiveSharedGroupEvent =>
      isSharedGroupEvent || participantUids.length >= 2;

  final bool isDeleted;
  final DateTime? deletedAt;

  RoomSharedEvent copyWith({
    String? id,
    String? roomId,
    String? title,
    String? authorUid,
    DateTime? date,
    DateTime? endDate,
    String? time,
    bool? isAllDay,
    String? location,
    String? memo,
    List<String>? participantUids,
    bool? isSharedGroupEvent,
    String? linkedCategoryId,
    String? linkedCategoryKey,
    String? linkedEntityId,
    bool? isSharedOwner,
    bool? detachedFromShared,
    bool? isDeleted,
    DateTime? deletedAt,
  }) {
    return RoomSharedEvent(
      id: id ?? this.id,
      roomId: roomId ?? this.roomId,
      title: title ?? this.title,
      authorUid: authorUid ?? this.authorUid,
      date: date ?? this.date,
      endDate: endDate ?? this.endDate,
      time: time ?? this.time,
      isAllDay: isAllDay ?? this.isAllDay,
      location: location ?? this.location,
      memo: memo ?? this.memo,
      participantUids: participantUids ?? this.participantUids,
      isSharedGroupEvent: isSharedGroupEvent ?? this.isSharedGroupEvent,
      linkedCategoryId: linkedCategoryId ?? this.linkedCategoryId,
      linkedCategoryKey: linkedCategoryKey ?? this.linkedCategoryKey,
      linkedEntityId: linkedEntityId ?? this.linkedEntityId,
      isSharedOwner: isSharedOwner ?? this.isSharedOwner,
      detachedFromShared: detachedFromShared ?? this.detachedFromShared,
      isDeleted: isDeleted ?? this.isDeleted,
      deletedAt: deletedAt ?? this.deletedAt,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'roomId': roomId,
        'title': title,
        'authorUid': authorUid,
        'date': date.toIso8601String(),
        if (endDate != null) 'endDate': endDate!.toIso8601String(),
        'time': time,
        'isAllDay': isAllDay,
        'location': location,
        'memo': memo,
        'participantUids': participantUids,
        'isSharedGroupEvent': isSharedGroupEvent,
        if (linkedCategoryId != null) 'linkedCategoryId': linkedCategoryId,
        if (linkedCategoryKey != null) 'linkedCategoryKey': linkedCategoryKey,
        if (linkedEntityId != null) 'linkedEntityId': linkedEntityId,
        'isSharedOwner': isSharedOwner,
        if (detachedFromShared) 'detachedFromShared': true,
        'isDeleted': isDeleted,
        'deletedAt': deletedAt?.toIso8601String(),
      };

  factory RoomSharedEvent.fromJson(Map<String, dynamic> json) {
    return RoomSharedEvent(
      id: json['id'] as String? ?? 'evt-${DateTime.now().microsecondsSinceEpoch}',
      roomId: json['roomId'] as String? ?? '',
      title: json['title'] as String? ?? '',
      authorUid: json['authorUid'] as String? ?? '',
      date: json['date'] != null ? DateTime.parse(json['date'] as String) : DateTime.now(),
      endDate: json['endDate'] != null ? DateTime.tryParse(json['endDate'] as String) : null,
      time: json['time'] as String?,
      isAllDay: json['isAllDay'] as bool? ?? false,
      location: json['location'] as String?,
      memo: json['memo'] as String?,
      participantUids: (json['participantUids'] as List<dynamic>?)
              ?.map((e) => e.toString())
              .toList() ??
          const [],
      isSharedGroupEvent: json['isSharedGroupEvent'] as bool? ?? false,
      linkedCategoryId: json['linkedCategoryId'] as String?,
      linkedCategoryKey: json['linkedCategoryKey'] as String?,
      linkedEntityId: json['linkedEntityId'] as String?,
      isSharedOwner: json['isSharedOwner'] as bool? ?? true,
      detachedFromShared: json['detachedFromShared'] as bool? ?? false,
      isDeleted: json['isDeleted'] as bool? ?? false,
      deletedAt: json['deletedAt'] != null ? DateTime.parse(json['deletedAt'] as String) : null,
    );
  }
}

/// 공지 댓글 모델
@immutable
class NoticeComment {
  const NoticeComment({
    required this.id,
    required this.authorUid,
    required this.authorName,
    required this.authorIcon,
    required this.content,
    required this.createdAt,
  });

  final String id;
  final String authorUid;
  final String authorName;
  final String authorIcon;
  final String content;
  final DateTime createdAt;

  Map<String, dynamic> toJson() => {
        'id': id,
        'authorUid': authorUid,
        'authorName': authorName,
        'authorIcon': authorIcon,
        'content': content,
        'createdAt': createdAt.toIso8601String(),
      };

  factory NoticeComment.fromJson(Map<String, dynamic> json) {
    return NoticeComment(
      id: json['id'] as String? ?? 'cmt-${DateTime.now().microsecondsSinceEpoch}',
      authorUid: json['authorUid'] as String? ?? '',
      authorName: json['authorName'] as String? ?? '',
      authorIcon: json['authorIcon'] as String? ?? '👤',
      content: json['content'] as String? ?? '',
      createdAt: json['createdAt'] != null
          ? DateTime.parse(json['createdAt'] as String)
          : DateTime.now(),
    );
  }
}

/// 모임 게시판 공지 / 메모 모델 (상단 핀 고정 및 읽음 확인, 댓글 지원)
@immutable
class RoomNotice {
  const RoomNotice({
    required this.id,
    required this.authorName,
    required this.authorIcon,
    required this.content,
    required this.createdAt,
    this.authorUid,
    this.isPinned = false,
    this.confirmedMemberUids = const [],
    this.comments = const [],
    this.isDeleted = false,
    this.deletedAt,
  });

  final String id;
  final String authorName;
  final String authorIcon;
  final String content;
  final DateTime createdAt;
  final String? authorUid;
  final bool isPinned;
  final List<String> confirmedMemberUids;
  final List<NoticeComment> comments;
  final bool isDeleted;
  final DateTime? deletedAt;

  RoomNotice copyWith({
    String? id,
    String? authorName,
    String? authorIcon,
    String? content,
    DateTime? createdAt,
    String? authorUid,
    bool? isPinned,
    List<String>? confirmedMemberUids,
    List<NoticeComment>? comments,
    bool? isDeleted,
    DateTime? deletedAt,
  }) {
    return RoomNotice(
      id: id ?? this.id,
      authorName: authorName ?? this.authorName,
      authorIcon: authorIcon ?? this.authorIcon,
      content: content ?? this.content,
      createdAt: createdAt ?? this.createdAt,
      authorUid: authorUid ?? this.authorUid,
      isPinned: isPinned ?? this.isPinned,
      confirmedMemberUids: confirmedMemberUids ?? this.confirmedMemberUids,
      comments: comments ?? this.comments,
      isDeleted: isDeleted ?? this.isDeleted,
      deletedAt: deletedAt ?? this.deletedAt,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'authorName': authorName,
        'authorIcon': authorIcon,
        'content': content,
        'createdAt': createdAt.toIso8601String(),
        'authorUid': authorUid,
        'isPinned': isPinned,
        'confirmedMemberUids': confirmedMemberUids,
        'comments': comments.map((c) => c.toJson()).toList(),
        'isDeleted': isDeleted,
        'deletedAt': deletedAt?.toIso8601String(),
      };

  factory RoomNotice.fromJson(Map<String, dynamic> json) {
    return RoomNotice(
      id: json['id'] as String? ?? 'notice-${DateTime.now().microsecondsSinceEpoch}',
      authorName: json['authorName'] as String? ?? '',
      authorIcon: json['authorIcon'] as String? ?? '📢',
      content: json['content'] as String? ?? '',
      createdAt: json['createdAt'] != null
          ? DateTime.parse(json['createdAt'] as String)
          : DateTime.now(),
      authorUid: json['authorUid'] as String?,
      isPinned: json['isPinned'] as bool? ?? false,
      confirmedMemberUids: (json['confirmedMemberUids'] as List<dynamic>?)
              ?.map((e) => e.toString())
              .toList() ??
          [],
      comments: (json['comments'] as List<dynamic>?)
              ?.map((e) => NoticeComment.fromJson(Map<String, dynamic>.from(e as Map)))
              .toList() ??
          [],
      isDeleted: json['isDeleted'] as bool? ?? false,
      deletedAt: json['deletedAt'] != null ? DateTime.parse(json['deletedAt'] as String) : null,
    );
  }
}

/// 모임 투표 옵션
@immutable
class VoteOption {
  const VoteOption({
    required this.id,
    required this.text,
    this.voterUids = const [],
  });

  final String id;
  final String text;
  final List<String> voterUids;

  int get voteCount => voterUids.length;

  VoteOption copyWith({
    String? id,
    String? text,
    List<String>? voterUids,
  }) {
    return VoteOption(
      id: id ?? this.id,
      text: text ?? this.text,
      voterUids: voterUids ?? this.voterUids,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'text': text,
        'voterUids': voterUids,
      };

  factory VoteOption.fromJson(Map<String, dynamic> json) {
    return VoteOption(
      id: json['id'] as String? ?? '',
      text: json['text'] as String? ?? '',
      voterUids: (json['voterUids'] as List<dynamic>?)?.map((e) => e.toString()).toList() ?? [],
    );
  }
}

/// 모임 투표 모델 (타이머, 마감 기한, 복수/익명 투표 지원)
@immutable
class RoomVote {
  const RoomVote({
    required this.id,
    required this.title,
    this.description,
    this.authorUid,
    this.allowMultiple = false,
    this.isAnonymous = false,
    required this.options,
    required this.createdAt,
    this.deadline,
    this.isClosed = false,
    this.isDeleted = false,
    this.deletedAt,
  });

  final String id;
  final String title;
  final String? description;
  final String? authorUid;
  final bool allowMultiple;
  final bool isAnonymous;
  final List<VoteOption> options;
  final DateTime createdAt;
  final DateTime? deadline;
  final bool isClosed;
  final bool isDeleted;
  final DateTime? deletedAt;

  int get totalVotes => options.fold(0, (sum, opt) => sum + opt.voterUids.length);

  /// 마감 여부 (수동 마감 또는 마감 시간 경과)
  bool get isExpiredOrClosed {
    if (isClosed) return true;
    if (deadline != null && DateTime.now().isAfter(deadline!)) return true;
    return false;
  }

  /// 실시간 마감 카운트다운 라벨
  String get remainingTimeLabel {
    if (isExpiredOrClosed) return '투표 마감됨';
    if (deadline == null) return '진행 중';
    final now = DateTime.now();
    final diff = deadline!.difference(now);
    if (diff.isNegative) return '투표 마감됨';

    final days = diff.inDays;
    final hours = diff.inHours % 24;
    final minutes = diff.inMinutes % 60;
    final seconds = diff.inSeconds % 60;

    final hh = hours.toString().padLeft(2, '0');
    final mm = minutes.toString().padLeft(2, '0');
    final ss = seconds.toString().padLeft(2, '0');

    if (days > 0) {
      return '마감까지 D-$days $hh:$mm:$ss';
    } else {
      return '마감까지 $hh:$mm:$ss';
    }
  }

  RoomVote copyWith({
    String? id,
    String? title,
    String? description,
    String? authorUid,
    bool? allowMultiple,
    bool? isAnonymous,
    List<VoteOption>? options,
    DateTime? createdAt,
    DateTime? deadline,
    bool? isClosed,
    bool? isDeleted,
    DateTime? deletedAt,
  }) {
    return RoomVote(
      id: id ?? this.id,
      title: title ?? this.title,
      description: description ?? this.description,
      authorUid: authorUid ?? this.authorUid,
      allowMultiple: allowMultiple ?? this.allowMultiple,
      isAnonymous: isAnonymous ?? this.isAnonymous,
      options: options ?? this.options,
      createdAt: createdAt ?? this.createdAt,
      deadline: deadline ?? this.deadline,
      isClosed: isClosed ?? this.isClosed,
      isDeleted: isDeleted ?? this.isDeleted,
      deletedAt: deletedAt ?? this.deletedAt,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'description': description,
        'authorUid': authorUid,
        'allowMultiple': allowMultiple,
        'isAnonymous': isAnonymous,
        'options': options.map((o) => o.toJson()).toList(),
        'createdAt': createdAt.toIso8601String(),
        'deadline': deadline?.toIso8601String(),
        'isClosed': isClosed,
        'isDeleted': isDeleted,
        'deletedAt': deletedAt?.toIso8601String(),
      };

  factory RoomVote.fromJson(Map<String, dynamic> json) {
    return RoomVote(
      id: json['id'] as String? ?? 'vote-${DateTime.now().microsecondsSinceEpoch}',
      title: json['title'] as String? ?? '',
      description: json['description'] as String?,
      authorUid: json['authorUid'] as String?,
      allowMultiple: json['allowMultiple'] as bool? ?? false,
      isAnonymous: json['isAnonymous'] as bool? ?? false,
      options: (json['options'] as List<dynamic>?)
              ?.map((e) => VoteOption.fromJson(Map<String, dynamic>.from(e as Map)))
              .toList() ??
          [],
      createdAt: json['createdAt'] != null
          ? DateTime.parse(json['createdAt'] as String)
          : DateTime.now(),
      deadline: json['deadline'] != null ? DateTime.parse(json['deadline'] as String) : null,
      isClosed: json['isClosed'] as bool? ?? false,
      isDeleted: json['isDeleted'] as bool? ?? false,
      deletedAt: json['deletedAt'] != null ? DateTime.parse(json['deletedAt'] as String) : null,
    );
  }
}

/// 정산 차수 내 예외 공제 항목
@immutable
class SettlementException {
  const SettlementException({
    required this.id,
    required this.title,
    required this.amount,
    required this.exemptMemberUids, // 공제 대상 / 비참여 멤버들
  });

  final String id;
  final String title;
  final int amount;
  final List<String> exemptMemberUids;

  String get name => title;

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'amount': amount,
        'exemptMemberUids': exemptMemberUids,
      };

  factory SettlementException.fromJson(Map<String, dynamic> json) {
    return SettlementException(
      id: json['id'] as String? ?? 'exp-${DateTime.now().microsecondsSinceEpoch}',
      title: json['title'] as String? ?? '',
      amount: json['amount'] as int? ?? 0,
      exemptMemberUids:
          (json['exemptMemberUids'] as List<dynamic>?)?.map((e) => e.toString()).toList() ?? [],
    );
  }
}

/// 차수별 (1차, 2차... N차) 정산 모델
@immutable
class SettlementRound {
  const SettlementRound({
    required this.id,
    required this.roundNumber,
    required this.title,
    required this.totalAmount,
    required this.payerUid,
    required this.attendeeUids,
    this.exceptions = const [],
  });

  final String id;
  final int roundNumber;
  final String title;
  final int totalAmount;
  final String payerUid;
  final List<String> attendeeUids;
  final List<SettlementException> exceptions;

  SettlementRound copyWith({
    String? id,
    int? roundNumber,
    String? title,
    int? totalAmount,
    String? payerUid,
    List<String>? attendeeUids,
    List<SettlementException>? exceptions,
  }) {
    return SettlementRound(
      id: id ?? this.id,
      roundNumber: roundNumber ?? this.roundNumber,
      title: title ?? this.title,
      totalAmount: totalAmount ?? this.totalAmount,
      payerUid: payerUid ?? this.payerUid,
      attendeeUids: attendeeUids ?? this.attendeeUids,
      exceptions: exceptions ?? this.exceptions,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'roundNumber': roundNumber,
        'title': title,
        'totalAmount': totalAmount,
        'payerUid': payerUid,
        'attendeeUids': attendeeUids,
        'exceptions': exceptions.map((e) => e.toJson()).toList(),
      };

  factory SettlementRound.fromJson(Map<String, dynamic> json) {
    return SettlementRound(
      id: json['id'] as String? ?? 'round-${DateTime.now().microsecondsSinceEpoch}',
      roundNumber: json['roundNumber'] as int? ?? 1,
      title: json['title'] as String? ?? '',
      totalAmount: json['totalAmount'] as int? ?? 0,
      payerUid: json['payerUid'] as String? ?? '',
      attendeeUids:
          (json['attendeeUids'] as List<dynamic>?)?.map((e) => e.toString()).toList() ?? [],
      exceptions: (json['exceptions'] as List<dynamic>?)
              ?.map((e) => SettlementException.fromJson(Map<String, dynamic>.from(e as Map)))
              .toList() ??
          [],
    );
  }
}

/// 모임 정산 영수증 아카이브(누적 장부) 모델
@immutable
class SettlementRecord {
  const SettlementRecord({
    required this.id,
    required this.roomId,
    required this.title,
    required this.date,
    required this.totalAmount,
    required this.rounds,
    this.payerUid,
    this.attendeeUids = const [],
    this.perMemberAmounts = const {},
    this.transferStatus = const {}, // uid -> true (송금 완료) / false (미입금)
    required this.createdAt,
    this.isDeleted = false,
    this.deletedAt,
  });

  final String id;
  final String roomId;
  final String title;
  final DateTime date;
  final int totalAmount;
  final List<SettlementRound> rounds;
  final String? payerUid;
  final List<String> attendeeUids;
  final Map<String, int> perMemberAmounts; // 각 멤버가 보내거나 받아야 할 금액
  final Map<String, bool> transferStatus; // 각 멤버의 송금 완료 여부
  final DateTime createdAt;
  final bool isDeleted;
  final DateTime? deletedAt;

  /// 송금 완료된 멤버 수
  int get completedTransfersCount =>
      transferStatus.values.where((status) => status == true).length;

  /// 송금 대상 전체 멤버 수 (지급받을 정산자 제외)
  int get totalTransferTargetCount => transferStatus.keys.length;

  /// 송금 완료율 (0.0 ~ 1.0)
  double get transferProgress => totalTransferTargetCount == 0
      ? 1.0
      : (completedTransfersCount / totalTransferTargetCount);

  SettlementRecord copyWith({
    String? id,
    String? roomId,
    String? title,
    DateTime? date,
    int? totalAmount,
    List<SettlementRound>? rounds,
    String? payerUid,
    List<String>? attendeeUids,
    Map<String, int>? perMemberAmounts,
    Map<String, bool>? transferStatus,
    DateTime? createdAt,
    bool? isDeleted,
    DateTime? deletedAt,
  }) {
    return SettlementRecord(
      id: id ?? this.id,
      roomId: roomId ?? this.roomId,
      title: title ?? this.title,
      date: date ?? this.date,
      totalAmount: totalAmount ?? this.totalAmount,
      rounds: rounds ?? this.rounds,
      payerUid: payerUid ?? this.payerUid,
      attendeeUids: attendeeUids ?? this.attendeeUids,
      perMemberAmounts: perMemberAmounts ?? this.perMemberAmounts,
      transferStatus: transferStatus ?? this.transferStatus,
      createdAt: createdAt ?? this.createdAt,
      isDeleted: isDeleted ?? this.isDeleted,
      deletedAt: deletedAt ?? this.deletedAt,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'roomId': roomId,
        'title': title,
        'date': date.toIso8601String(),
        'totalAmount': totalAmount,
        'rounds': rounds.map((r) => r.toJson()).toList(),
        'payerUid': payerUid,
        'attendeeUids': attendeeUids,
        'perMemberAmounts': perMemberAmounts,
        'transferStatus': transferStatus,
        'createdAt': createdAt.toIso8601String(),
        'isDeleted': isDeleted,
        'deletedAt': deletedAt?.toIso8601String(),
      };

  factory SettlementRecord.fromJson(Map<String, dynamic> json) {
    return SettlementRecord(
      id: json['id'] as String? ?? 'rec-${DateTime.now().microsecondsSinceEpoch}',
      roomId: json['roomId'] as String? ?? '',
      title: json['title'] as String? ?? '모임 정산 영수증',
      date: json['date'] != null ? DateTime.parse(json['date'] as String) : DateTime.now(),
      totalAmount: json['totalAmount'] as int? ?? 0,
      rounds: (json['rounds'] as List<dynamic>?)
              ?.map((e) => SettlementRound.fromJson(Map<String, dynamic>.from(e as Map)))
              .toList() ??
          [],
      payerUid: json['payerUid'] as String?,
      attendeeUids: (json['attendeeUids'] as List<dynamic>?)?.map((e) => e.toString()).toList() ?? [],
      perMemberAmounts: (json['perMemberAmounts'] as Map<String, dynamic>?)
              ?.map((k, v) => MapEntry(k, v as int)) ??
          {},
      transferStatus: (json['transferStatus'] as Map<String, dynamic>?)
              ?.map((k, v) => MapEntry(k, v as bool)) ??
          {},
      createdAt: json['createdAt'] != null
          ? DateTime.parse(json['createdAt'] as String)
          : DateTime.now(),
      isDeleted: json['isDeleted'] as bool? ?? false,
      deletedAt: json['deletedAt'] != null ? DateTime.parse(json['deletedAt'] as String) : null,
    );
  }
}

/// 독립 모임 방 모델
class ScheduleRoom {
  const ScheduleRoom({
    required this.id,
    required this.name,
    required this.inviteCode,
    required this.members,
    required this.dates,
    this.hostUid,
    this.inviteCodeExpiresAt,
    this.availability = const {},
    this.createdAt,
    this.description,
    this.categoryTag = '모임',
    this.sharedEventColorHex = '#FFE699',
    this.confirmedDate,
    this.payments = const {},
    this.settlementConfirmedAt,
    this.events = const [],
    this.notices = const [],
    this.votes = const [],
    this.rounds = const [],
    this.settlementHistory = const [],
    this.meetingComments = const [],
    this.pendingInvites = const [],
    this.isDeleted = false,
    this.deletedAt,
  });

  final String id;
  final String name;
  final String inviteCode; // 8~10자리 보안 코드
  final String? hostUid;
  final DateTime? inviteCodeExpiresAt;
  final Map<String, dynamic> availability;
  final DateTime? createdAt;
  final String? description;
  final String categoryTag;

  /// 2인 이상 공통 참여 일정 및 확정 모임 일정에 적용되는 공통 모임 대표 컬러
  final String sharedEventColorHex;
  final List<RoomMember> members;

  /// key: 'YYYY-MM-DD', value: 그 날짜에 가능하다고 표시한 uid 리스트
  final Map<String, List<String>> dates;
  final String? confirmedDate;

  /// 기존 호환용 payments
  final Map<String, int> payments;
  final DateTime? settlementConfirmedAt;

  /// 고도화된 모임 내부 시스템
  final List<RoomSharedEvent> events;
  List<RoomSharedEvent> get sharedEvents => events;
  final List<RoomNotice> notices;
  final List<RoomVote> votes;
  final List<SettlementRound> rounds;
  final List<SettlementRecord> settlementHistory;

  /// 확정된 모임 일정에 멤버들이 남기는 댓글 (참석 여부·한마디)
  final List<NoticeComment> meetingComments;

  /// 수락 대기 중인 보낸 모임 요청 목록
  final List<SentRoomInvite> pendingInvites;

  final bool isDeleted;
  final DateTime? deletedAt;

  /// 모임 생성자 ID (서버 `hostUid` 우선, 없으면 방장 멤버 기준 파생)
  String get creatorId =>
      (hostUid != null && hostUid!.isNotEmpty)
          ? hostUid!
          : (members
                  .where((m) => m.role == GroupRole.host)
                  .map((m) => m.userId)
                  .firstOrNull ??
              '');

  /// 단일 표준 `GroupRoom` 모델로 파생(Projection)
  GroupRoom toGroupRoom({DateTime? createdAt}) => GroupRoom(
        id: id,
        title: name,
        categoryTag: categoryTag,
        groupCommonColorHex: sharedEventColorHex,
        creatorId: creatorId,
        createdAt: createdAt ?? this.createdAt ?? DateTime.now(),
        members: members,
      );

  ScheduleRoom copyWith({
    String? id,
    String? name,
    String? inviteCode,
    String? hostUid,
    DateTime? inviteCodeExpiresAt,
    Map<String, dynamic>? availability,
    DateTime? createdAt,
    String? description,
    String? categoryTag,
    String? sharedEventColorHex,
    List<RoomMember>? members,
    Map<String, List<String>>? dates,
    Object? confirmedDate = _unset,
    Map<String, int>? payments,
    Object? settlementConfirmedAt = _unset,
    List<RoomSharedEvent>? events,
    List<RoomNotice>? notices,
    List<RoomVote>? votes,
    List<SettlementRound>? rounds,
    List<SettlementRecord>? settlementHistory,
    List<NoticeComment>? meetingComments,
    List<SentRoomInvite>? pendingInvites,
    bool? isDeleted,
    DateTime? deletedAt,
  }) {
    return ScheduleRoom(
      id: id ?? this.id,
      name: name ?? this.name,
      inviteCode: inviteCode ?? this.inviteCode,
      hostUid: hostUid ?? this.hostUid,
      inviteCodeExpiresAt: inviteCodeExpiresAt ?? this.inviteCodeExpiresAt,
      availability: availability ?? this.availability,
      createdAt: createdAt ?? this.createdAt,
      description: description ?? this.description,
      categoryTag: categoryTag ?? this.categoryTag,
      sharedEventColorHex: sharedEventColorHex ?? this.sharedEventColorHex,
      members: members ?? this.members,
      dates: dates ?? this.dates,
      confirmedDate: identical(confirmedDate, _unset)
          ? this.confirmedDate
          : confirmedDate as String?,
      payments: payments ?? this.payments,
      settlementConfirmedAt: identical(settlementConfirmedAt, _unset)
          ? this.settlementConfirmedAt
          : settlementConfirmedAt as DateTime?,
      events: events ?? this.events,
      notices: notices ?? this.notices,
      votes: votes ?? this.votes,
      rounds: rounds ?? this.rounds,
      settlementHistory: settlementHistory ?? this.settlementHistory,
      meetingComments: meetingComments ?? this.meetingComments,
      pendingInvites: pendingInvites ?? this.pendingInvites,
      isDeleted: isDeleted ?? this.isDeleted,
      deletedAt: deletedAt ?? this.deletedAt,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'inviteCode': inviteCode,
        if (hostUid != null) 'hostUid': hostUid,
        if (inviteCodeExpiresAt != null)
          'inviteCodeExpiresAt': inviteCodeExpiresAt!.toIso8601String(),
        if (availability.isNotEmpty) 'availability': availability,
        if (createdAt != null) 'createdAt': createdAt!.toIso8601String(),
        if (description != null) 'description': description,
        'categoryTag': categoryTag,
        'sharedEventColorHex': sharedEventColorHex,
        'members': members.map((m) => m.toJson()).toList(),
        'dates': dates,
        if (confirmedDate != null) 'confirmedDate': confirmedDate,
        'payments': payments,
        if (settlementConfirmedAt != null)
          'settlementConfirmedAt': settlementConfirmedAt!.toIso8601String(),
        'events': events.map((e) => e.toJson()).toList(),
        'notices': notices.map((n) => n.toJson()).toList(),
        'votes': votes.map((v) => v.toJson()).toList(),
        'rounds': rounds.map((r) => r.toJson()).toList(),
        'settlementHistory': settlementHistory.map((r) => r.toJson()).toList(),
        'meetingComments': meetingComments.map((c) => c.toJson()).toList(),
        if (pendingInvites.isNotEmpty)
          'pendingInvites': pendingInvites.map((p) => p.toJson()).toList(),
        'isDeleted': isDeleted,
        if (deletedAt != null) 'deletedAt': deletedAt!.toIso8601String(),
      };

  factory ScheduleRoom.fromJson(Map<String, dynamic> json) {
    List<T> parseList<T>(
      Object? raw,
      T Function(Map<String, dynamic>) fromJson,
    ) {
      if (raw is! List) return <T>[];
      final out = <T>[];
      for (final item in raw) {
        if (item is! Map) continue;
        try {
          out.add(fromJson(Map<String, dynamic>.from(item)));
        } catch (_) {}
      }
      return out;
    }

    final parsedDates = <String, List<String>>{};
    final rawDates = json['dates'];
    if (rawDates is Map) {
      for (final entry in rawDates.entries) {
        if (entry.value is List) {
          parsedDates[entry.key.toString()] =
              (entry.value as List).map((e) => e.toString()).toList();
        }
      }
    }

    final parsedPayments = <String, int>{};
    final rawPayments = json['payments'];
    if (rawPayments is Map) {
      for (final entry in rawPayments.entries) {
        final v = entry.value;
        if (v is num) parsedPayments[entry.key.toString()] = v.toInt();
      }
    }

    return ScheduleRoom(
      id: json['id'] as String? ?? 'room-${DateTime.now().microsecondsSinceEpoch}',
      name: json['name'] as String? ?? '모임',
      inviteCode: json['inviteCode'] as String? ?? '',
      hostUid: json['hostUid'] as String?,
      inviteCodeExpiresAt: json['inviteCodeExpiresAt'] is String
          ? DateTime.tryParse(json['inviteCodeExpiresAt'] as String)
          : null,
      availability: json['availability'] is Map
          ? Map<String, dynamic>.from(json['availability'] as Map)
          : const {},
      createdAt: json['createdAt'] is String
          ? DateTime.tryParse(json['createdAt'] as String)
          : null,
      description: json['description'] as String?,
      categoryTag: json['categoryTag'] as String? ?? '모임',
      sharedEventColorHex: json['sharedEventColorHex'] as String? ?? '#FFE699',
      members: parseList(json['members'], GroupMember.fromJson),
      dates: parsedDates,
      confirmedDate: json['confirmedDate'] as String?,
      payments: parsedPayments,
      settlementConfirmedAt: json['settlementConfirmedAt'] is String
          ? DateTime.tryParse(json['settlementConfirmedAt'] as String)
          : null,
      events: parseList(json['events'], RoomSharedEvent.fromJson),
      notices: parseList(json['notices'], RoomNotice.fromJson),
      votes: parseList(json['votes'], RoomVote.fromJson),
      rounds: parseList(json['rounds'], SettlementRound.fromJson),
      settlementHistory:
          parseList(json['settlementHistory'], SettlementRecord.fromJson),
      meetingComments:
          parseList(json['meetingComments'], NoticeComment.fromJson),
      pendingInvites:
          parseList(json['pendingInvites'], SentRoomInvite.fromJson),
      isDeleted: json['isDeleted'] as bool? ?? false,
      deletedAt: json['deletedAt'] is String
          ? DateTime.tryParse(json['deletedAt'] as String)
          : null,
    );
  }
}
