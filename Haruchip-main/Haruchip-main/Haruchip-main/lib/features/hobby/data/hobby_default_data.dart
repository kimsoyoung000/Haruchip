import '../models/hobby_item.dart';

/// 카테고리별 취미 아이콘 옵션
class HobbyIconOption {
  const HobbyIconOption({
    required this.icon,
    required this.label,
    required this.group,
  });

  final String icon;
  final String label;
  final String group;
}

/// 확장된 취미 아이콘 전체 목록 (운동/레저 · 음악/악기 · 공예/창작 · 힐링/라이프)
const List<HobbyIconOption> kHobbyIconOptions = [
  // 운동/레저
  HobbyIconOption(icon: '🏃', label: '러닝', group: '운동/레저'),
  HobbyIconOption(icon: '🏋️', label: '헬스/웨이트', group: '운동/레저'),
  HobbyIconOption(icon: '🧘', label: '요가/필라테스', group: '운동/레저'),
  HobbyIconOption(icon: '⛳', label: '골프', group: '운동/레저'),
  HobbyIconOption(icon: '🧗', label: '클라이밍', group: '운동/레저'),
  HobbyIconOption(icon: '🏊', label: '수영', group: '운동/레저'),
  HobbyIconOption(icon: '⛰️', label: '등산', group: '운동/레저'),
  HobbyIconOption(icon: '🎣', label: '낚시', group: '운동/레저'),
  HobbyIconOption(icon: '🎳', label: '볼링', group: '운동/레저'),
  HobbyIconOption(icon: '🚴', label: '자전거', group: '운동/레저'),

  // 음악/악기
  HobbyIconOption(icon: '🎤', label: '노래방', group: '음악/악기'),
  HobbyIconOption(icon: '🎸', label: '기타', group: '음악/악기'),
  HobbyIconOption(icon: '🎹', label: '피아노', group: '음악/악기'),
  HobbyIconOption(icon: '🥁', label: '드럼', group: '음악/악기'),
  HobbyIconOption(icon: '🎻', label: '바이올린', group: '음악/악기'),
  HobbyIconOption(icon: '🎷', label: '플룻/색소폰', group: '음악/악기'),
  HobbyIconOption(icon: '🎧', label: 'LP/음악감상', group: '음악/악기'),

  // 공예/창작
  HobbyIconOption(icon: '🧶', label: '뜨개질/실뜨기', group: '공예/창작'),
  HobbyIconOption(icon: '📿', label: '비즈공예', group: '공예/창작'),
  HobbyIconOption(icon: '🏺', label: '도자기', group: '공예/창작'),
  HobbyIconOption(icon: '🎨', label: '그림/드로잉', group: '공예/창작'),
  HobbyIconOption(icon: '🧁', label: '베이킹', group: '공예/창작'),
  HobbyIconOption(icon: '👜', label: '가죽공예', group: '공예/창작'),
  HobbyIconOption(icon: '📷', label: '사진촬영', group: '공예/창작'),

  // 힐링/라이프
  HobbyIconOption(icon: '📚', label: '독서/책', group: '힐링/라이프'),
  HobbyIconOption(icon: '🎬', label: '영화감상', group: '힐링/라이프'),
  HobbyIconOption(icon: '☕', label: '핸드드립 커피', group: '힐링/라이프'),
  HobbyIconOption(icon: '🍵', label: '차(Tea)', group: '힐링/라이프'),
  HobbyIconOption(icon: '🪴', label: '식물/가드닝', group: '힐링/라이프'),
  HobbyIconOption(icon: '✍️', label: '글쓰기', group: '힐링/라이프'),
];

const List<String> kHobbyIconGroupNames = [
  '운동/레저',
  '음악/악기',
  '공예/창작',
  '힐링/라이프',
];

/// 하위 호환용 기본 취미 아이콘 문자열 리스트
const List<String> kHobbyIconPresets = [
  '🏃', '🏋️', '🧘', '⛳', '🧗', '🏊', '⛰️', '🎣', '🎳', '🚴',
  '🎤', '🎸', '🎹', '🥁', '🎻', '🎷', '🎧',
  '🧶', '📿', '🏺', '🎨', '🧁', '👜', '📷',
  '📚', '🎬', '☕', '🍵', '🪴', '✍️',
];

/// 초기 기본 취미 데이터 (시작일 기준 N일째 계산 지원)
List<HobbyItem> getInitialHobbies() {
  return [
    HobbyItem(
      id: 'hobby-guitar',
      name: '기타 연습',
      icon: '🎸',
      startDate: DateTime(2026, 6, 14),
      colorHex: '#059669',
      memo: '매일 코드 30분씩 연습하기',
      createdAt: DateTime(2026, 6, 14),
    ),
    HobbyItem(
      id: 'hobby-running',
      name: '주말 러닝',
      icon: '🏃',
      startDate: DateTime(2026, 8, 1),
      colorHex: '#059669',
      memo: '가볍게 5km부터 천천히 페이스 올리기',
      createdAt: DateTime(2026, 8, 1),
    ),
    HobbyItem(
      id: 'hobby-coffee',
      name: '핸드드립 커피',
      icon: '☕',
      startDate: DateTime(2026, 9, 20),
      colorHex: '#059669',
      memo: '다양한 원두 산지 노트 기록',
      createdAt: DateTime(2026, 9, 20),
    ),
  ];
}

/// 초기 취미 세부 일정 데이터 (D-Day 스케줄러)
List<HobbyScheduleItem> getInitialHobbySchedules() {
  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);

  return [
    HobbyScheduleItem(
      id: 'sched-guitar-1',
      hobbyId: 'hobby-guitar',
      title: '기타 줄 갈기 & 프렛 청소',
      date: today.add(const Duration(days: 6, hours: 14)),
      hasTime: true,
      location: '낙원상가 기타스토리',
      memo: '엘릭서 010 스트링 교체 및 레몬오일 도포',
      isCompleted: false,
      createdAt: now,
    ),
    HobbyScheduleItem(
      id: 'sched-guitar-2',
      hobbyId: 'hobby-guitar',
      title: '합주실 정기 밴드 세션',
      date: today.add(const Duration(days: 12, hours: 19, minutes: 30)),
      hasTime: true,
      location: '홍대 사운드스튜디오 A룸',
      memo: '자작곡 인트로 및 2번 곡 솔로 맞춰보기',
      isCompleted: false,
      createdAt: now,
    ),
    HobbyScheduleItem(
      id: 'sched-running-1',
      hobbyId: 'hobby-running',
      title: '한강 10km 정기 러닝',
      date: today.add(const Duration(days: 4, hours: 7, minutes: 30)),
      hasTime: true,
      location: '반포 한강공원 달빛광장',
      memo: '페이스 5:30 유지, 수분 보충 젤 챙기기',
      isCompleted: false,
      createdAt: now,
    ),
    HobbyScheduleItem(
      id: 'sched-coffee-1',
      hobbyId: 'hobby-coffee',
      title: '에티오피아 원두 커핑 & 로스팅 클래스',
      date: today.add(const Duration(days: 15, hours: 14)),
      hasTime: true,
      location: '성수동 블루포트 랩',
      memo: '추출 도구 칼리타 웨이브 지참',
      isCompleted: false,
      createdAt: now,
    ),
  ];
}
