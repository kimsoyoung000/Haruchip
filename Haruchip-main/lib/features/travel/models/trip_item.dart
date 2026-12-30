import 'package:flutter/material.dart';

/// 일정 내 교통수단 유형 (일반 / 비행기 / 기차)
enum ScheduleTransportType {
  none,
  flight,
  train;

  String get label => switch (this) {
        ScheduleTransportType.none => '일반 일정',
        ScheduleTransportType.flight => '비행기',
        ScheduleTransportType.train => '기차',
      };

  static ScheduleTransportType fromString(String? raw) {
    return ScheduleTransportType.values.firstWhere(
      (e) => e.name == raw,
      orElse: () => ScheduleTransportType.none,
    );
  }
}

/// 동행 인원별 항공권/기차 좌석 정보
class TransportSeatEntry {
  const TransportSeatEntry({
    required this.travelerName,
    required this.carrierOrFlightNo,
    required this.seatNumber,
  });

  final String travelerName;
  final String carrierOrFlightNo;
  final String seatNumber;

  TransportSeatEntry copyWith({
    String? travelerName,
    String? carrierOrFlightNo,
    String? seatNumber,
  }) {
    return TransportSeatEntry(
      travelerName: travelerName ?? this.travelerName,
      carrierOrFlightNo: carrierOrFlightNo ?? this.carrierOrFlightNo,
      seatNumber: seatNumber ?? this.seatNumber,
    );
  }

  Map<String, dynamic> toJson() => {
        'travelerName': travelerName,
        'carrierOrFlightNo': carrierOrFlightNo,
        'seatNumber': seatNumber,
      };

  factory TransportSeatEntry.fromJson(Map<String, dynamic> json) =>
      TransportSeatEntry(
        travelerName: json['travelerName'] as String? ?? '나',
        carrierOrFlightNo: json['carrierOrFlightNo'] as String? ?? '',
        seatNumber: json['seatNumber'] as String? ?? '',
      );
}

/// 단일 여행 가방 싸기(체크리스트) 항목 모델
class PackingCheckItem {
  const PackingCheckItem({
    required this.id,
    required this.title,
    this.category = '기타',
    this.isChecked = false,
  });

  final String id;
  final String title;
  final String category;
  final bool isChecked;

  PackingCheckItem copyWith({
    String? id,
    String? title,
    String? category,
    bool? isChecked,
  }) {
    return PackingCheckItem(
      id: id ?? this.id,
      title: title ?? this.title,
      category: category ?? this.category,
      isChecked: isChecked ?? this.isChecked,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'category': category,
        'isChecked': isChecked,
      };

  factory PackingCheckItem.fromJson(Map<String, dynamic> json) =>
      PackingCheckItem(
        id: json['id'] as String,
        title: json['title'] as String,
        category: json['category'] as String? ?? '기타',
        isChecked: json['isChecked'] as bool? ?? false,
      );
}

/// 여행 일자별(Day 1, Day 2...) 세부 일정 항목 모델
class DayScheduleItem {
  const DayScheduleItem({
    required this.id,
    required this.dayNumber,
    this.date,
    this.time,
    required this.title,
    this.location,
    this.reservationCode,
    this.memo,
    this.transportType = ScheduleTransportType.none,
    this.flightOrTrainNo,
    this.seatNumber,
    this.applySameTransportToAll = true,
    this.passengerTickets = const [],
    this.ownerUserId,
    this.linkedRoomId,
    this.detachedFromShared = false,
  });

  final String id;
  final int dayNumber;
  final DateTime? date;
  final String? time; // '09:30', '14:00'
  final String title;
  final String? location;
  final String? reservationCode;
  final String? memo;

  /// 교통/티켓 스마트 필드
  final ScheduleTransportType transportType;
  final String? flightOrTrainNo;
  final String? seatNumber;
  final bool applySameTransportToAll;
  final List<TransportSeatEntry> passengerTickets;

  /// 공유 주체(`userId`)별 격리 및 출처 모임방(`linkedRoomId`) 분리 추적 필드
  final String? ownerUserId;
  final String? linkedRoomId;
  final bool detachedFromShared;

  bool get isTransport => transportType != ScheduleTransportType.none;

  /// 교통 요약 배지 텍스트 (예: "7C113 · 12A")
  String? get transportSummary {
    if (!isTransport) return null;
    final parts = <String>[];
    if (flightOrTrainNo != null && flightOrTrainNo!.trim().isNotEmpty) {
      parts.add(flightOrTrainNo!.trim());
    }
    if (passengerTickets.isNotEmpty) {
      final seats = passengerTickets
          .map((e) => e.seatNumber.trim())
          .where((s) => s.isNotEmpty)
          .toList();
      if (seats.isNotEmpty) {
        parts.add(seats.join(', '));
      }
    } else if (seatNumber != null && seatNumber!.trim().isNotEmpty) {
      parts.add(seatNumber!.trim());
    }
    if (parts.isEmpty) return transportType.label;
    return parts.join(' · ');
  }

  /// 당일 잔여 시간 카운트다운 라벨 생성 (ex: "탑승까지 02:40 남음")
  String? countdownLabel([DateTime? customNow]) {
    if (time == null) return null;
    final now = customNow ?? DateTime.now();

    final parts = time!.split(':');
    if (parts.length != 2) return null;
    final hour = int.tryParse(parts[0]);
    final minute = int.tryParse(parts[1]);
    if (hour == null || minute == null) return null;

    final targetDate = date ?? now;
    final targetDateTime = DateTime(
      targetDate.year,
      targetDate.month,
      targetDate.day,
      hour,
      minute,
    );

    final isSameDate = now.year == targetDate.year &&
        now.month == targetDate.month &&
        now.day == targetDate.day;

    if (!isSameDate) return null;

    final diff = targetDateTime.difference(now);
    if (diff.isNegative) {
      return '일정 진행 완료';
    }

    final hoursLeft = diff.inHours;
    final minutesLeft = diff.inMinutes % 60;
    final formattedTime =
        '${hoursLeft.toString().padLeft(2, '0')}:${minutesLeft.toString().padLeft(2, '0')}';

    if (transportType == ScheduleTransportType.flight ||
        transportType == ScheduleTransportType.train ||
        title.contains('비행기') ||
        title.contains('탑승') ||
        title.contains('출국') ||
        title.contains('항공')) {
      return '탑승까지 $formattedTime 남음';
    } else if (title.contains('체크인') ||
        title.contains('호텔') ||
        title.contains('숙소')) {
      return '체크인까지 $formattedTime 남음';
    }
    return '시작까지 $formattedTime 남음';
  }

  DayScheduleItem copyWith({
    String? id,
    int? dayNumber,
    DateTime? date,
    String? time,
    String? title,
    String? location,
    String? reservationCode,
    String? memo,
    ScheduleTransportType? transportType,
    String? flightOrTrainNo,
    String? seatNumber,
    bool? applySameTransportToAll,
    List<TransportSeatEntry>? passengerTickets,
    String? ownerUserId,
    String? linkedRoomId,
    bool? detachedFromShared,
  }) {
    return DayScheduleItem(
      id: id ?? this.id,
      dayNumber: dayNumber ?? this.dayNumber,
      date: date ?? this.date,
      time: time ?? this.time,
      title: title ?? this.title,
      location: location ?? this.location,
      reservationCode: reservationCode ?? this.reservationCode,
      memo: memo ?? this.memo,
      transportType: transportType ?? this.transportType,
      flightOrTrainNo: flightOrTrainNo ?? this.flightOrTrainNo,
      seatNumber: seatNumber ?? this.seatNumber,
      applySameTransportToAll:
          applySameTransportToAll ?? this.applySameTransportToAll,
      passengerTickets: passengerTickets ?? this.passengerTickets,
      ownerUserId: ownerUserId ?? this.ownerUserId,
      linkedRoomId: linkedRoomId ?? this.linkedRoomId,
      detachedFromShared: detachedFromShared ?? this.detachedFromShared,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'dayNumber': dayNumber,
        'date': date?.toIso8601String(),
        'time': time,
        'title': title,
        'location': location,
        'reservationCode': reservationCode,
        'memo': memo,
        'transportType': transportType.name,
        'flightOrTrainNo': flightOrTrainNo,
        'seatNumber': seatNumber,
        'applySameTransportToAll': applySameTransportToAll,
        'passengerTickets': passengerTickets.map((e) => e.toJson()).toList(),
        if (ownerUserId != null) 'ownerUserId': ownerUserId,
        if (linkedRoomId != null) 'linkedRoomId': linkedRoomId,
        if (detachedFromShared) 'detachedFromShared': true,
      };

  factory DayScheduleItem.fromJson(Map<String, dynamic> json) =>
      DayScheduleItem(
        id: json['id'] as String,
        dayNumber: json['dayNumber'] as int? ?? 1,
        date: json['date'] != null
            ? DateTime.tryParse(json['date'] as String)
            : null,
        time: json['time'] as String?,
        title: json['title'] as String,
        location: json['location'] as String?,
        reservationCode: json['reservationCode'] as String?,
        memo: json['memo'] as String?,
        transportType:
            ScheduleTransportType.fromString(json['transportType'] as String?),
        flightOrTrainNo: json['flightOrTrainNo'] as String?,
        seatNumber: json['seatNumber'] as String?,
        applySameTransportToAll:
            json['applySameTransportToAll'] as bool? ?? true,
        passengerTickets: (json['passengerTickets'] as List<dynamic>?)
                ?.map((e) =>
                    TransportSeatEntry.fromJson(e as Map<String, dynamic>))
                .toList() ??
            const [],
        ownerUserId: json['ownerUserId'] as String?,
        linkedRoomId: json['linkedRoomId'] as String?,
        detachedFromShared: json['detachedFromShared'] as bool? ?? false,
      );
}

/// 여행 독립 가계부 지출 항목 모델
class TripExpenseItem {
  const TripExpenseItem({
    required this.id,
    required this.payerName,
    required this.amount,
    required this.description,
    required this.createdAt,
  });

  final String id;
  final String payerName;
  final int amount;
  final String description;
  final DateTime createdAt;

  TripExpenseItem copyWith({
    String? id,
    String? payerName,
    int? amount,
    String? description,
    DateTime? createdAt,
  }) {
    return TripExpenseItem(
      id: id ?? this.id,
      payerName: payerName ?? this.payerName,
      amount: amount ?? this.amount,
      description: description ?? this.description,
      createdAt: createdAt ?? this.createdAt,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'payerName': payerName,
        'amount': amount,
        'description': description,
        'createdAt': createdAt.toIso8601String(),
      };

  factory TripExpenseItem.fromJson(Map<String, dynamic> json) =>
      TripExpenseItem(
        id: json['id'] as String,
        payerName: json['payerName'] as String? ?? '나',
        amount: json['amount'] as int? ?? 0,
        description: json['description'] as String? ?? '',
        createdAt: json['createdAt'] != null
            ? DateTime.tryParse(json['createdAt'] as String) ?? DateTime.now()
            : DateTime.now(),
      );
}

/// 여행 모델 표준 별칭 (`TravelModel` == `TripItem`)
typedef TravelModel = TripItem;

/// 단일 여행 모델 (일자별 일정 + 심플 짐싸기 + 가계부 + 동행 친구 이름 영구 보존)
class TripItem {
  const TripItem({
    required this.id,
    this.categoryId,
    required this.destination,
    this.emoji = '',
    required this.startDate,
    required this.endDate,
    this.themeColorHex = '#0369A1',
    this.memo,
    this.packingList = const [],
    this.daySchedules = const [],
    this.companionUserIds = const [],
    this.companionNames = const [],
    this.expenses = const [],
    this.ownerUserId,
    this.isSharedOwner = true,
    this.linkedRoomId,
    this.detachedFromShared = false,
  });

  final String id;

  /// 소속 여행 카테고리 인스턴스 ID (`null`이면 레거시 1번째 여행 카테고리 전용)
  final String? categoryId;
  final String destination;
  final String emoji;
  final DateTime startDate;
  final DateTime endDate;
  final String themeColorHex;
  final String? memo;
  final List<PackingCheckItem> packingList;
  final List<DayScheduleItem> daySchedules;

  /// 동행 친구 UID 목록
  final List<String> companionUserIds;

  /// 친구 관계 해제/삭제 시에도 절대 지워지지 않고 텍스트로 보존되는 동행 친구 닉네임 스냅샷
  final List<String> companionNames;

  /// 여행 독립 가계부 지출 목록
  final List<TripExpenseItem> expenses;

  /// 공유 주체(`userId`) 격리 및 출처 모임방(`linkedRoomId`) 분리 추적 필드
  ///
  /// 지난 여행 보관함으로 이동하거나 공유가 해제되어도 [detachedFromShared]를 통해
  /// 내 로컬 상태와 상대방 상태가 서로 침범하지 않도록 격리한다.
  final String? ownerUserId;
  final bool isSharedOwner;
  final String? linkedRoomId;
  final bool detachedFromShared;

  /// 보관/공유 해제 시 현재 사용자([userId]) 전용 로컬 사본으로 안전 분리
  ///
  /// 동행 친구 닉네임 스냅샷([companionNames])은 추억 기록으로 보존하되,
  /// 실제 동기화 대상 UID([companionUserIds])는 비워 재수정 시 상대방과 충돌하지 않게 차단한다.
  TripItem detachForUser(String userId) {
    return copyWith(
      ownerUserId: userId,
      isSharedOwner: true,
      detachedFromShared: true,
      companionUserIds: const [],
      daySchedules: [
        for (final s in daySchedules)
          s.copyWith(
            ownerUserId: s.ownerUserId ?? userId,
            detachedFromShared: true,
          ),
      ],
    );
  }

  /// 여행 일수 (ex. 2박 3일이면 3일)
  int get durationInDays {
    final s = DateTime(startDate.year, startDate.month, startDate.day);
    final e = DateTime(endDate.year, endDate.month, endDate.day);
    final diff = e.difference(s).inDays + 1;
    return diff < 1 ? 1 : diff;
  }

  /// 현재 여행이 진행 중인지 여부
  bool isOngoing([DateTime? customNow]) {
    final now = customNow ?? DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final s = DateTime(startDate.year, startDate.month, startDate.day);
    final e = DateTime(endDate.year, endDate.month, endDate.day);
    return !today.isBefore(s) && !today.isAfter(e);
  }

  /// 여행 종료일이 경과하여 자동 보관함(Archive) 대상인지 여부
  bool isArchived([DateTime? customNow]) {
    final now = customNow ?? DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final e = DateTime(endDate.year, endDate.month, endDate.day);
    return today.isAfter(e);
  }

  /// 현재 진행 중일 때 몇 일차인지 계산 (1일차, 2일차...)
  int currentDayNumber([DateTime? customNow]) {
    final now = customNow ?? DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final s = DateTime(startDate.year, startDate.month, startDate.day);
    return today.difference(s).inDays + 1;
  }

  /// D-Day 뱃지 텍스트 (준비 중: D-N / 당일: D-Day / 여행 중: N일차 / 종료: D+N)
  String dDayBadge([DateTime? customNow]) {
    final now = customNow ?? DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final s = DateTime(startDate.year, startDate.month, startDate.day);
    final e = DateTime(endDate.year, endDate.month, endDate.day);

    if (today.isBefore(s)) {
      final diff = s.difference(today).inDays;
      return diff == 0 ? 'D-Day' : 'D-$diff';
    } else if (!today.isAfter(e)) {
      final dayNum = today.difference(s).inDays + 1;
      return '$dayNum일차';
    } else {
      final past = today.difference(e).inDays;
      return 'D+$past';
    }
  }

  /// 짐 싸기 완료 개수
  int get completedPackingCount => packingList.where((p) => p.isChecked).length;

  /// 짐 싸기 전체 개수
  int get totalPackingCount => packingList.length;

  /// 짐 싸기 완료율 (0.0 ~ 1.0)
  double get packingProgress =>
      totalPackingCount == 0 ? 0.0 : completedPackingCount / totalPackingCount;

  /// 짐 싸기 텍스트 (ex. "8/12 완료")
  String get packingProgressText =>
      '$completedPackingCount/$totalPackingCount 완료';

  /// 가계부 총 지출 금액
  int get totalExpenseAmount =>
      expenses.fold(0, (sum, item) => sum + item.amount);

  /// 가계부 정산 참여 인원 (나 + 동행 친구)
  int get participantCount {
    final companionCount = companionNames.isNotEmpty
        ? companionNames.length
        : companionUserIds.length;
    return 1 + companionCount;
  }

  /// 1인당 정산 금액 (1/N)
  int get perPersonExpenseAmount =>
      participantCount <= 0 ? totalExpenseAmount : (totalExpenseAmount / participantCount).round();

  /// 정산 참여자 이름 목록 (['나', ...companionNames])
  List<String> get allParticipantNames => ['나', ...companionNames];

  /// 여행 기간 포맷 (ex: "2026.11.15 ~ 2026.11.18")
  String get dateRangeText {
    final s =
        '${startDate.year}.${startDate.month.toString().padLeft(2, '0')}.${startDate.day.toString().padLeft(2, '0')}';
    final e =
        '${endDate.year}.${endDate.month.toString().padLeft(2, '0')}.${endDate.day.toString().padLeft(2, '0')}';
    return '$s ~ $e';
  }

  /// 간결한 여행 기간 포맷 (ex: "12.05 ~ 12.07")
  String get shortDateRangeText {
    final s =
        '${startDate.month.toString().padLeft(2, '0')}.${startDate.day.toString().padLeft(2, '0')}';
    final e =
        '${endDate.month.toString().padLeft(2, '0')}.${endDate.day.toString().padLeft(2, '0')}';
    return '$s ~ $e';
  }

  Color get themeColor {
    try {
      final clean = themeColorHex.replaceAll('#', '');
      return Color(int.parse('0xFF$clean'));
    } catch (_) {
      return const Color(0xFF0369A1);
    }
  }

  TripItem copyWith({
    String? id,
    String? categoryId,
    String? destination,
    String? emoji,
    DateTime? startDate,
    DateTime? endDate,
    String? themeColorHex,
    String? memo,
    List<PackingCheckItem>? packingList,
    List<DayScheduleItem>? daySchedules,
    List<String>? companionUserIds,
    List<String>? companionNames,
    List<TripExpenseItem>? expenses,
    String? ownerUserId,
    bool? isSharedOwner,
    String? linkedRoomId,
    bool clearLinkedRoomId = false,
    bool? detachedFromShared,
  }) {
    return TripItem(
      id: id ?? this.id,
      categoryId: categoryId ?? this.categoryId,
      destination: destination ?? this.destination,
      emoji: emoji ?? this.emoji,
      startDate: startDate ?? this.startDate,
      endDate: endDate ?? this.endDate,
      themeColorHex: themeColorHex ?? this.themeColorHex,
      memo: memo ?? this.memo,
      packingList: packingList ?? this.packingList,
      daySchedules: daySchedules ?? this.daySchedules,
      companionUserIds: companionUserIds ?? this.companionUserIds,
      companionNames: companionNames ?? this.companionNames,
      expenses: expenses ?? this.expenses,
      ownerUserId: ownerUserId ?? this.ownerUserId,
      isSharedOwner: isSharedOwner ?? this.isSharedOwner,
      linkedRoomId:
          clearLinkedRoomId ? null : (linkedRoomId ?? this.linkedRoomId),
      detachedFromShared: detachedFromShared ?? this.detachedFromShared,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        if (categoryId != null) 'categoryId': categoryId,
        'destination': destination,
        'emoji': emoji,
        'startDate': startDate.toIso8601String(),
        'endDate': endDate.toIso8601String(),
        'themeColorHex': themeColorHex,
        'memo': memo,
        'packingList': packingList.map((p) => p.toJson()).toList(),
        'daySchedules': daySchedules.map((s) => s.toJson()).toList(),
        'companionUserIds': companionUserIds,
        'companionNames': companionNames,
        'expenses': expenses.map((e) => e.toJson()).toList(),
        if (ownerUserId != null) 'ownerUserId': ownerUserId,
        'isSharedOwner': isSharedOwner,
        if (linkedRoomId != null) 'linkedRoomId': linkedRoomId,
        if (detachedFromShared) 'detachedFromShared': true,
      };

  factory TripItem.fromJson(Map<String, dynamic> json) => TripItem(
        id: json['id'] as String,
        categoryId: json['categoryId'] as String?,
        destination: json['destination'] as String,
        emoji: json['emoji'] as String? ?? '',
        startDate: DateTime.parse(json['startDate'] as String),
        endDate: DateTime.parse(json['endDate'] as String),
        themeColorHex: json['themeColorHex'] as String? ?? '#0369A1',
        memo: json['memo'] as String?,
        packingList: (json['packingList'] as List<dynamic>?)
                ?.map(
                    (p) => PackingCheckItem.fromJson(p as Map<String, dynamic>))
                .toList() ??
            const [],
        daySchedules: (json['daySchedules'] as List<dynamic>?)
                ?.map(
                    (s) => DayScheduleItem.fromJson(s as Map<String, dynamic>))
                .toList() ??
            const [],
        companionUserIds: (json['companionUserIds'] as List<dynamic>?)
                ?.map((e) => e.toString())
                .toList() ??
            const [],
        companionNames: (json['companionNames'] as List<dynamic>?)
                ?.map((e) => e.toString())
                .where((name) => name.trim().isNotEmpty)
                .toList() ??
            const [],
        expenses: (json['expenses'] as List<dynamic>?)
                ?.map(
                    (e) => TripExpenseItem.fromJson(e as Map<String, dynamic>))
                .toList() ??
            const [],
        ownerUserId: json['ownerUserId'] as String?,
        isSharedOwner: json['isSharedOwner'] as bool? ?? true,
        linkedRoomId: json['linkedRoomId'] as String?,
        detachedFromShared: json['detachedFromShared'] as bool? ?? false,
      );
}
