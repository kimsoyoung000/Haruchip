import 'package:flutter/material.dart';

/// 하위 할 일 / 체크리스트 아이템
@immutable
class SubTaskItem {
  const SubTaskItem({
    required this.id,
    required this.title,
    this.isDone = false,
  });

  final String id;
  final String title;
  final bool isDone;

  SubTaskItem copyWith({String? id, String? title, bool? isDone}) {
    return SubTaskItem(
      id: id ?? this.id,
      title: title ?? this.title,
      isDone: isDone ?? this.isDone,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'isDone': isDone,
      };

  factory SubTaskItem.fromJson(Map<String, dynamic> json) {
    return SubTaskItem(
      id: json['id'] as String? ?? 'sub-${DateTime.now().microsecondsSinceEpoch}',
      title: json['title'] as String? ?? '',
      isDone: json['isDone'] as bool? ?? false,
    );
  }
}

/// 육하원칙 기반의 정갈한 일정 / 약속 모델
@immutable
class AppointmentItem {
  const AppointmentItem({
    required this.id,
    required this.title, // What
    required this.date, // When (날짜)
    this.time, // When (시간)
    this.isAllDay = false,
    this.location, // Where (장소)
    this.withPeople = const [], // With (함께하는 사람)
    this.subTasks = const [], // 하위 체크리스트
    this.memo,
    this.isArchived = false,
    this.syncGoogle = false,
    this.syncNaver = false,
    this.roomLinks = const [],
  });

  final String id;
  final String title;
  final DateTime date;
  final TimeOfDay? time;
  final bool isAllDay;
  final String? location;
  final List<String> withPeople;
  final List<SubTaskItem> subTasks;
  final String? memo;
  final bool isArchived;
  final bool syncGoogle;
  final bool syncNaver;
  final List<String> roomLinks;

  /// 당일 도래 시 시간 단위 실시간 카운트다운 인터랙션
  String get realtimeCountdownLabel {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final target = DateTime(date.year, date.month, date.day);
    final dayDiff = target.difference(today).inDays;

    if (dayDiff > 0) {
      return 'D-$dayDiff';
    } else if (dayDiff < 0) {
      return 'D+${-dayDiff}';
    }

    // 당일인 경우
    if (isAllDay || time == null) {
      return '오늘 D-Day';
    }

    final appointmentDateTime = DateTime(date.year, date.month, date.day, time!.hour, time!.minute);
    final diffMinutes = appointmentDateTime.difference(now).inMinutes;

    if (diffMinutes > 60) {
      final hours = (diffMinutes / 60).floor();
      return '$hours시간 전';
    } else if (diffMinutes > 0) {
      return '$diffMinutes분 전';
    } else if (diffMinutes >= -120) {
      return '진행 중';
    } else {
      return '종료';
    }
  }

  /// 포맷팅된 시간 텍스트 (예: 14:30 또는 하루 종일)
  String get formattedTime {
    if (isAllDay || time == null) return '하루 종일';
    final h = time!.hour.toString().padLeft(2, '0');
    final m = time!.minute.toString().padLeft(2, '0');
    return '$h:$m';
  }

  /// 포맷팅된 날짜 (YYYY.MM.DD)
  String get formattedDate {
    final m = date.month.toString().padLeft(2, '0');
    final d = date.day.toString().padLeft(2, '0');
    return '${date.year}.$m.$d';
  }

  AppointmentItem copyWith({
    String? id,
    String? title,
    DateTime? date,
    TimeOfDay? time,
    bool clearTime = false,
    bool? isAllDay,
    String? location,
    List<String>? withPeople,
    List<SubTaskItem>? subTasks,
    String? memo,
    bool? isArchived,
    bool? syncGoogle,
    bool? syncNaver,
    List<String>? roomLinks,
  }) {
    return AppointmentItem(
      id: id ?? this.id,
      title: title ?? this.title,
      date: date ?? this.date,
      time: clearTime ? null : (time ?? this.time),
      isAllDay: isAllDay ?? this.isAllDay,
      location: location ?? this.location,
      withPeople: withPeople ?? this.withPeople,
      subTasks: subTasks ?? this.subTasks,
      memo: memo ?? this.memo,
      isArchived: isArchived ?? this.isArchived,
      syncGoogle: syncGoogle ?? this.syncGoogle,
      syncNaver: syncNaver ?? this.syncNaver,
      roomLinks: roomLinks ?? this.roomLinks,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'date': date.toIso8601String(),
        'time': time != null ? {'hour': time!.hour, 'minute': time!.minute} : null,
        'isAllDay': isAllDay,
        'location': location,
        'withPeople': withPeople,
        'subTasks': subTasks.map((s) => s.toJson()).toList(),
        'memo': memo,
        'isArchived': isArchived,
        'syncGoogle': syncGoogle,
        'syncNaver': syncNaver,
        'roomLinks': roomLinks,
      };

  factory AppointmentItem.fromJson(Map<String, dynamic> json) {
    TimeOfDay? parsedTime;
    if (json['time'] != null) {
      final rawTime = json['time'];
      if (rawTime is Map) {
        parsedTime = TimeOfDay(
          hour: (rawTime['hour'] as num?)?.toInt() ?? 0,
          minute: (rawTime['minute'] as num?)?.toInt() ?? 0,
        );
      } else if (rawTime is String && rawTime.contains(':')) {
        final parts = rawTime.split(':');
        if (parts.length == 2) {
          final h = int.tryParse(parts[0]);
          final m = int.tryParse(parts[1]);
          if (h != null && m != null) {
            parsedTime = TimeOfDay(hour: h, minute: m);
          }
        }
      }
    }

    final subTasksRaw = json['subTasks'] as List<dynamic>?;
    final subTasks = subTasksRaw != null
        ? subTasksRaw.map((e) => SubTaskItem.fromJson(Map<String, dynamic>.from(e as Map))).toList()
        : <SubTaskItem>[];

    final withPeopleRaw = json['withPeople'] as List<dynamic>?;
    final withPeople = withPeopleRaw != null
        ? withPeopleRaw.map((e) => e.toString()).toList()
        : <String>[];

    final roomLinksRaw = json['roomLinks'] as List<dynamic>?;
    final roomLinks = roomLinksRaw != null
        ? roomLinksRaw.map((e) => e.toString()).where((e) => e.isNotEmpty).toList()
        : const <String>[];

    return AppointmentItem(
      id: json['id'] as String? ?? 'apt-${DateTime.now().microsecondsSinceEpoch}',
      title: json['title'] as String? ?? '',
      date: json['date'] != null ? DateTime.parse(json['date'] as String) : DateTime.now(),
      time: parsedTime,
      isAllDay: json['isAllDay'] as bool? ?? false,
      location: json['location'] as String?,
      withPeople: withPeople,
      subTasks: subTasks,
      memo: json['memo'] as String?,
      isArchived: json['isArchived'] as bool? ?? false,
      syncGoogle: json['syncGoogle'] as bool? ?? false,
      syncNaver: json['syncNaver'] as bool? ?? false,
      roomLinks: roomLinks,
    );
  }
}
