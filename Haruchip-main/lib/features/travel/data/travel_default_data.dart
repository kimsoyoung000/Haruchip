import '../models/inter_trip_plan.dart';
import '../../../core/sample_data.dart';
import '../models/trip_item.dart';

/// 기본 가방 싸기(체크리스트) 심플 템플릿 항목들
final List<PackingCheckItem> kDefaultPackingTemplates = [
  const PackingCheckItem(id: 'pack-tpl-1', title: '신분증 / 여권'),
  const PackingCheckItem(id: 'pack-tpl-2', title: '충전기 & 보조배터리'),
  const PackingCheckItem(id: 'pack-tpl-3', title: '세면도구 & 칫솔'),
  const PackingCheckItem(id: 'pack-tpl-4', title: '여벌 옷 & 속옷'),
  const PackingCheckItem(id: 'pack-tpl-5', title: '상비약 & 선크림'),
];

/// 초기 복수 여행 샘플 데이터 (예정 여행 + 지난 여행 보관함 포함)
List<TripItem> getInitialMockTrips() {
  if (!showSampleData) return <TripItem>[];
  final now = DateTime.now();

  return [
    TripItem(
      id: 'trip-jeju',
      destination: '제주도 힐링 여행',
      startDate: now.add(const Duration(days: 5)),
      endDate: now.add(const Duration(days: 7)),
      themeColorHex: '#0369A1',
      companionUserIds: const ['user_soyoung'],
      companionNames: const ['소영'],
      packingList: const [
        PackingCheckItem(id: 'p-jeju-1', title: '신분증 & 운전면허증', isChecked: true),
        PackingCheckItem(id: 'p-jeju-2', title: '모바일 탑승권', isChecked: true),
        PackingCheckItem(id: 'p-jeju-3', title: '보조배터리 & 충전기', isChecked: false),
        PackingCheckItem(id: 'p-jeju-4', title: '편한 운동화 & 선크림', isChecked: false),
      ],
      daySchedules: [
        DayScheduleItem(
          id: 'ds-jeju-1',
          dayNumber: 1,
          date: now.add(const Duration(days: 5)),
          time: '08:30',
          title: '김포공항 출발',
          location: '김포공항 국내선',
          transportType: ScheduleTransportType.flight,
          flightOrTrainNo: '7C113',
          seatNumber: '12A',
          applySameTransportToAll: true,
          passengerTickets: const [
            TransportSeatEntry(
              travelerName: '나',
              carrierOrFlightNo: '7C113',
              seatNumber: '12A',
            ),
            TransportSeatEntry(
              travelerName: '소영',
              carrierOrFlightNo: '7C113',
              seatNumber: '12B',
            ),
          ],
        ),
        DayScheduleItem(
          id: 'ds-jeju-2',
          dayNumber: 1,
          date: now.add(const Duration(days: 5)),
          time: '11:00',
          title: '제주 렌터카 인수 & 애월 해안도로',
          location: '제주공항 렌터카 셔틀',
        ),
        DayScheduleItem(
          id: 'ds-jeju-3',
          dayNumber: 2,
          date: now.add(const Duration(days: 6)),
          time: '14:00',
          title: '서귀포 바다전망 카페 & 흑돼지 저녁',
          location: '서귀포시 중문',
        ),
      ],
      expenses: [
        TripExpenseItem(
          id: 'exp-jeju-1',
          payerName: '나',
          amount: 148000,
          description: '렌터카 예약금',
          createdAt: now.subtract(const Duration(days: 2)),
        ),
        TripExpenseItem(
          id: 'exp-jeju-2',
          payerName: '소영',
          amount: 92000,
          description: '숙소 바비큐 & 조식',
          createdAt: now.subtract(const Duration(days: 1)),
        ),
      ],
    ),
    TripItem(
      id: 'trip-osaka',
      destination: '오사카 & 교토 단풍 투어',
      startDate: now.add(const Duration(days: 35)),
      endDate: now.add(const Duration(days: 39)),
      themeColorHex: '#0369A1',
      packingList: const [
        PackingCheckItem(id: 'p-osaka-1', title: '여권 (유효기간 확인)', isChecked: true),
        PackingCheckItem(id: 'p-osaka-2', title: '110V 어댑터', isChecked: false),
        PackingCheckItem(id: 'p-osaka-3', title: '트래블로그 카드 엔화 충전', isChecked: true),
        PackingCheckItem(id: 'p-osaka-4', title: '휴족시간 & 소화제', isChecked: false),
      ],
      daySchedules: [
        DayScheduleItem(
          id: 'ds-osaka-1',
          dayNumber: 1,
          date: now.add(const Duration(days: 35)),
          time: '09:10',
          title: '인천공항 T1 출국',
          location: '인천공항 제1여객터미널',
          transportType: ScheduleTransportType.flight,
          flightOrTrainNo: 'MM028',
          seatNumber: '15C',
        ),
        DayScheduleItem(
          id: 'ds-osaka-2',
          dayNumber: 1,
          date: now.add(const Duration(days: 35)),
          time: '15:00',
          title: '난바 오리엔탈 호텔 체크인',
          location: '오사카 주오구 센니치마에',
        ),
        DayScheduleItem(
          id: 'ds-osaka-3',
          dayNumber: 2,
          date: now.add(const Duration(days: 36)),
          time: '08:00',
          title: '유니버설 스튜디오 재팬',
          location: '오사카 코노하나구',
        ),
      ],
    ),
    TripItem(
      id: 'trip-gyeongju-past',
      destination: '경주 여행',
      startDate: now.subtract(const Duration(days: 40)),
      endDate: now.subtract(const Duration(days: 38)),
      themeColorHex: '#0369A1',
      companionUserIds: const ['user_minji'],
      companionNames: const ['민지'],
      packingList: const [
        PackingCheckItem(id: 'p-gj-1', title: 'KTX 모바일 승차권', isChecked: true),
        PackingCheckItem(id: 'p-gj-2', title: '보조배터리 & 삼각대', isChecked: true),
      ],
      daySchedules: [
        DayScheduleItem(
          id: 'ds-gj-1',
          dayNumber: 1,
          date: now.subtract(const Duration(days: 40)),
          time: '09:00',
          title: '황리단길',
          location: '경주 시내',
        ),
        DayScheduleItem(
          id: 'ds-gj-2',
          dayNumber: 1,
          date: now.subtract(const Duration(days: 40)),
          time: '13:30',
          title: '포석정지',
          location: '경북 경주시',
        ),
        DayScheduleItem(
          id: 'ds-gj-3',
          dayNumber: 1,
          date: now.subtract(const Duration(days: 40)),
          time: '17:00',
          title: '나정 고운모래 해변',
          location: '감포·불국사 주변',
        ),
      ],
      expenses: [
        TripExpenseItem(
          id: 'exp-gj-1',
          payerName: '나',
          amount: 112000,
          description: 'KTX 왕복 승차권',
          createdAt: now.subtract(const Duration(days: 40)),
        ),
        TripExpenseItem(
          id: 'exp-gj-2',
          payerName: '민지',
          amount: 68000,
          description: '황리단길 점심 & 카페',
          createdAt: now.subtract(const Duration(days: 40)),
        ),
      ],
    ),
  ];
}

/// 초기 여행 사이사이 계획(레거시 호환 유지)
List<InterTripPlan> getInitialMockInterPlans() {
  if (!showSampleData) return <InterTripPlan>[];
  return const [];
}
