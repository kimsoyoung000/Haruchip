# 하루칩 (HaruChip) MariaDB 데이터 전수 추출 및 Spring Boot 백엔드 통합 명세서

> **문서 목적**: Flutter 클라이언트 코드(`Haruchip-main/lib/`) 내 하드코딩·로컬 저장된 **모든 초기/프리셋/운영 데이터 및 도메인 구조**를 100% 추출하여, 향후 **Spring Boot 3 + MariaDB 10.x/11.x** 서버에서 클라이언트 잔여 데이터 0%로 완전 서빙할 수 있도록 작성된 백엔드·프론트엔드 통합 기술 명세서입니다.
>
> - **작성 기준일**: 2026-12-01
> - **대상 프로젝트**: `Haruchip-main` (Flutter 3.x / Dart ^3.6.0 / Riverpod 2.6.1)
> - **타깃 백엔드 스택**: Spring Boot 3.3+ (Java 21), Spring Data JPA (Hibernate 6), MariaDB 10.11 / 11.x (`utf8mb4_unicode_ci`)
> - **타깃 프론트엔드 통신 스택**: Flutter + Riverpod + Dio (Repository 패턴 교체, UI 위젯 수정 0건)
> - **독자**: 백엔드 개발자(언니) · 프론트엔드 개발자(소영)

---

## 목차 (Table of Contents)

1. [앱 내 전체 데이터 소스 · 로컬 저장소 · 도메인 모델 전수 인벤토리](#1-앱-내-전체-데이터-소스--로컬-저장소--도메인-모델-전수-인벤토리)
   - [1.1 로컬 영속 저장소 키 및 원격(Firestore) 컬렉션 전수 맵](#11-로컬-영속-저장소-키-및-원격firestore-컬렉션-전수-맵)
   - [1.2 핵심 5대 표준 도메인 모델 구조 (`lib/models/`)](#12-핵심-5대-표준-도메인-모델-구조-libmodels)
   - [1.3 카테고리 동적 `metadata` JSON 키 전수 인벤토리 (38종)](#13-카테고리-동적-metadata-json-키-전수-인벤토리-38종)
   - [1.4 앱 내 하드코딩 프리셋 · 마스터 DB · 샘플 목업 전수 카탈로그](#14-앱-내-하드코딩-프리셋--마스터-db--샘플-목업-전수-카탈로그)
   - [1.5 유저 환경 설정 · 알림 · 커스텀 태그 · 보안 규칙 데이터](#15-유저-환경-설정--알림--커스텀-태그--보안-규칙-데이터)
2. [MariaDB 10.x / 11.x 최적화 정규화 DDL (CREATE TABLE 전체)](#2-mariadb-10x--11x-최적화-정규화-ddl-create-table-전체)
   - [2.1 데이터베이스 생성 및 공통 설계 규약](#21-데이터베이스-생성-및-공통-설계-규약)
   - [2.2 핵심 5대 도메인 & 인증/설정/알림 DDL](#22-핵심-5대-도메인--인증설정알림-ddl)
   - [2.3 모임 협업(일정 조율 · 공지 · 투표 · 정산) DDL](#23-모임-협업일정-조율--공지--투표--정산-ddl)
   - [2.4 카테고리별 세부 도메인(커플 · 다이어리 · 군대 · 시험 · 아기 · 반려동물 · 생일 · 덕질 · 솔로 · 여행 · 웨딩 · 취미 · 일정/목표/루틴) DDL](#24-카테고리별-세부-도메인-ddl)
   - [2.5 프리셋 / 마스터 데이터 전용 테이블 DDL](#25-프리셋--마스터-데이터-전용-테이블-ddl)
3. [초기 프리셋 데이터 적재 SQL (INSERT INTO 전수 스크립트)](#3-초기-프리셋-데이터-적재-sql-insert-into-전수-스크립트)
   - [3.1 공통 카테고리 메타데이터 · 아이콘(114종) · 컬러(104종) · 스킨/테마/공휴일/금칙어/약관](#31-공통-카테고리-메타데이터--아이콘114종--컬러104종--스킨테마공휴일금칙어약관)
   - [3.2 시험/자격증 공식 공시 일정 DB (16개 시험 · 35개 회차 · 122개 단계)](#32-시험자격증-공식-공시-일정-db-16개-시험--35개-회차--122개-단계)
   - [3.3 반려동물 대분류(28종) 및 세부 품종(142종) DB](#33-반려동물-대분류28종-및-세부-품종142종-db)
   - [3.4 아기 국가 필수 예방접종(35차수) · 영유아 건강검진(8차수) · 성장 마일스톤(7종) · 준비물 체크리스트](#34-아기-국가-필수-예방접종35차수--영유아-건강검진8차수--성장-마일스톤7종--준비물-체크리스트)
   - [3.5 K-POP 아티스트(16그룹) 및 멤버(107명) 프리셋 DB](#35-k-pop-아티스트16그룹-및-멤버107명-프리셋-db)
   - [3.6 취미 아이콘(30종) · 여행 짐싸기(5종) · Y2K 스티커(28종) · 군대 규정(5종) · 빠른 추천 선택지](#36-취미-아이콘30종--여행-짐싸기5종--y2k-스티커28종--군대-규정5종--빠른-추천-선택지)
   - [3.7 웨딩 표준 체크리스트(57항목) · 60대 예산 마스터 템플릿(60항목) · 사후 정산(6항목)](#37-웨딩-표준-체크리스트57항목--60대-예산-마스터-템플릿60항목--사후-정산6항목)
4. [Spring Boot 3 (JPA / Hibernate) 엔티티 및 REST API 통합 명세](#4-spring-boot-3-jpa--hibernate-엔티티-및-rest-api-통합-명세)
   - [4.1 공통 기반 설정 (`application.yml`, `BaseEntity`, 공통 Enum)](#41-공통-기반-설정-applicationyml-baseentity-공통-enum)
   - [4.2 JPA `@Entity` 전체 1:1 매핑 명세 (전 91개 테이블 완비)](#42-jpa-entity-전체-11-매핑-명세-전-91개-테이블-완비)
   - [4.3 REST API 엔드포인트 통합 명세 및 Request / Response DTO JSON](#43-rest-api-엔드포인트-통합-명세-및-request--response-dto-json)
5. [Flutter 프론트엔드 통신 교체 가이드 (Repository 패턴 전환)](#5-flutter-프론트엔드-통신-교체-가이드-repository-패턴-전환)
   - [5.1 UI 무변경 Repository 교체 아키텍처](#51-ui-무변경-repository-교체-아키텍처)
   - [5.2 필수 패키지 추가 및 공용 `DioClient` · `AuthInterceptor` 구현](#52-필수-패키지-추가-및-공용-dioclient--authinterceptor-구현)
   - [5.3 Before (LocalStore) vs After (Remote Dio) 1:1 완전 비교 예시](#53-before-localstore-vs-after-remote-dio-11-완전-비교-예시)
   - [5.4 클라이언트 잔존 하드코딩 · 목업 데이터 제거 체크리스트 (클라이언트 0% 달성)](#54-클라이언트-잔존-하드코딩--목업-데이터-제거-체크리스트-클라이언트-0-달성)
   - [5.5 백엔드(언니) · 프론트엔드(소영) 병렬 협업 실행 로드맵](#55-백엔드언니--프론트엔드소영-병렬-협업-실행-로드맵)

---

## 1. 앱 내 전체 데이터 소스 · 로컬 저장소 · 도메인 모델 전수 인벤토리

### 1.1 로컬 영속 저장소 키 및 원격(Firestore) 컬렉션 전수 맵

현재 Flutter 앱은 `SharedPreferences` 기반 `LocalStore` (`UserScopedLocalStore` 래핑 시 `u.{uid}.{key}` 프리픽스), 개별 파일(`haruchip_baby_sections.json`), 메모리 전용 Riverpod 상태, 일부 Firestore 컬렉션으로 데이터가 분산되어 있습니다. 서버 이관 시 아래 **모든 키와 메모리 상태를 MariaDB 테이블로 단일화**합니다.

| 구분 | 저장소 키 / 경로 / 컬렉션 | 정의 파일 경로 | 현재 저장 형태 | 이관 대상 MariaDB 테이블 |
|---|---|---|---|---|
| **LocalStore (계정동기화)** | `haruchip.categories.v1` | `lib/services/storage/local_store.dart` | JSON Array (`CategoryModel`) | `categories` + 각 도메인 상세 테이블 |
| **LocalStore (계정동기화)** | `haruchip.plans.v1` | `lib/services/storage/local_store.dart` | JSON Array (`PlanItem`) | `unified_schedules`, `schedule_repeat_rules`, `schedule_room_links` |
| **LocalStore (계정동기화)** | `haruchip.trash.v1` | `lib/services/storage/local_store.dart` | JSON Array (`TrashItem`) | `trash_items` (+ 각 엔티티 `is_deleted`, `deleted_at`) |
| **LocalStore (계정동기화)** | `haruchip.couple.v1` | `lib/services/storage/local_store.dart` | JSON Object (`CoupleRelationship`) | `couple_relationships`, `couple_reunion_periods` |
| **LocalStore (계정동기화)** | `haruchip.calendarDisplaySettings.v1` | `lib/services/storage/local_store.dart` | JSON Object (`CalendarDisplaySettings`) | `user_settings` |
| **LocalStore (계정동기화)** | `haruchip.appFontSettings.v1` | `lib/services/storage/local_store.dart` | JSON Object (`AppFontSettings`) | `user_settings` |
| **LocalStore (개별키)** | `haruchip.friends.system.v1` | `lib/features/friends/providers/friend_system_provider.dart` | JSON Object (`FriendSystemState`) | `users`, `friend_relationships`, `category_partner_links` |
| **LocalStore (개별키)** | `haruchip.military.service.v2` | `lib/features/military/providers/military_provider.dart` | JSON Object (`MilitaryService`) | `military_services`, `military_leave_records` |
| **LocalStore (개별키)** | `haruchip.wedding.target_budget.v1` | `lib/features/wedding/providers/wedding_budget_provider.dart` | 정수 문자열 (`int`) | `wedding_profiles.target_budget` |
| **LocalStore (개별키)** | `haruchip.wedding.extras.v1` | `lib/features/wedding/providers/wedding_extras_provider.dart` | JSON Object (`WeddingExtrasState`) | `wedding_profiles`, `wedding_invitation_meetings`, `wedding_after_tasks` |
| **LocalStore (개별키)** | `haruchip_legal_consent_v1` | `lib/features/onboarding/providers/legal_consent_provider.dart` | JSON Object (`LegalConsentState`) | `user_legal_consents` |
| **로컬 파일** | `haruchip_baby_sections.json` | `lib/features/categories/screens/category_detail_screen.dart` | JSON File (아기 섹션 순서/숨김) | `baby_profiles.section_order_json`, `hidden_sections_json` |
| **샌드박스 로컬 파일** | `<appDocs>/haruchip_icons/icon_*.jpg` | `lib/core/icons/haruchip_icon_registry.dart` | 로컬 이미지 (`file:` 키) | Object Storage(S3/GCS/MinIO) 업로드 후 HTTPS URL 저장 |
| **메모리 전용 상태** | `travelTripListProvider` / `interTripPlanListProvider` | `lib/features/travel/providers/travel_provider.dart` | In-Memory List | `travel_plans`, `travel_companions`, `travel_checklists`, `travel_day_schedules`, `travel_transport_tickets`, `travel_expenses`, `inter_trip_plans` |
| **메모리 전용 상태** | `weddingListProvider` / `weddingBudgetListProvider` | `lib/features/wedding/providers/wedding_provider.dart` 외 | In-Memory List | `wedding_checklists`, `wedding_budgets` |
| **메모리 전용 상태** | `hobbyListProvider` / `hobbyScheduleListProvider` | `lib/features/hobby/providers/hobby_provider.dart` | In-Memory List | `hobbies`, `hobby_schedules` |
| **메모리 전용 상태** | `groupListProvider` / `groupScheduleListProvider` | `lib/features/group/providers/group_category_provider.dart` | In-Memory List | `group_rooms`, `unified_schedules` |
| **메모리 전용 상태** | `y2kDiaryProvider` | `lib/features/couple/providers/y2k_diary_provider.dart` | In-Memory Map | `diary_entries`, `diary_todos`, `diary_placed_stickers` |
| **메모리 전용 상태** | `categoryCustomTagsProvider` | `lib/features/categories/providers/custom_tags_provider.dart` | In-Memory Map | `category_custom_tags` |
| **메모리 전용 상태** | `notificationListProvider` | `lib/features/home/providers/notification_provider.dart` | Mock List | `notifications` |
| **메모리 전용 상태** | `dashboardViewModeProvider`, `calendarIntegrationProvider`, `appPermissionsProvider`, `SettingsScreen` 로컬 state | `lib/features/onboarding/providers/*`, `lib/features/settings/screens/settings_screen.dart` | In-Memory / Widget State | `user_settings`, `user_oauth_tokens` |
| **Firestore (현재 원격)** | `users/{uid}`, `users/{uid}/appData/{key}`, `users/{uid}/friend_requests/{fromUid}` | `user_data_remote.dart`, `friend_system_provider.dart` | Firestore Document | `users`, `friend_relationships`, `user_legal_consents` |
| **Firestore (현재 원격)** | `scheduleRooms/{roomId}` (`members`, `availability`, `comments`, `events`), `inviteCodes/{code}` | `lib/features/calendar/data/room_remote.dart` | Firestore Subcollections | `group_rooms`, `group_members`, `group_invite_codes`, `group_availabilities`, `group_notice_comments`, `unified_schedules` |
| **Firestore (현재 원격)** | `category_partner_rooms/{roomId}`, `military_shared_rooms/{code}` | `friend_system_provider.dart`, `military_provider.dart` | Firestore Document | `category_partner_links`, `military_services` |

---

### 1.2 핵심 5대 표준 도메인 모델 구조 (`lib/models/`)

앱은 백엔드 JPA 전환을 염두에 두고 `lib/models/` 하위에 **5대 표준 도메인 모델**을 이미 정의해 두었습니다.

#### ① `AppUser` (`lib/models/user/app_user.dart`)
| Dart 필드 | 타입 | 기본값 / 제약 | 설명 |
|---|---|---|---|
| `id` (`uid` alias) | `String` | UUID / Firebase UID | 전역 사용자 고유 식별자 |
| `email` | `String` | `''` | 소셜 로그인 이메일 |
| `provider` | `String` | `'local'` | `'google'`, `'apple'`, `'kakao'`, `'local'` |
| `nickname` | `String` | `'하루칩 여행자'` | 2~10자, 공백제외·금칙어 필터 적용 |
| `tag` | `String` | 4자리 난수 (`^[A-Z0-9]{4}$`, 혼동문자 `I,O,0,1` 제외) | 배틀태그 (`ABCDEFGHJKLMNPQRSTUVWXYZ23456789`) |
| `fullHandle` (파생) | `String` | `'$nickname#$tag'` | 전역 유니크 핸들 (예: `소영#7F2K`) |
| `profileImageUrl` (`photoUrl` alias) | `String?` | `null` | 프로필 이미지 URL |
| `avatarIcon` | `String` | `'simple_chick'` | 화이트리스트 아이콘 키 |
| `marketingAgreedAt` | `DateTime?` | `null` | 마케팅 수신 동의 시각 |
| `isDeleted` | `bool` | `false` | 회원 탈퇴 Soft Delete 플래그 |
| `createdAt` | `DateTime` | `DateTime.now()` | 계정 생성 일시 |

#### ② `FriendRelationship` (`lib/models/friend/friend_relationship.dart`)
| Dart 필드 | 타입 | 기본값 / 제약 | 설명 |
|---|---|---|---|
| `id` | `String` | PK | 관계 고유 ID |
| `targetUser` | `AppUser` | FK (`target_user_id`) | 상대방 사용자 |
| `status` | `FriendStatus` | `pending \| incoming \| accepted \| blocked` | 단일 친구 관계 상태 Enum |
| `alias` | `String?` | `null` | 소유자가 지정한 상대방 로컬 별칭 |
| `createdAt` | `DateTime` | `DateTime.now()` | 관계 생성/갱신 시각 |

> **추가 연계 모델 (`CategoryPartnerLink`, `lib/features/friends/models/battle_tag_user.dart`)**:
> 커플(`couple`)·군대(`military`)·결혼(`wedding`) 1:1 실시간 파트너 동기화 링크 (`categoryKey`, `partner`, `roomId`, `connectedAt`).

#### ③ `GroupRoom` & `GroupMember` (`lib/models/group/group_room.dart` + `lib/features/calendar/models/schedule_room.dart`)
- **`GroupRoom` / `ScheduleRoom`**: `id` (`grp_` + SHA-256 24자 또는 UUID), `title`/`name`, `description`, `categoryTag` (기본 `'모임'`), `inviteCode` (`HC-XXXXXX`, 다회용 7일 만료), `groupCommonColorHex`/`sharedEventColorHex` (기본 `'#FFE699'`), `creatorId`, `confirmedDate` (`YYYY-MM-DD`), `settlementConfirmedAt`, `isDeleted`, `deletedAt`, `createdAt`.
- **`GroupMember` (`RoomMember`)**: `userId`/`uid`, `nickname`/`name`, `profileImageUrl`/`customPhotoUrl`, `memberColorHex`/`colorHex` (1인 1색, 기본 `'#DFE7FD'`), `role` (`GroupRole`: `host`, `subHost`, `member`), `icon` (기본 `'👤'`), `usesCustomProfile`, `payoutInfo` (CLAUDE.md §4 계좌/토스아이디/카카오페이 송금코드 확장 필드).
- **모임 하위 협업 엔티티**:
  - `RoomInvitation`: 친구 초대 (`id`, `roomId`, `roomName`, `categoryTag`, `inviterName`, `createdAt`)
  - `availability`: 멤버별 가능 날짜·시간대 (`dates`: `YYYY-MM-DD` → `[{start, end}]`)
  - `RoomSharedEvent`: 모임 공유 일정 (`id`, `roomId`, `title`, `authorUid`, `date`, `endDate`, `time`, `isAllDay`, `location`, `memo`, `participantUids`, `isSharedGroupEvent`, `isDeleted`, `deletedAt`)
  - `RoomNotice` & `NoticeComment`: 핀 고정, 읽음 확인(`confirmedMemberUids`), 댓글 목록, 확정 모임 댓글(`meetingComments`)
  - `RoomVote` & `VoteOption`: 복수/익명 투표, 마감 기한(`deadline`), 조기 종료(`isClosed`), 득표자 목록(`voterUids`)
  - `SettlementRecord` & `SettlementRound` & `SettlementException`: 다차수 정산, 예외 공제(`exemptMemberUids`), 멤버별 정산액(`perMemberAmounts`), 송금 완료 상태(`transferStatus`)

#### ④ `UnifiedScheduleItem` (`lib/models/calendar/unified_schedule_item.dart` + `lib/features/plan/models/plan_item.dart`)
| Dart 필드 | 타입 | 설명 |
|---|---|---|
| `id` | `String` | 일정 고유 ID |
| `categoryId` (`categoryInstanceId`) | `String?` | 소속 카테고리 인스턴스 UUID |
| `categoryKey` | `String` | `'plan'`, `'exam'`, `'couple'`, `'wedding'`, `'travel'`, `'hobby'`, `'military'`, `'birthday'`, `'baby'`, `'pet'`, `'goal'`, `'routine'`, `'fandom'`, `'group'` |
| `title` | `String` | 일정 제목 |
| `startDate` / `endDate` | `DateTime` | 시작·종료 일시 (`deadlineTime`/`endDeadlineTime` 통합) |
| `isAllDay` | `bool` | 종일 일정 여부 |
| `labelColorHex` | `String` | 캘린더 칩 대표 색상 Hex (`#FFE699`) |
| `fillLabelBackground` | `bool` | 라벨 배경 채움 여부 (`false`: 좌측 세로 바, `true`: 파스텔 배경) |
| `ddayType` (`displayMode`) | `String` | `'countdown'`(`dday`), `'countup'`(`daysCount`), `'anniversary'`(`monthsCount`), `'none'` |
| `groupId` (`roomLinks`) | `String?` / `List<String>` | 연동 모임 방 ID |
| `isCommonGroupEvent` | `bool` | 2인 이상 공통 참여 모임 일정 여부 |
| `source` | `String` | `'personal'`, `'google'`, `'naver'` |
| `isPublic` | `bool` | 친구 공개 여부 (기본 `false`) |
| `planItemId` | `String?` | 원본 `PlanItem` 참조 ID (통합 후 자기 자신 PK와 일치) |
| **확장 `PlanItem` 속성** | — | `kanbanStatus`(`todo\|inProgress\|done`), `priority`(`low\|medium\|high`), `reminder`(`EventReminder` 8종), `repeatConfig`(`RepeatType` + `weekdays` + `daysOfMonth` + `daysOfYear`), `calendarSync`(`google`, `naver`, `haruchip`), `photoUrl`, `isPredicted`, `examTimeline` |

#### ⑤ `TrashItem` (`lib/models/trash/trash_item.dart`)
| Dart 필드 | 타입 | 설명 |
|---|---|---|
| `id` | `String` | 휴지통 항목 ID |
| `entityType` | `TrashEntityType` | 13종: `plan`, `goal`, `appointment`, `routine`, `diary`, `settlement`, `notice`, `vote`, `event`, `room`, `category`, `exam`, `birthday` |
| `originalTitle` | `String` | 삭제 당시 원본 제목 |
| `deletedAt` | `DateTime` | 최초 삭제 시각 (30일 경과 시 배치 영구 파기) |
| `originalData` | `Map<String, dynamic>` | 복구용 원본 JSON 스냅샷 (미러 `planItems` 포함) |
| `categoryKey` | `String?` | 소속 카테고리 키 |
| `roomId` | `String?` | 소속 모임 방 ID |
| `authorName` | `String?` | 작성자명 |

---

### 1.3 카테고리 동적 `metadata` JSON 키 전수 인벤토리 (38종)

현재 Flutter의 `CategoryModel.metadata` (`Map<String, dynamic>`)에 비정형 JSON으로 뭉쳐 저장되던 38개 키를 전부 식별하여 정규화 MariaDB 컬럼/테이블로 분리했습니다.

| `metadata` 키 | 사용 도메인 | 타입 | 정규화 이관 테이블 / 컬럼 |
|---|---|---|---|
| `isInitialized` | 공통 | `bool` | `categories.is_initialized` |
| `showVisualCard` | 공통 | `bool` | `categories.show_visual_card` |
| `fillCalendarLabelBg` | 공통 | `bool` | `categories.fill_calendar_label_bg` |
| `skinTheme` | 공통(감성형) | `CategorySkinTheme` | `categories.skin_theme_id` / `skin_theme_json` |
| `partnerUid`, `partnerRoomId`, `coEditors` | 커플/군대/웨딩 | `String` / `List<String>` | `category_partner_links` |
| `exams` | 시험 | `List<ExamProfile>` | `exam_profiles`, `exam_stages`, `exam_subjects` |
| `babyProfile`, `babyName`, `birthDate`, `gender`, `bloodType`, `photoUrl`, `feedingIntervalHours` | 아기 | `BabyProfile` (+ 레거시 키) | `baby_profiles`, `baby_care_logs`, `baby_vaccine_records`, `baby_checkup_records`, `baby_growth_records` |
| `babySectionOrder`, `babyHiddenSections`, `babySectionGuideShown` | 아기 UI 설정 | `List<String>`, `bool` | `baby_profiles.section_order_json`, `hidden_sections_json`, `section_guide_shown` |
| `pets` | 반려동물 | `List<PetProfile>` | `pet_profiles` |
| `friends` | 생일 | `List<BirthdayProfile>` | `birthday_profiles` |
| `starName`, `fandomName`, `debutDate`, `fandomStartDate`, `members`, `topkku`, `albumPhotos` | 덕질 | `FandomMember`, `FandomTopkkuCard`, `List<String>` | `fandom_profiles`, `fandom_members` |
| `soloProfile`, `soloStartDate` | 솔로 (레거시) | `SoloProfile` | `solo_profiles` (과거 백업 호환) |
| `enlistDate`, `dischargeDate`, `branch`, `nextLeaveDate`, `totalVacationDays`, `usedVacationDays` | 군대 (레거시 메타) | `MilitaryService` | `military_services`, `military_leave_records` |
| `appointments` | 일정/약속 | `List<AppointmentItem>` | `appointments`, `appointment_subtasks` |
| `goals` | 목표/버킷리스트 | `List<GoalItem>` | `goals` |
| `routines` | 루틴/주간계획 | `List<RoutineItem>` | `routines` |

---

### 1.4 앱 내 하드코딩 프리셋 · 마스터 DB · 샘플 목업 전수 카탈로그

클라이언트에서 완전히 제거하고 서버 API(`/api/v1/presets/...`)로 이관해야 할 정적 데이터 전체 목록입니다.

| # | 프리셋 / 마스터 데이터명 | 원본 Dart 파일 | 항목 수 | 서버 테이블 |
|---|---|---|---|---|
| 1 | 기본 카테고리 메타데이터 (`kOnboardingCategories`, `ddayTitlePlaceholder`, `kDefaultGoogleCalendarSync`, `getCategoryColorHex`) | `onboarding_categories.dart`, `category_types.dart` | 14종 | `preset_category_types` |
| 2 | 화이트리스트 벡터 아이콘 (`HaruChipIconRegistry`) | `lib/core/icons/haruchip_icon_registry.dart` | 114건 (56×2 + Fallback 2) | `preset_icons` |
| 3 | 컬러 팔레트 (`kFreeColorPresets` 7 + `kPreset50PastelColors` 50 + `kThemedColorPaletteGroups` 36 + 루틴 6 + 테이프 5) | `colors.dart`, `schedule_room.dart`, `themed_color_palette_sheet.dart`, `add_routine_modal.dart`, `y2k_sticker_drawer.dart` | 104건 | `preset_color_palettes` |
| 4 | Y2K 카테고리 스킨 테마 (`Y2kSkinPresets.all`) | `category_skin_theme.dart` | 6종 | `preset_skin_themes` |
| 5 | 캘린더 테마 프리셋 (`CalendarThemePreset.presets`) | `calendar_display_settings.dart` | 5종 | `preset_calendar_themes` |
| 6 | 시험/자격증 공식 공시 DB (`kOfficialExamPresets`) | `official_exam_database.dart` | 16개 시험 · 35개 회차 · 122개 단계 | `preset_official_exams`, `preset_official_exam_rounds`, `preset_official_exam_stages` |
| 7 | 반려동물 대분류 및 세부 품종 (`kPetCategories`) | `pet_profile.dart` | 28종 대분류 · 142종 품종 | `preset_pet_species`, `preset_pet_breeds` |
| 8 | 아기 국가 필수 예방접종 (`kDefaultVaccineDoses`) | `baby_health_database.dart` | 35차수 | `preset_baby_vaccines` |
| 9 | 아기 영유아 건강검진 (`kDefaultHealthCheckupDoses`) | `baby_health_database.dart` | 8차수 | `preset_baby_checkups` |
| 10 | 아기 성장 마일스톤 & 준비물 (`kBabyGrowthMilestones`, `kBabyMilestones`) | `baby_health_database.dart`, `baby_milestones.dart` | 7마일스톤 · 7체크리스트 | `preset_baby_milestones` |
| 11 | K-POP 아티스트 & 멤버 프리셋 (`KpopArtistDatabase.presets`) | `kpop_artist_presets.dart` | 16그룹 · 107멤버 | `preset_kpop_artists`, `preset_kpop_members` |
| 12 | 취미 아이콘 & 추천 일정 (`kHobbyIconOptions`, `_quickSuggestions`) | `hobby_default_data.dart`, `add_hobby_schedule_modal.dart` | 30아이콘 · 5추천 | `preset_hobby_icons`, `preset_quick_suggestions` |
| 13 | 여행 기본 짐싸기 & 사이계획 (`kDefaultPackingTemplates`, `_quickPresets`) | `travel_default_data.dart`, `add_inter_plan_modal.dart` | 5짐싸기 · 6사이계획 | `preset_travel_packing_items`, `preset_quick_suggestions` |
| 14 | 웨딩 표준 체크리스트 마스터 (`createDefaultWeddingMasterItems`) | `wedding_standard_items.dart` | 57항목 (스타터 5개 플래그 포함) | `preset_wedding_checklists` |
| 15 | 웨딩 60대 예산 마스터 (`create60WeddingBudgetMasterTemplates`) | `wedding_budget_master_items.dart` | 60항목 | `preset_wedding_budget_templates` |
| 16 | 웨딩 본식 후 사후 정산 (`createDefaultAfterWeddingTasks`) | `wedding_extras_models.dart` | 6항목 | `preset_wedding_after_tasks` |
| 17 | Y2K 스티커 팩 & 도장 (`kDefaultStickerPacks`, `kStampTypes`) | `y2k_diary_models.dart`, `y2k_stamp_board.dart` | 22스티커 · 6도장 | `preset_y2k_stickers` |
| 18 | 군종별 복무기간/계급 규정 (`totalServiceMonths`) | `military_rank.dart` | 5군종 | `preset_military_branches` |
| 19 | 대한민국 고정 공휴일 (`kKoreanHolidays`, `_kKoreanFixedHolidays`) | `month_grid.dart`, `military_rank.dart` | 8일 | `preset_korean_holidays` |
| 20 | 닉네임 금칙어/예약어 (`_kForbiddenNicknameTokens`) | `input_sanitizer.dart` | 15개 | `preset_forbidden_nicknames` |
| 21 | 법적 약관 전문 (`HaruLegalDocuments`) | `legal_consent.dart` | 3종 | `preset_legal_documents` |
| 22 | 기타 UI 선택지 프리셋 (타임존 17종, 모임 태그 8종, 정기모임 주기 5종, 모임 빠른제목 6종, 수유텀 6종, 이모지 프리셋 30/19/7종) | `common_date_time_picker.dart`, `create_room_dialog.dart`, `add_group_modal.dart`, `category_onboarding_sheets.dart` 등 | 통합 관리 | `preset_quick_suggestions` |

> **클라이언트 내 제거 대상 샘플/목업 데이터 목록 (운영 DB 적재 금지 — 개발/테스트 프로파일 전용)**:
> `kDiscoverableSampleUsers`(6명), `mockCalendarEvents`(3건), `mockScheduleRooms`(2방), `mockPlanItems`(6건), `mockCoupleRelationship`(1건), `mockMilitaryService`(1건), `mockNotifications`(2건), `kDefaultMockBirthdayFriends`(4명), `kDefaultMockAppointments`(3건), `kDefaultMockGoals`(5건), `kDefaultMockRoutines`(3건), `kDefaultGroupCategories`(3개) + `kDefaultGroupMeetingSchedules`(5건), `getInitialHobbies()`(3개) + `getInitialHobbySchedules()`(4건), `getInitialMockTrips()`(3건), `createDefaultWeddingBudgetItems()`(11건), `WeddingExtrasNotifier` 샘플 청모(2건), `Y2KDiaryNotifier` 초기 투두(3건)/스티커(3건), `kDefaultMockTrashItems`(3건).

---

### 1.5 유저 환경 설정 · 알림 · 커스텀 태그 · 보안 규칙 데이터

1. **앱 전역 폰트 & 캘린더 표시 설정** (`user_settings`):
   - `app_font_family`: `system | pretendard | nanumSquareRound | maruBuri | cookieRun | gmarketSans`
   - `app_font_size`: `small(0.92) | normal(1.0) | large(1.08) | extraLarge(1.16)`
   - `dashboard_view_mode`: `vertical | box`
   - `calendar_font_size`: `xs(0.85) | sm(0.92) | md(1.0) | lg(1.12) | xl(1.24)`
   - `calendar_font_weight`: `thin | light | regular | bold`
   - `calendar_show_time`, `calendar_compact_time_event`, `calendar_show_lunar`, `calendar_start_on_monday`, `calendar_scroll_direction` (`horizontal | vertical`), `calendar_theme_color_name` (기본 `'포테이토 칩'`), `calendar_has_seen_onboarding`
2. **외부 캘린더 동기화 & 알림 마스터 설정** (`user_settings`, `user_oauth_tokens`):
   - `google_calendar_enabled`, `google_target_calendar_id` (`primary`), `naver_calendar_enabled`, `naver_target_calendar_id` (`default`), `calendar_sync_interval` (`realtime | hourly | onAppLaunch | manual`)
   - `push_enabled`, `daily_briefing_time` (`09:00`), `sound_enabled`, `vibration_enabled`
   - `perm_notification`, `perm_photos`, `perm_photos_limited`, `perm_camera`, `perm_calendar`, `perm_settlement`
   - OAuth2 Access/Refresh Token은 서버 DB `user_oauth_tokens` 테이블에 **AES-256-GCM 암호화**하여 저장(OWASP §9-2 준수).
3. **커스텀 태그** (`category_custom_tags`):
   - `categoryCustomTagsProvider` (`Map<String, List<String>>`) → `(user_id, category_key, tag_name)` 복합 유니크 제약.
4. **알림 센터 & 예약 푸시** (`notifications`):
   - `NotificationItem` + `ScheduledNotification` (`planItemId`, `categoryKey`, `title`, `body`, `scheduledAt`, `isRead`, `isDelivered`, `deepLink`).

---

## 2. MariaDB 10.x / 11.x 최적화 정규화 DDL (CREATE TABLE 전체)

### 2.1 데이터베이스 생성 및 공통 설계 규약

- **DBMS**: MariaDB 10.11 LTS / 11.4 LTS (`InnoDB`, `utf8mb4`, `utf8mb4_unicode_ci` — 4바이트 이모지 완벽 지원)
- **PK 전략**:
  - 클라이언트 오프라인 생성·동기화 대상 핵심 엔티티(`users`, `categories`, `unified_schedules`, `group_rooms`, `trash_items`, 각 도메인 아이템): `VARCHAR(36)` UUID (또는 기존 ID 호환 문자열)
  - 마스터 프리셋·조인 테이블·로그/이력 테이블: `BIGINT UNSIGNED AUTO_INCREMENT` 또는 자연키 + `BIGINT UNSIGNED AUTO_INCREMENT`
- **필수 감사 및 Soft Delete 컬럼 (전 테이블 공통)**:
  - `created_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3)`
  - `updated_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3) ON UPDATE CURRENT_TIMESTAMP(3)`
  - `is_deleted TINYINT(1) NOT NULL DEFAULT 0`
  - `deleted_at DATETIME(3) NULL DEFAULT NULL`
- **30일 휴지통/재회 유예 정책**: `is_deleted = 1 AND deleted_at < NOW() - INTERVAL 30 DAY` 조건으로 Spring Batch / `@Scheduled` 일일 정각 배치에서 영구 파기(Hard Delete) 수행.

```sql
-- ============================================================================
-- 0. DATABASE INITIALIZATION (MariaDB 10.11+ / 11.x)
-- ============================================================================
CREATE DATABASE IF NOT EXISTS `haruchip`
  DEFAULT CHARACTER SET utf8mb4
  DEFAULT COLLATE utf8mb4_unicode_ci;

USE `haruchip`;

SET NAMES utf8mb4 COLLATE utf8mb4_unicode_ci;
SET time_zone = '+09:00';
```

---

### 2.2 핵심 5대 도메인 & 인증/설정/알림 DDL

```sql
-- ============================================================================
-- 1. USERS & AUTH & SETTINGS & LEGAL CONSENT
-- ============================================================================

CREATE TABLE `users` (
  `id`                   VARCHAR(36)  NOT NULL COMMENT '전역 사용자 고유 ID (UUID 또는 Firebase UID)',
  `email`                VARCHAR(255) NOT NULL DEFAULT '' COMMENT '이메일 주소',
  `provider`             VARCHAR(30)  NOT NULL DEFAULT 'local' COMMENT 'google | apple | kakao | local',
  `provider_subject_id`  VARCHAR(128) NULL     COMMENT 'OAuth 제공자 고유 sub 값',
  `nickname`             VARCHAR(30)  NOT NULL DEFAULT '하루칩 여행자' COMMENT '닉네임 (공백제외 2~10자)',
  `tag`                  CHAR(4)      NOT NULL COMMENT '4자리 영문대문자/숫자 난수 배틀태그 (예: 7F2K)',
  `full_handle`          VARCHAR(40)  GENERATED ALWAYS AS (CONCAT(`nickname`, '#', `tag`)) STORED COMMENT '전역 유니크 핸들 (예: 소영#7F2K)',
  `profile_image_url`    VARCHAR(1000) NULL    COMMENT '프로필 이미지 HTTPS URL',
  `avatar_icon`          VARCHAR(64)  NOT NULL DEFAULT 'simple_chick' COMMENT '화이트리스트 아바타 아이콘 키',
  `user_unique_code`     VARCHAR(32)  NULL     COMMENT '공유/백업용 유저 식별 코드 (예: HARU-8921-X9)',
  `marketing_agreed_at`  DATETIME(3)  NULL     COMMENT '마케팅 정보 수신 동의 시각',
  `last_login_at`        DATETIME(3)  NULL     COMMENT '마지막 로그인 시각',
  `created_at`           DATETIME(3)  NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  `updated_at`           DATETIME(3)  NOT NULL DEFAULT CURRENT_TIMESTAMP(3) ON UPDATE CURRENT_TIMESTAMP(3),
  `is_deleted`           TINYINT(1)   NOT NULL DEFAULT 0,
  `deleted_at`           DATETIME(3)  NULL     DEFAULT NULL,
  PRIMARY KEY (`id`),
  UNIQUE KEY `uk_users_full_handle` (`full_handle`),
  UNIQUE KEY `uk_users_provider_sub` (`provider`, `provider_subject_id`),
  UNIQUE KEY `uk_users_unique_code` (`user_unique_code`),
  KEY `idx_users_nickname` (`nickname`),
  KEY `idx_users_email` (`email`),
  KEY `idx_users_is_deleted` (`is_deleted`, `deleted_at`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci COMMENT='핵심 도메인 ①: 사용자 마스터 (AppUser)';

CREATE TABLE `user_legal_consents` (
  `id`                       BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
  `user_id`                  VARCHAR(36)     NOT NULL,
  `service_terms_agreed`     TINYINT(1)      NOT NULL DEFAULT 0 COMMENT '서비스 이용약관(필수)',
  `service_terms_version`    VARCHAR(20)     NOT NULL DEFAULT '1.0',
  `privacy_policy_agreed`    TINYINT(1)      NOT NULL DEFAULT 0 COMMENT '개인정보 수집이용(필수)',
  `privacy_policy_version`   VARCHAR(20)     NOT NULL DEFAULT '1.0',
  `required_terms_agreed_at` DATETIME(3)     NULL     COMMENT '필수 약관 최초 동의 일시',
  `marketing_agreed`         TINYINT(1)      NOT NULL DEFAULT 0 COMMENT '마케팅 수신 동의(선택)',
  `marketing_agreed_at`      DATETIME(3)     NULL     COMMENT '정보통신망법 제50조 법적 타임스탬프',
  `created_at`               DATETIME(3)     NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  `updated_at`               DATETIME(3)     NOT NULL DEFAULT CURRENT_TIMESTAMP(3) ON UPDATE CURRENT_TIMESTAMP(3),
  `is_deleted`               TINYINT(1)      NOT NULL DEFAULT 0,
  `deleted_at`               DATETIME(3)     NULL     DEFAULT NULL,
  PRIMARY KEY (`id`),
  UNIQUE KEY `uk_user_legal_consents_user` (`user_id`),
  CONSTRAINT `fk_user_legal_consents_user` FOREIGN KEY (`user_id`) REFERENCES `users` (`id`) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci COMMENT='법적 약관 및 마케팅 수신 동의 로그';

CREATE TABLE `user_settings` (
  `id`                            BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
  `user_id`                       VARCHAR(36)     NOT NULL,
  `dashboard_view_mode`           VARCHAR(20)     NOT NULL DEFAULT 'vertical' COMMENT 'vertical | box',
  `app_font_family`               VARCHAR(32)     NOT NULL DEFAULT 'system' COMMENT 'system|pretendard|nanumSquareRound|maruBuri|cookieRun|gmarketSans',
  `app_font_size`                 VARCHAR(20)     NOT NULL DEFAULT 'normal' COMMENT 'small|normal|large|extraLarge',
  `calendar_font_size`            VARCHAR(10)     NOT NULL DEFAULT 'md' COMMENT 'xs|sm|md|lg|xl',
  `calendar_font_weight`          VARCHAR(16)     NOT NULL DEFAULT 'regular' COMMENT 'thin|light|regular|bold',
  `calendar_show_time`            TINYINT(1)      NOT NULL DEFAULT 0,
  `calendar_compact_time_event`   TINYINT(1)      NOT NULL DEFAULT 0,
  `calendar_show_lunar`           TINYINT(1)      NOT NULL DEFAULT 0,
  `calendar_start_on_monday`      TINYINT(1)      NOT NULL DEFAULT 0,
  `calendar_scroll_direction`     VARCHAR(16)     NOT NULL DEFAULT 'horizontal' COMMENT 'horizontal|vertical',
  `calendar_theme_color_name`     VARCHAR(40)     NOT NULL DEFAULT '포테이토 칩',
  `calendar_has_seen_onboarding`  TINYINT(1)      NOT NULL DEFAULT 0,
  `google_calendar_enabled`       TINYINT(1)      NOT NULL DEFAULT 0,
  `google_target_calendar_id`     VARCHAR(128)    NOT NULL DEFAULT 'primary',
  `naver_calendar_enabled`        TINYINT(1)      NOT NULL DEFAULT 0,
  `naver_target_calendar_id`      VARCHAR(128)    NOT NULL DEFAULT 'default',
  `calendar_sync_interval`        VARCHAR(20)     NOT NULL DEFAULT 'hourly' COMMENT 'realtime|hourly|onAppLaunch|manual',
  `push_enabled`                  TINYINT(1)      NOT NULL DEFAULT 1,
  `daily_briefing_time`           CHAR(5)         NOT NULL DEFAULT '09:00' COMMENT 'HH:mm',
  `sound_enabled`                 TINYINT(1)      NOT NULL DEFAULT 1,
  `vibration_enabled`             TINYINT(1)      NOT NULL DEFAULT 1,
  `perm_notification`             TINYINT(1)      NOT NULL DEFAULT 0,
  `perm_photos`                   TINYINT(1)      NOT NULL DEFAULT 0,
  `perm_photos_limited`           TINYINT(1)      NOT NULL DEFAULT 0,
  `perm_camera`                   TINYINT(1)      NOT NULL DEFAULT 0,
  `perm_calendar`                 TINYINT(1)      NOT NULL DEFAULT 0,
  `perm_settlement`               TINYINT(1)      NOT NULL DEFAULT 0,
  `created_at`                    DATETIME(3)     NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  `updated_at`                    DATETIME(3)     NOT NULL DEFAULT CURRENT_TIMESTAMP(3) ON UPDATE CURRENT_TIMESTAMP(3),
  `is_deleted`                    TINYINT(1)      NOT NULL DEFAULT 0,
  `deleted_at`                    DATETIME(3)     NULL     DEFAULT NULL,
  PRIMARY KEY (`id`),
  UNIQUE KEY `uk_user_settings_user` (`user_id`),
  CONSTRAINT `fk_user_settings_user` FOREIGN KEY (`user_id`) REFERENCES `users` (`id`) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci COMMENT='유저 전역 앱·폰트·캘린더·알림·OS권한 환경설정';

CREATE TABLE `user_oauth_tokens` (
  `id`                       BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
  `user_id`                  VARCHAR(36)     NOT NULL,
  `provider`                 VARCHAR(30)     NOT NULL COMMENT 'google_calendar | naver_calendar | fcm_device',
  `access_token_encrypted`   TEXT            NOT NULL COMMENT 'AES-256-GCM 암호화 액세스 토큰',
  `refresh_token_encrypted`  TEXT            NULL     COMMENT 'AES-256-GCM 암호화 리프레시 토큰',
  `token_expires_at`         DATETIME(3)     NULL,
  `scope`                    VARCHAR(500)    NULL,
  `created_at`               DATETIME(3)     NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  `updated_at`               DATETIME(3)     NOT NULL DEFAULT CURRENT_TIMESTAMP(3) ON UPDATE CURRENT_TIMESTAMP(3),
  `is_deleted`               TINYINT(1)      NOT NULL DEFAULT 0,
  `deleted_at`               DATETIME(3)     NULL     DEFAULT NULL,
  PRIMARY KEY (`id`),
  UNIQUE KEY `uk_user_oauth_provider` (`user_id`, `provider`),
  CONSTRAINT `fk_user_oauth_user` FOREIGN KEY (`user_id`) REFERENCES `users` (`id`) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci COMMENT='외부 캘린더 OAuth2 암호화 토큰 저장소';

-- ============================================================================
-- 2. FRIEND RELATIONSHIPS & CATEGORY PARTNER LINKS
-- ============================================================================

CREATE TABLE `friend_relationships` (
  `id`              VARCHAR(36) NOT NULL,
  `user_id`         VARCHAR(36) NOT NULL COMMENT '관계 소유자(나)',
  `target_user_id`  VARCHAR(36) NOT NULL COMMENT '상대방 사용자',
  `status`          VARCHAR(20) NOT NULL COMMENT 'pending | incoming | accepted | blocked',
  `alias`           VARCHAR(40) NULL     COMMENT '내가 지정한 상대방 로컬 별명',
  `created_at`      DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  `updated_at`      DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3) ON UPDATE CURRENT_TIMESTAMP(3),
  `is_deleted`      TINYINT(1)  NOT NULL DEFAULT 0,
  `deleted_at`      DATETIME(3) NULL     DEFAULT NULL,
  PRIMARY KEY (`id`),
  UNIQUE KEY `uk_friend_pair` (`user_id`, `target_user_id`),
  KEY `idx_friend_user_status` (`user_id`, `status`, `is_deleted`),
  KEY `idx_friend_target` (`target_user_id`),
  CONSTRAINT `fk_friend_user` FOREIGN KEY (`user_id`) REFERENCES `users` (`id`) ON DELETE CASCADE,
  CONSTRAINT `fk_friend_target` FOREIGN KEY (`target_user_id`) REFERENCES `users` (`id`) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci COMMENT='핵심 도메인 ②: 친구 요청·수락·차단·별명 (FriendRelationship)';

CREATE TABLE `category_partner_links` (
  `id`              VARCHAR(36)  NOT NULL,
  `category_key`    VARCHAR(30)  NOT NULL COMMENT 'couple | military | wedding',
  `room_id`         VARCHAR(100) NOT NULL COMMENT '정렬된 두 UID 기반 공유 룸 ID',
  `user_a_id`       VARCHAR(36)  NOT NULL COMMENT '사전순 첫 번째 사용자 ID',
  `user_b_id`       VARCHAR(36)  NOT NULL COMMENT '사전순 두 번째 사용자 ID',
  `shared_metadata` JSON         NULL     COMMENT '양측 공동 편집 동기화 메타데이터',
  `connected_at`    DATETIME(3)  NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  `created_at`      DATETIME(3)  NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  `updated_at`      DATETIME(3)  NOT NULL DEFAULT CURRENT_TIMESTAMP(3) ON UPDATE CURRENT_TIMESTAMP(3),
  `is_deleted`      TINYINT(1)   NOT NULL DEFAULT 0,
  `deleted_at`      DATETIME(3)  NULL     DEFAULT NULL,
  PRIMARY KEY (`id`),
  UNIQUE KEY `uk_partner_room` (`room_id`),
  KEY `idx_partner_user_a` (`user_a_id`, `category_key`),
  KEY `idx_partner_user_b` (`user_b_id`, `category_key`),
  CONSTRAINT `fk_partner_user_a` FOREIGN KEY (`user_a_id`) REFERENCES `users` (`id`) ON DELETE CASCADE,
  CONSTRAINT `fk_partner_user_b` FOREIGN KEY (`user_b_id`) REFERENCES `users` (`id`) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci COMMENT='커플·군대·웨딩 1:1 실시간 파트너 동기화 링크';

-- ============================================================================
-- 3. CATEGORIES & CUSTOM TAGS
-- ============================================================================

CREATE TABLE `categories` (
  `id`                       VARCHAR(36)   NOT NULL COMMENT '카테고리 인스턴스 UUID (동일 category_key 다중 허용)',
  `user_id`                  VARCHAR(36)   NOT NULL,
  `category_key`             VARCHAR(32)   NOT NULL COMMENT 'couple|fandom|baby|military|exam|wedding|birthday|pet|plan|goal|routine|hobby|travel|custom',
  `name`                     VARCHAR(60)   NOT NULL,
  `icon`                     VARCHAR(128)  NOT NULL DEFAULT 'simple_default_chip' COMMENT '화이트리스트 아이콘 키 / 이모지 / 이미지 URL',
  `sort_order`               INT           NOT NULL DEFAULT 0 COMMENT '대시보드 드래그앤드롭 순서',
  `is_initialized`           TINYINT(1)    NOT NULL DEFAULT 0,
  `show_visual_card`         TINYINT(1)    NOT NULL DEFAULT 1,
  `fill_calendar_label_bg`   TINYINT(1)    NOT NULL DEFAULT 0 COMMENT '캘린더 라벨 배경 채우기 옵션',
  `bg_type`                  VARCHAR(20)   NOT NULL DEFAULT 'singleColor' COMMENT 'singleColor | gradient | image',
  `bg_color_values_json`     JSON          NOT NULL COMMENT 'Hex 컬러 배열 (예: ["#FFF0F5"])',
  `bg_image_url`             VARCHAR(1000) NULL,
  `bg_decorations_json`      JSON          NULL     COMMENT 'List<StickerConfig> JSON',
  `typo_font_family`         VARCHAR(40)   NOT NULL DEFAULT 'Pretendard',
  `typo_text_color`          VARCHAR(16)   NOT NULL DEFAULT '#111111',
  `typo_font_size`           DECIMAL(5,2)  NOT NULL DEFAULT 14.00,
  `typo_opacity`             DECIMAL(4,2)  NOT NULL DEFAULT 1.00,
  `typo_position`            VARCHAR(20)   NOT NULL DEFAULT 'center' COMMENT 'center|topLeft|bottomLeft|topRight|bottomRight',
  `skin_theme_id`            VARCHAR(50)   NULL     COMMENT '선택된 프리셋 스킨 ID 또는 custom_skin',
  `skin_theme_json`          JSON          NULL     COMMENT 'CategorySkinTheme 커스텀 오버라이드 JSON',
  `is_dashboard_hidden`      TINYINT(1)    NOT NULL DEFAULT 0 COMMENT '대시보드 숨김 카드 보관함 여부',
  `hidden_at`                DATETIME(3)   NULL,
  `created_at`               DATETIME(3)   NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  `updated_at`               DATETIME(3)   NOT NULL DEFAULT CURRENT_TIMESTAMP(3) ON UPDATE CURRENT_TIMESTAMP(3),
  `is_deleted`               TINYINT(1)    NOT NULL DEFAULT 0,
  `deleted_at`               DATETIME(3)   NULL     DEFAULT NULL,
  PRIMARY KEY (`id`),
  KEY `idx_categories_user_order` (`user_id`, `is_deleted`, `is_dashboard_hidden`, `sort_order`),
  KEY `idx_categories_user_key` (`user_id`, `category_key`, `is_deleted`),
  CONSTRAINT `fk_categories_user` FOREIGN KEY (`user_id`) REFERENCES `users` (`id`) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci COMMENT='사용자 카테고리 인스턴스 (CategoryModel)';

CREATE TABLE `category_custom_tags` (
  `id`            BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
  `user_id`       VARCHAR(36)     NOT NULL,
  `category_key`  VARCHAR(32)     NOT NULL,
  `tag_name`      VARCHAR(50)     NOT NULL,
  `created_at`    DATETIME(3)     NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  `updated_at`    DATETIME(3)     NOT NULL DEFAULT CURRENT_TIMESTAMP(3) ON UPDATE CURRENT_TIMESTAMP(3),
  `is_deleted`    TINYINT(1)      NOT NULL DEFAULT 0,
  `deleted_at`    DATETIME(3)     NULL     DEFAULT NULL,
  PRIMARY KEY (`id`),
  UNIQUE KEY `uk_custom_tags_user_cat_tag` (`user_id`, `category_key`, `tag_name`),
  CONSTRAINT `fk_custom_tags_user` FOREIGN KEY (`user_id`) REFERENCES `users` (`id`) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci COMMENT='카테고리별 사용자 정의 커스텀 태그';

-- ============================================================================
-- 4. UNIFIED SCHEDULES (핵심 도메인 ④: UnifiedScheduleItem + PlanItem 통합)
-- ============================================================================

CREATE TABLE `unified_schedules` (
  `id`                       VARCHAR(36)   NOT NULL,
  `user_id`                  VARCHAR(36)   NOT NULL COMMENT '작성자/소유자 ID',
  `category_id`              VARCHAR(36)   NULL     COMMENT '소속 카테고리 인스턴스 FK (공통 일정은 NULL)',
  `category_key`             VARCHAR(32)   NOT NULL DEFAULT 'plan',
  `group_id`                 VARCHAR(36)   NULL     COMMENT '모임 공유 일정인 경우 group_rooms.id FK',
  `title`                    VARCHAR(200)  NOT NULL,
  `start_date`               DATETIME(3)   NOT NULL COMMENT '시작 일시 (KST 저장 또는 UTC 기준 통일)',
  `end_date`                 DATETIME(3)   NOT NULL COMMENT '종료 일시',
  `is_all_day`               TINYINT(1)    NOT NULL DEFAULT 0,
  `label_color_hex`          VARCHAR(16)   NOT NULL DEFAULT '#FFE699',
  `fill_label_background`    TINYINT(1)    NOT NULL DEFAULT 0,
  `dday_type`                VARCHAR(20)   NOT NULL DEFAULT 'none' COMMENT 'countdown | countup | anniversary | none',
  `is_common_group_event`    TINYINT(1)    NOT NULL DEFAULT 0 COMMENT '2인 이상 공통 참여 모임 일정 여부',
  `source`                   VARCHAR(20)   NOT NULL DEFAULT 'personal' COMMENT 'personal | google | naver',
  `is_public`                TINYINT(1)    NOT NULL DEFAULT 0 COMMENT '친구 공개 여부 (기본 비공개)',
  `kanban_status`            VARCHAR(20)   NOT NULL DEFAULT 'todo' COMMENT 'todo | inProgress | done',
  `priority`                 VARCHAR(16)   NOT NULL DEFAULT 'medium' COMMENT 'low | medium | high',
  `reminder`                 VARCHAR(24)   NOT NULL DEFAULT 'none' COMMENT 'none|onTime|before10m|before30m|before1h|before1d9am|before3d|before1w',
  `sync_google`              TINYINT(1)    NOT NULL DEFAULT 0,
  `sync_naver`               TINYINT(1)    NOT NULL DEFAULT 0,
  `sync_haruchip`            TINYINT(1)    NOT NULL DEFAULT 1,
  `external_google_event_id` VARCHAR(255)  NULL     COMMENT '구글 캘린더 푸시 후 반환된 eventId',
  `external_naver_event_id`  VARCHAR(255)  NULL     COMMENT '네이버 캘린더 푸시 후 반환된 eventId',
  `location`                 VARCHAR(255)  NULL,
  `memo`                     TEXT          NULL,
  `photo_url`                VARCHAR(1000) NULL,
  `is_predicted`             TINYINT(1)    NOT NULL DEFAULT 0 COMMENT '자동 예측 마일스톤 여부',
  `participant_uids_json`    JSON          NULL     COMMENT '모임 공유 일정 참여 멤버 UID 배열',
  `exam_timeline_json`       JSON          NULL     COMMENT '레거시 ExamTimelineEntry 배열 호환',
  `source_entity_type`       VARCHAR(32)   NULL     COMMENT '원본 미러 출처 (wedding|military|exam|goal|appointment|birthday|travel|hobby)',
  `source_entity_id`         VARCHAR(36)   NULL     COMMENT '원본 미러 엔티티 ID',
  `created_at`               DATETIME(3)   NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  `updated_at`               DATETIME(3)   NOT NULL DEFAULT CURRENT_TIMESTAMP(3) ON UPDATE CURRENT_TIMESTAMP(3),
  `is_deleted`               TINYINT(1)    NOT NULL DEFAULT 0,
  `deleted_at`               DATETIME(3)   NULL     DEFAULT NULL,
  PRIMARY KEY (`id`),
  KEY `idx_schedules_user_range` (`user_id`, `is_deleted`, `start_date`, `end_date`),
  KEY `idx_schedules_category` (`category_id`, `is_deleted`),
  KEY `idx_schedules_group` (`group_id`, `is_deleted`, `start_date`),
  KEY `idx_schedules_source_entity` (`source_entity_type`, `source_entity_id`),
  CONSTRAINT `fk_schedules_user` FOREIGN KEY (`user_id`) REFERENCES `users` (`id`) ON DELETE CASCADE,
  CONSTRAINT `fk_schedules_category` FOREIGN KEY (`category_id`) REFERENCES `categories` (`id`) ON DELETE SET NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci COMMENT='핵심 도메인 ④: 통합 캘린더·D-Day·플랜 일정 (UnifiedScheduleItem)';

CREATE TABLE `schedule_repeat_rules` (
  `id`                  BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
  `schedule_id`         VARCHAR(36)     NOT NULL,
  `repeat_type`         VARCHAR(16)     NOT NULL DEFAULT 'none' COMMENT 'none | daily | weekly | monthly | yearly',
  `weekdays_json`       JSON            NULL     COMMENT 'weekly용 요일 번호 배열 [1..7]',
  `days_of_month_json`  JSON            NULL     COMMENT 'monthly용 일자 배열 [1..31]',
  `days_of_year_json`   JSON            NULL     COMMENT 'yearly용 "MM-DD" 배열',
  `repeat_end_date`     DATE            NULL     COMMENT '반복 종료일 (NULL이면 무기한)',
  `created_at`          DATETIME(3)     NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  `updated_at`          DATETIME(3)     NOT NULL DEFAULT CURRENT_TIMESTAMP(3) ON UPDATE CURRENT_TIMESTAMP(3),
  `is_deleted`          TINYINT(1)      NOT NULL DEFAULT 0,
  `deleted_at`          DATETIME(3)     NULL     DEFAULT NULL,
  PRIMARY KEY (`id`),
  UNIQUE KEY `uk_repeat_schedule` (`schedule_id`),
  CONSTRAINT `fk_repeat_schedule` FOREIGN KEY (`schedule_id`) REFERENCES `unified_schedules` (`id`) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci COMMENT='일정 반복 규칙 (RepeatConfig)';

-- ============================================================================
-- 5. TRASH BIN & NOTIFICATIONS (핵심 도메인 ⑤: TrashItem + Notification)
-- ============================================================================

CREATE TABLE `trash_items` (
  `id`                  VARCHAR(64)  NOT NULL,
  `user_id`             VARCHAR(36)  NOT NULL,
  `entity_type`         VARCHAR(24)  NOT NULL COMMENT 'plan|goal|appointment|routine|diary|settlement|notice|vote|event|room|category|exam|birthday',
  `original_entity_id`  VARCHAR(64)  NULL     COMMENT '복구 대상 원본 PK',
  `original_title`      VARCHAR(200) NOT NULL,
  `category_key`        VARCHAR(32)  NULL,
  `room_id`             VARCHAR(36)  NULL,
  `author_name`         VARCHAR(60)  NULL,
  `original_data_json`  JSON         NOT NULL COMMENT '복구용 원본 JSON 스냅샷 및 미러 planItems',
  `expires_at`          DATETIME(3)  NOT NULL COMMENT 'deleted_at + 30일 영구 파기 예정 시각',
  `created_at`          DATETIME(3)  NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  `updated_at`          DATETIME(3)  NOT NULL DEFAULT CURRENT_TIMESTAMP(3) ON UPDATE CURRENT_TIMESTAMP(3),
  `is_deleted`          TINYINT(1)   NOT NULL DEFAULT 0 COMMENT '휴지통에서 영구 삭제 또는 복구 완료 시 1',
  `deleted_at`          DATETIME(3)  NOT NULL DEFAULT CURRENT_TIMESTAMP(3) COMMENT '최초 휴지통 이동 시각',
  PRIMARY KEY (`id`),
  KEY `idx_trash_user_active` (`user_id`, `is_deleted`, `deleted_at`),
  KEY `idx_trash_expires` (`expires_at`, `is_deleted`),
  CONSTRAINT `fk_trash_user` FOREIGN KEY (`user_id`) REFERENCES `users` (`id`) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci COMMENT='핵심 도메인 ⑤: 30일 복구 보존 휴지통 (TrashItem)';

CREATE TABLE `notifications` (
  `id`            VARCHAR(64)  NOT NULL,
  `user_id`       VARCHAR(36)  NOT NULL,
  `schedule_id`   VARCHAR(36)  NULL     COMMENT '연결된 일정 ID (선택)',
  `category_key`  VARCHAR(32)  NULL,
  `title`         VARCHAR(200) NOT NULL,
  `body`          VARCHAR(500) NOT NULL,
  `deep_link`     VARCHAR(255) NULL,
  `scheduled_at`  DATETIME(3)  NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  `is_delivered`  TINYINT(1)   NOT NULL DEFAULT 0,
  `is_read`       TINYINT(1)   NOT NULL DEFAULT 0,
  `read_at`       DATETIME(3)  NULL,
  `created_at`    DATETIME(3)  NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  `updated_at`    DATETIME(3)  NOT NULL DEFAULT CURRENT_TIMESTAMP(3) ON UPDATE CURRENT_TIMESTAMP(3),
  `is_deleted`    TINYINT(1)   NOT NULL DEFAULT 0,
  `deleted_at`    DATETIME(3)  NULL     DEFAULT NULL,
  PRIMARY KEY (`id`),
  KEY `idx_notifications_user_unread` (`user_id`, `is_read`, `is_deleted`, `scheduled_at`),
  CONSTRAINT `fk_notifications_user` FOREIGN KEY (`user_id`) REFERENCES `users` (`id`) ON DELETE CASCADE,
  CONSTRAINT `fk_notifications_schedule` FOREIGN KEY (`schedule_id`) REFERENCES `unified_schedules` (`id`) ON DELETE SET NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci COMMENT='알림 센터 및 예약 푸시 알림 (NotificationItem + ScheduledNotification)';
```

---

### 2.3 모임 협업(일정 조율 · 공지 · 투표 · 정산) DDL

```sql
-- ============================================================================
-- 6. GROUP ROOMS, MEMBERS, INVITES, AVAILABILITY, NOTICES, VOTES, SETTLEMENTS
-- ============================================================================

CREATE TABLE `group_rooms` (
  `id`                       VARCHAR(36)   NOT NULL COMMENT 'CSPRNG SHA-256 기반 grp_xxx 또는 UUID',
  `title`                    VARCHAR(100)  NOT NULL COMMENT '모임 방 이름',
  `description`              VARCHAR(500)  NULL,
  `category_tag`             VARCHAR(30)   NOT NULL DEFAULT '모임' COMMENT '동창/동문|스터디|프로젝트|운동|취미|가족|여행|친목 등',
  `icon`                     VARCHAR(128)  NOT NULL DEFAULT 'simple_beer',
  `image_url`                VARCHAR(1000) NULL,
  `group_common_color_hex`   VARCHAR(16)   NOT NULL DEFAULT '#FFE699' COMMENT '2인 이상 공통 일정 대표 컬러',
  `creator_id`               VARCHAR(36)   NOT NULL COMMENT '최초 생성자(방장) user_id',
  `active_invite_code`       VARCHAR(20)   NULL     COMMENT '현재 활성 초대코드 (예: HC-8829AF)',
  `confirmed_date`           DATE          NULL     COMMENT '일정 조율 확정일 (YYYY-MM-DD)',
  `foundation_date`          DATE          NULL     COMMENT '모임 결성일 (GroupCategoryItem 통합)',
  `regular_schedule_info`    VARCHAR(100)  NULL     COMMENT '정기 모임 안내 문구',
  `settlement_confirmed_at`  DATETIME(3)   NULL     COMMENT '마지막 정산 확정 시각',
  `created_at`               DATETIME(3)   NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  `updated_at`               DATETIME(3)   NOT NULL DEFAULT CURRENT_TIMESTAMP(3) ON UPDATE CURRENT_TIMESTAMP(3),
  `is_deleted`               TINYINT(1)    NOT NULL DEFAULT 0,
  `deleted_at`               DATETIME(3)   NULL     DEFAULT NULL,
  PRIMARY KEY (`id`),
  KEY `idx_group_rooms_creator` (`creator_id`, `is_deleted`),
  CONSTRAINT `fk_group_rooms_creator` FOREIGN KEY (`creator_id`) REFERENCES `users` (`id`) ON DELETE RESTRICT
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci COMMENT='핵심 도메인 ③: 모임 방 (GroupRoom + ScheduleRoom + GroupCategoryItem 통합)';

-- unified_schedules.group_id 외래키 연결
ALTER TABLE `unified_schedules`
  ADD CONSTRAINT `fk_schedules_group` FOREIGN KEY (`group_id`) REFERENCES `group_rooms` (`id`) ON DELETE SET NULL;

CREATE TABLE `schedule_room_links` (
  `id`           BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
  `schedule_id`  VARCHAR(36)     NOT NULL,
  `room_id`      VARCHAR(36)     NOT NULL,
  `created_at`   DATETIME(3)     NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  `updated_at`   DATETIME(3)     NOT NULL DEFAULT CURRENT_TIMESTAMP(3) ON UPDATE CURRENT_TIMESTAMP(3),
  `is_deleted`   TINYINT(1)      NOT NULL DEFAULT 0,
  `deleted_at`   DATETIME(3)     NULL     DEFAULT NULL,
  PRIMARY KEY (`id`),
  UNIQUE KEY `uk_sched_room_link` (`schedule_id`, `room_id`),
  CONSTRAINT `fk_sched_room_schedule` FOREIGN KEY (`schedule_id`) REFERENCES `unified_schedules` (`id`) ON DELETE CASCADE,
  CONSTRAINT `fk_sched_room_group` FOREIGN KEY (`room_id`) REFERENCES `group_rooms` (`id`) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci COMMENT='개인 일정 <-> 다중 모임방 연동 매핑 (PlanItem.roomLinks)';

CREATE TABLE `group_members` (
  `id`                       BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
  `room_id`                  VARCHAR(36)     NOT NULL,
  `user_id`                  VARCHAR(36)     NOT NULL,
  `nickname`                 VARCHAR(40)     NOT NULL COMMENT '모임 내 표시 닉네임',
  `profile_image_url`        VARCHAR(1000)   NULL,
  `icon`                     VARCHAR(64)     NOT NULL DEFAULT 'simple_chick',
  `member_color_hex`         VARCHAR(16)     NOT NULL DEFAULT '#DFE7FD' COMMENT '1인 1색 고유 칩 컬러',
  `role`                     VARCHAR(16)     NOT NULL DEFAULT 'MEMBER' COMMENT 'HOST | SUB_HOST | MEMBER',
  `uses_custom_profile`      TINYINT(1)      NOT NULL DEFAULT 0,
  `joined_with_code`         VARCHAR(20)     NULL,
  `payout_bank_name`         VARCHAR(40)     NULL     COMMENT '정산 수령 은행명',
  `payout_account_encrypted` VARCHAR(512)    NULL     COMMENT 'AES-256-GCM 암호화 계좌번호',
  `payout_toss_id`           VARCHAR(100)    NULL     COMMENT '토스아이디 송금 링크용',
  `payout_kakaopay_code`     VARCHAR(255)    NULL     COMMENT '카카오페이 송금코드 URL',
  `created_at`               DATETIME(3)     NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  `updated_at`               DATETIME(3)     NOT NULL DEFAULT CURRENT_TIMESTAMP(3) ON UPDATE CURRENT_TIMESTAMP(3),
  `is_deleted`               TINYINT(1)      NOT NULL DEFAULT 0,
  `deleted_at`               DATETIME(3)     NULL     DEFAULT NULL,
  PRIMARY KEY (`id`),
  UNIQUE KEY `uk_group_member` (`room_id`, `user_id`),
  KEY `idx_group_members_user` (`user_id`, `is_deleted`),
  CONSTRAINT `fk_group_members_room` FOREIGN KEY (`room_id`) REFERENCES `group_rooms` (`id`) ON DELETE CASCADE,
  CONSTRAINT `fk_group_members_user` FOREIGN KEY (`user_id`) REFERENCES `users` (`id`) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci COMMENT='핵심 도메인 ③: 모임 멤버 및 권한·1인1색·송금정보 (GroupMember)';

CREATE TABLE `group_invite_codes` (
  `code`        VARCHAR(20) NOT NULL COMMENT '다회용 7일 만료 초대코드 (예: HC-8829AF)',
  `room_id`     VARCHAR(36) NOT NULL,
  `created_by`  VARCHAR(36) NOT NULL,
  `expires_at`  DATETIME(3) NOT NULL COMMENT '발급 후 +7일',
  `created_at`  DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  `updated_at`  DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3) ON UPDATE CURRENT_TIMESTAMP(3),
  `is_deleted`  TINYINT(1)  NOT NULL DEFAULT 0,
  `deleted_at`  DATETIME(3) NULL     DEFAULT NULL,
  PRIMARY KEY (`code`),
  KEY `idx_invite_codes_room` (`room_id`, `expires_at`),
  CONSTRAINT `fk_invite_codes_room` FOREIGN KEY (`room_id`) REFERENCES `group_rooms` (`id`) ON DELETE CASCADE,
  CONSTRAINT `fk_invite_codes_creator` FOREIGN KEY (`created_by`) REFERENCES `users` (`id`) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci COMMENT='모임 다회용 7일 만료 초대코드';

CREATE TABLE `group_invitations` (
  `id`              VARCHAR(36) NOT NULL,
  `room_id`         VARCHAR(36) NOT NULL,
  `inviter_user_id` VARCHAR(36) NOT NULL,
  `invitee_user_id` VARCHAR(36) NOT NULL,
  `status`          VARCHAR(16) NOT NULL DEFAULT 'PENDING' COMMENT 'PENDING | ACCEPTED | REJECTED',
  `created_at`      DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  `updated_at`      DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3) ON UPDATE CURRENT_TIMESTAMP(3),
  `is_deleted`      TINYINT(1)  NOT NULL DEFAULT 0,
  `deleted_at`      DATETIME(3) NULL     DEFAULT NULL,
  PRIMARY KEY (`id`),
  KEY `idx_group_invitations_invitee` (`invitee_user_id`, `status`, `is_deleted`),
  CONSTRAINT `fk_group_inv_room` FOREIGN KEY (`room_id`) REFERENCES `group_rooms` (`id`) ON DELETE CASCADE,
  CONSTRAINT `fk_group_inv_inviter` FOREIGN KEY (`inviter_user_id`) REFERENCES `users` (`id`) ON DELETE CASCADE,
  CONSTRAINT `fk_group_inv_invitee` FOREIGN KEY (`invitee_user_id`) REFERENCES `users` (`id`) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci COMMENT='친구 기반 원터치 모임 초대 (RoomInvitation)';

CREATE TABLE `group_availabilities` (
  `id`              BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
  `room_id`         VARCHAR(36)     NOT NULL,
  `user_id`         VARCHAR(36)     NOT NULL,
  `available_date`  DATE            NOT NULL COMMENT 'YYYY-MM-DD',
  `time_slots_json` JSON            NOT NULL COMMENT '[{"start":"19:00","end":"22:00"}], 빈배열 [] = 하루종일',
  `created_at`      DATETIME(3)     NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  `updated_at`      DATETIME(3)     NOT NULL DEFAULT CURRENT_TIMESTAMP(3) ON UPDATE CURRENT_TIMESTAMP(3),
  `is_deleted`      TINYINT(1)      NOT NULL DEFAULT 0,
  `deleted_at`      DATETIME(3)     NULL     DEFAULT NULL,
  PRIMARY KEY (`id`),
  UNIQUE KEY `uk_group_avail` (`room_id`, `user_id`, `available_date`),
  KEY `idx_group_avail_room_date` (`room_id`, `available_date`, `is_deleted`),
  CONSTRAINT `fk_group_avail_room` FOREIGN KEY (`room_id`) REFERENCES `group_rooms` (`id`) ON DELETE CASCADE,
  CONSTRAINT `fk_group_avail_user` FOREIGN KEY (`user_id`) REFERENCES `users` (`id`) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci COMMENT='모임 일정 조율 멤버별 가능 날짜 및 시간대';

CREATE TABLE `group_notices` (
  `id`                         VARCHAR(36) NOT NULL,
  `room_id`                    VARCHAR(36) NOT NULL,
  `author_user_id`             VARCHAR(36) NULL,
  `author_name`                VARCHAR(40) NOT NULL,
  `author_icon`                VARCHAR(64) NOT NULL DEFAULT '📢',
  `content`                    TEXT        NOT NULL,
  `is_pinned`                  TINYINT(1)  NOT NULL DEFAULT 0,
  `confirmed_member_uids_json` JSON        NOT NULL COMMENT '읽음 확인 멤버 UID 배열',
  `created_at`                 DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  `updated_at`                 DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3) ON UPDATE CURRENT_TIMESTAMP(3),
  `is_deleted`                 TINYINT(1)  NOT NULL DEFAULT 0,
  `deleted_at`                 DATETIME(3) NULL     DEFAULT NULL,
  PRIMARY KEY (`id`),
  KEY `idx_group_notices_room` (`room_id`, `is_deleted`, `is_pinned`, `created_at`),
  CONSTRAINT `fk_group_notices_room` FOREIGN KEY (`room_id`) REFERENCES `group_rooms` (`id`) ON DELETE CASCADE,
  CONSTRAINT `fk_group_notices_author` FOREIGN KEY (`author_user_id`) REFERENCES `users` (`id`) ON DELETE SET NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci COMMENT='모임 공지사항 (RoomNotice)';

CREATE TABLE `group_notice_comments` (
  `id`              VARCHAR(36) NOT NULL,
  `room_id`         VARCHAR(36) NOT NULL,
  `notice_id`       VARCHAR(36) NULL     COMMENT 'NULL이면 모임 확정 일정 댓글(meetingComments)',
  `author_user_id`  VARCHAR(36) NULL,
  `author_name`     VARCHAR(40) NOT NULL,
  `author_icon`     VARCHAR(64) NOT NULL DEFAULT '👤',
  `content`         TEXT        NOT NULL,
  `created_at`      DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  `updated_at`      DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3) ON UPDATE CURRENT_TIMESTAMP(3),
  `is_deleted`      TINYINT(1)  NOT NULL DEFAULT 0,
  `deleted_at`      DATETIME(3) NULL     DEFAULT NULL,
  PRIMARY KEY (`id`),
  KEY `idx_notice_comments_notice` (`notice_id`, `is_deleted`, `created_at`),
  KEY `idx_notice_comments_room` (`room_id`, `notice_id`, `is_deleted`),
  CONSTRAINT `fk_notice_comments_room` FOREIGN KEY (`room_id`) REFERENCES `group_rooms` (`id`) ON DELETE CASCADE,
  CONSTRAINT `fk_notice_comments_notice` FOREIGN KEY (`notice_id`) REFERENCES `group_notices` (`id`) ON DELETE CASCADE,
  CONSTRAINT `fk_notice_comments_author` FOREIGN KEY (`author_user_id`) REFERENCES `users` (`id`) ON DELETE SET NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci COMMENT='공지 댓글 및 확정 모임 댓글 (NoticeComment)';

CREATE TABLE `group_votes` (
  `id`              VARCHAR(36)  NOT NULL,
  `room_id`         VARCHAR(36)  NOT NULL,
  `author_user_id`  VARCHAR(36)  NULL,
  `title`           VARCHAR(200) NOT NULL,
  `description`     VARCHAR(500) NULL,
  `allow_multiple`  TINYINT(1)   NOT NULL DEFAULT 0,
  `is_anonymous`    TINYINT(1)   NOT NULL DEFAULT 0,
  `deadline`        DATETIME(3)  NULL,
  `is_closed`       TINYINT(1)   NOT NULL DEFAULT 0,
  `created_at`      DATETIME(3)  NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  `updated_at`      DATETIME(3)  NOT NULL DEFAULT CURRENT_TIMESTAMP(3) ON UPDATE CURRENT_TIMESTAMP(3),
  `is_deleted`      TINYINT(1)   NOT NULL DEFAULT 0,
  `deleted_at`      DATETIME(3)  NULL     DEFAULT NULL,
  PRIMARY KEY (`id`),
  KEY `idx_group_votes_room` (`room_id`, `is_deleted`, `created_at`),
  CONSTRAINT `fk_group_votes_room` FOREIGN KEY (`room_id`) REFERENCES `group_rooms` (`id`) ON DELETE CASCADE,
  CONSTRAINT `fk_group_votes_author` FOREIGN KEY (`author_user_id`) REFERENCES `users` (`id`) ON DELETE SET NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci COMMENT='모임 투표 (RoomVote)';

CREATE TABLE `group_vote_options` (
  `id`           VARCHAR(36)  NOT NULL,
  `vote_id`      VARCHAR(36)  NOT NULL,
  `option_text`  VARCHAR(200) NOT NULL,
  `sort_order`   INT          NOT NULL DEFAULT 0,
  `created_at`   DATETIME(3)  NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  `updated_at`   DATETIME(3)  NOT NULL DEFAULT CURRENT_TIMESTAMP(3) ON UPDATE CURRENT_TIMESTAMP(3),
  `is_deleted`   TINYINT(1)   NOT NULL DEFAULT 0,
  `deleted_at`   DATETIME(3)  NULL     DEFAULT NULL,
  PRIMARY KEY (`id`),
  KEY `idx_vote_options_vote` (`vote_id`, `sort_order`),
  CONSTRAINT `fk_vote_options_vote` FOREIGN KEY (`vote_id`) REFERENCES `group_votes` (`id`) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci COMMENT='모임 투표 선택지 (VoteOption)';

CREATE TABLE `group_vote_ballots` (
  `id`             BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
  `vote_id`        VARCHAR(36)     NOT NULL,
  `option_id`      VARCHAR(36)     NOT NULL,
  `voter_user_id`  VARCHAR(36)     NOT NULL,
  `created_at`     DATETIME(3)     NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  `updated_at`     DATETIME(3)     NOT NULL DEFAULT CURRENT_TIMESTAMP(3) ON UPDATE CURRENT_TIMESTAMP(3),
  `is_deleted`     TINYINT(1)      NOT NULL DEFAULT 0,
  `deleted_at`     DATETIME(3)     NULL     DEFAULT NULL,
  PRIMARY KEY (`id`),
  UNIQUE KEY `uk_vote_ballot` (`option_id`, `voter_user_id`),
  KEY `idx_vote_ballot_vote` (`vote_id`, `voter_user_id`),
  CONSTRAINT `fk_vote_ballot_vote` FOREIGN KEY (`vote_id`) REFERENCES `group_votes` (`id`) ON DELETE CASCADE,
  CONSTRAINT `fk_vote_ballot_option` FOREIGN KEY (`option_id`) REFERENCES `group_vote_options` (`id`) ON DELETE CASCADE,
  CONSTRAINT `fk_vote_ballot_user` FOREIGN KEY (`voter_user_id`) REFERENCES `users` (`id`) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci COMMENT='모임 투표 참여 기록';

CREATE TABLE `group_settlement_records` (
  `id`                  VARCHAR(36)  NOT NULL,
  `room_id`             VARCHAR(36)  NOT NULL,
  `title`               VARCHAR(200) NOT NULL DEFAULT '모임 정산 영수증',
  `settlement_date`     DATETIME(3)  NOT NULL,
  `total_amount`        BIGINT       NOT NULL DEFAULT 0,
  `payer_user_id`       VARCHAR(36)  NULL,
  `attendee_uids_json`  JSON         NOT NULL COMMENT '정산 참여 멤버 UID 목록',
  `status`              VARCHAR(20)  NOT NULL DEFAULT 'DRAFT' COMMENT 'DRAFT | CONFIRMED (송금 진행 시점 확정)',
  `confirmed_at`        DATETIME(3)  NULL,
  `created_at`          DATETIME(3)  NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  `updated_at`          DATETIME(3)  NOT NULL DEFAULT CURRENT_TIMESTAMP(3) ON UPDATE CURRENT_TIMESTAMP(3),
  `is_deleted`          TINYINT(1)   NOT NULL DEFAULT 0,
  `deleted_at`          DATETIME(3)  NULL     DEFAULT NULL,
  PRIMARY KEY (`id`),
  KEY `idx_settlement_rec_room` (`room_id`, `is_deleted`, `settlement_date`),
  CONSTRAINT `fk_settlement_rec_room` FOREIGN KEY (`room_id`) REFERENCES `group_rooms` (`id`) ON DELETE CASCADE,
  CONSTRAINT `fk_settlement_rec_payer` FOREIGN KEY (`payer_user_id`) REFERENCES `users` (`id`) ON DELETE SET NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci COMMENT='모임 정산 영수증 아카이브 (SettlementRecord)';

CREATE TABLE `group_settlement_rounds` (
  `id`                    VARCHAR(36)  NOT NULL,
  `settlement_record_id`  VARCHAR(36)  NOT NULL,
  `round_number`          INT          NOT NULL DEFAULT 1,
  `title`                 VARCHAR(200) NOT NULL,
  `total_amount`          BIGINT       NOT NULL DEFAULT 0,
  `payer_user_id`         VARCHAR(36)  NULL,
  `attendee_uids_json`    JSON         NOT NULL,
  `created_at`            DATETIME(3)  NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  `updated_at`            DATETIME(3)  NOT NULL DEFAULT CURRENT_TIMESTAMP(3) ON UPDATE CURRENT_TIMESTAMP(3),
  `is_deleted`            TINYINT(1)   NOT NULL DEFAULT 0,
  `deleted_at`            DATETIME(3)  NULL     DEFAULT NULL,
  PRIMARY KEY (`id`),
  KEY `idx_settlement_rounds_rec` (`settlement_record_id`, `round_number`),
  CONSTRAINT `fk_settlement_rounds_rec` FOREIGN KEY (`settlement_record_id`) REFERENCES `group_settlement_records` (`id`) ON DELETE CASCADE,
  CONSTRAINT `fk_settlement_rounds_payer` FOREIGN KEY (`payer_user_id`) REFERENCES `users` (`id`) ON DELETE SET NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci COMMENT='차수별(1차/2차/N차) 정산 내역 (SettlementRound)';

CREATE TABLE `group_settlement_exceptions` (
  `id`                       VARCHAR(36)  NOT NULL,
  `settlement_round_id`      VARCHAR(36)  NOT NULL,
  `title`                    VARCHAR(120) NOT NULL COMMENT '예: 술값 (음주자만)',
  `amount`                   BIGINT       NOT NULL DEFAULT 0,
  `exempt_member_uids_json`  JSON         NOT NULL COMMENT '공제 대상(비참여) 멤버 UID 배열',
  `created_at`               DATETIME(3)  NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  `updated_at`               DATETIME(3)  NOT NULL DEFAULT CURRENT_TIMESTAMP(3) ON UPDATE CURRENT_TIMESTAMP(3),
  `is_deleted`               TINYINT(1)   NOT NULL DEFAULT 0,
  `deleted_at`               DATETIME(3)  NULL     DEFAULT NULL,
  PRIMARY KEY (`id`),
  KEY `idx_settlement_exc_round` (`settlement_round_id`),
  CONSTRAINT `fk_settlement_exc_round` FOREIGN KEY (`settlement_round_id`) REFERENCES `group_settlement_rounds` (`id`) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci COMMENT='정산 차수 내 예외 공제 항목 (SettlementException)';

CREATE TABLE `group_settlement_transfers` (
  `id`                    BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
  `settlement_record_id`  VARCHAR(36)     NOT NULL,
  `from_user_id`          VARCHAR(36)     NOT NULL COMMENT '보내는 사람',
  `to_user_id`            VARCHAR(36)     NOT NULL COMMENT '받는 사람',
  `amount`                BIGINT          NOT NULL COMMENT '최소 송금 계산 금액(원)',
  `is_completed`          TINYINT(1)      NOT NULL DEFAULT 0 COMMENT '송금 완료 체크 여부',
  `completed_at`          DATETIME(3)     NULL,
  `created_at`            DATETIME(3)     NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  `updated_at`            DATETIME(3)     NOT NULL DEFAULT CURRENT_TIMESTAMP(3) ON UPDATE CURRENT_TIMESTAMP(3),
  `is_deleted`            TINYINT(1)      NOT NULL DEFAULT 0,
  `deleted_at`            DATETIME(3)     NULL     DEFAULT NULL,
  PRIMARY KEY (`id`),
  KEY `idx_settlement_tx_rec` (`settlement_record_id`, `is_completed`),
  CONSTRAINT `fk_settlement_tx_rec` FOREIGN KEY (`settlement_record_id`) REFERENCES `group_settlement_records` (`id`) ON DELETE CASCADE,
  CONSTRAINT `fk_settlement_tx_from` FOREIGN KEY (`from_user_id`) REFERENCES `users` (`id`) ON DELETE CASCADE,
  CONSTRAINT `fk_settlement_tx_to` FOREIGN KEY (`to_user_id`) REFERENCES `users` (`id`) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci COMMENT='정산 최소 송금 거래 및 입금 상태 (perMemberAmounts + transferStatus)';
```

---

### 2.4 카테고리별 세부 도메인 DDL

```sql
-- ============================================================================
-- 7. COUPLE & Y2K DIARY
-- ============================================================================

CREATE TABLE `couple_relationships` (
  `id`               VARCHAR(36) NOT NULL,
  `user_id`          VARCHAR(36) NOT NULL,
  `category_id`      VARCHAR(36) NULL,
  `partner_user_id`  VARCHAR(36) NULL     COMMENT '파트너 연결 시 users.id',
  `partner_name`     VARCHAR(40) NOT NULL,
  `partner_icon`     VARCHAR(64) NOT NULL DEFAULT '🐶',
  `start_date`       DATE        NOT NULL COMMENT '처음 만난 날',
  `theme_color_hex`  VARCHAR(16) NOT NULL DEFAULT '#FF8DA1',
  `created_at`       DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  `updated_at`       DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3) ON UPDATE CURRENT_TIMESTAMP(3),
  `is_deleted`       TINYINT(1)  NOT NULL DEFAULT 0,
  `deleted_at`       DATETIME(3) NULL     DEFAULT NULL,
  PRIMARY KEY (`id`),
  KEY `idx_couple_user` (`user_id`, `is_deleted`),
  CONSTRAINT `fk_couple_user` FOREIGN KEY (`user_id`) REFERENCES `users` (`id`) ON DELETE CASCADE,
  CONSTRAINT `fk_couple_category` FOREIGN KEY (`category_id`) REFERENCES `categories` (`id`) ON DELETE SET NULL,
  CONSTRAINT `fk_couple_partner` FOREIGN KEY (`partner_user_id`) REFERENCES `users` (`id`) ON DELETE SET NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci COMMENT='커플 관계 (CoupleRelationship)';

CREATE TABLE `couple_reunion_periods` (
  `id`              BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
  `couple_id`       VARCHAR(36)     NOT NULL,
  `breakup_date`    DATE            NOT NULL COMMENT '이별일 (30일 보관 유예 시작일)',
  `reunite_date`    DATE            NULL     COMMENT '재회일 (NULL = 현재 이별 중)',
  `created_at`      DATETIME(3)     NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  `updated_at`      DATETIME(3)     NOT NULL DEFAULT CURRENT_TIMESTAMP(3) ON UPDATE CURRENT_TIMESTAMP(3),
  `is_deleted`      TINYINT(1)      NOT NULL DEFAULT 0,
  `deleted_at`      DATETIME(3)     NULL     DEFAULT NULL,
  PRIMARY KEY (`id`),
  KEY `idx_reunion_couple` (`couple_id`, `breakup_date`),
  CONSTRAINT `fk_reunion_couple` FOREIGN KEY (`couple_id`) REFERENCES `couple_relationships` (`id`) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci COMMENT='커플 이별/재회 이력 (ReunionPeriod)';

CREATE TABLE `diary_entries` (
  `id`             VARCHAR(36) NOT NULL,
  `user_id`        VARCHAR(36) NOT NULL,
  `date_key`       DATE        NOT NULL COMMENT 'YYYY-MM-DD',
  `diary_text`     TEXT        NOT NULL,
  `sound_enabled`  TINYINT(1)  NOT NULL DEFAULT 1,
  `created_at`     DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  `updated_at`     DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3) ON UPDATE CURRENT_TIMESTAMP(3),
  `is_deleted`     TINYINT(1)  NOT NULL DEFAULT 0,
  `deleted_at`     DATETIME(3) NULL     DEFAULT NULL,
  PRIMARY KEY (`id`),
  UNIQUE KEY `uk_diary_user_date` (`user_id`, `date_key`),
  CONSTRAINT `fk_diary_user` FOREIGN KEY (`user_id`) REFERENCES `users` (`id`) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci COMMENT='Y2K 다이어리 일자별 본문 (Y2KDayData)';

CREATE TABLE `diary_todos` (
  `id`              VARCHAR(36)  NOT NULL,
  `diary_entry_id`  VARCHAR(36)  NOT NULL,
  `title`           VARCHAR(200) NOT NULL,
  `is_completed`    TINYINT(1)   NOT NULL DEFAULT 0,
  `sort_order`      INT          NOT NULL DEFAULT 0,
  `created_at`      DATETIME(3)  NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  `updated_at`      DATETIME(3)  NOT NULL DEFAULT CURRENT_TIMESTAMP(3) ON UPDATE CURRENT_TIMESTAMP(3),
  `is_deleted`      TINYINT(1)   NOT NULL DEFAULT 0,
  `deleted_at`      DATETIME(3)  NULL     DEFAULT NULL,
  PRIMARY KEY (`id`),
  KEY `idx_diary_todos_entry` (`diary_entry_id`, `is_deleted`),
  CONSTRAINT `fk_diary_todos_entry` FOREIGN KEY (`diary_entry_id`) REFERENCES `diary_entries` (`id`) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci COMMENT='Y2K 다이어리 투두 항목 (RoomTodo)';

CREATE TABLE `diary_placed_stickers` (
  `id`              VARCHAR(36)  NOT NULL,
  `diary_entry_id`  VARCHAR(36)  NOT NULL,
  `sticker_id`      VARCHAR(50)  NOT NULL,
  `icon`            VARCHAR(64)  NOT NULL DEFAULT '🎀',
  `name`            VARCHAR(60)  NOT NULL DEFAULT '스티커',
  `pos_x`           DECIMAL(6,4) NOT NULL DEFAULT 0.5000 COMMENT '0.0~1.0 상대 X 좌표',
  `pos_y`           DECIMAL(6,4) NOT NULL DEFAULT 0.5000 COMMENT '0.0~1.0 상대 Y 좌표',
  `scale`           DECIMAL(5,3) NOT NULL DEFAULT 1.000,
  `rotation`        DECIMAL(7,4) NOT NULL DEFAULT 0.0000 COMMENT '라디안',
  `z_index`         INT          NOT NULL DEFAULT 0,
  `is_text_tape`    TINYINT(1)   NOT NULL DEFAULT 0,
  `tape_text`       VARCHAR(200) NULL,
  `tape_color_hex`  VARCHAR(16)  NOT NULL DEFAULT '#FFE4E6',
  `created_at`      DATETIME(3)  NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  `updated_at`      DATETIME(3)  NOT NULL DEFAULT CURRENT_TIMESTAMP(3) ON UPDATE CURRENT_TIMESTAMP(3),
  `is_deleted`      TINYINT(1)   NOT NULL DEFAULT 0,
  `deleted_at`      DATETIME(3)  NULL     DEFAULT NULL,
  PRIMARY KEY (`id`),
  KEY `idx_diary_stickers_entry` (`diary_entry_id`, `z_index`),
  CONSTRAINT `fk_diary_stickers_entry` FOREIGN KEY (`diary_entry_id`) REFERENCES `diary_entries` (`id`) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci COMMENT='Y2K 다이어리 캔버스 배치 스티커 (PlacedSticker)';

-- ============================================================================
-- 8. MILITARY SERVICE & LEAVES
-- ============================================================================

CREATE TABLE `military_services` (
  `id`                          VARCHAR(36) NOT NULL,
  `user_id`                     VARCHAR(36) NOT NULL,
  `category_id`                 VARCHAR(36) NULL,
  `soldier_name`                VARCHAR(40) NOT NULL DEFAULT '우리 군인',
  `branch`                      VARCHAR(20) NOT NULL DEFAULT 'army' COMMENT 'army|marines|navy|airForce|publicService',
  `enlist_date`                 DATE        NOT NULL,
  `discharge_date`              DATE        NOT NULL,
  `shortened_days`              INT         NOT NULL DEFAULT 0 COMMENT '복무 단축일수',
  `next_leave_date`             DATE        NULL,
  `total_vacation_days`         INT         NOT NULL DEFAULT 24,
  `used_vacation_days`          INT         NOT NULL DEFAULT 0,
  `total_reward_vacation_days`  INT         NOT NULL DEFAULT 10,
  `share_code`                  VARCHAR(20) NULL     COMMENT 'MIL-XXXX-XXXX',
  `connected_partner_code`      VARCHAR(20) NULL,
  `custom_next_hobong_date`     DATE        NULL,
  `custom_next_rank_date`       DATE        NULL,
  `section_order_json`          JSON        NOT NULL COMMENT '["metrics","timeline","leaves","ddayList"]',
  `hidden_sections_json`        JSON        NOT NULL COMMENT '숨김 섹션 키 배열',
  `created_at`                  DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  `updated_at`                  DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3) ON UPDATE CURRENT_TIMESTAMP(3),
  `is_deleted`                  TINYINT(1)  NOT NULL DEFAULT 0,
  `deleted_at`                  DATETIME(3) NULL     DEFAULT NULL,
  PRIMARY KEY (`id`),
  UNIQUE KEY `uk_military_share_code` (`share_code`),
  KEY `idx_military_user` (`user_id`, `is_deleted`),
  CONSTRAINT `fk_military_user` FOREIGN KEY (`user_id`) REFERENCES `users` (`id`) ON DELETE CASCADE,
  CONSTRAINT `fk_military_category` FOREIGN KEY (`category_id`) REFERENCES `categories` (`id`) ON DELETE SET NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci COMMENT='군대(곰신) 복무 정보 (MilitaryService)';

CREATE TABLE `military_leave_records` (
  `id`                   VARCHAR(36)  NOT NULL,
  `military_service_id`  VARCHAR(36)  NOT NULL,
  `leave_type`           VARCHAR(20)  NOT NULL DEFAULT 'regular' COMMENT 'regular|reward|overnight|outing|custom',
  `title`                VARCHAR(100) NOT NULL,
  `start_date`           DATE         NOT NULL,
  `end_date`             DATE         NOT NULL,
  `memo`                 VARCHAR(500) NULL,
  `created_at`           DATETIME(3)  NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  `updated_at`           DATETIME(3)  NOT NULL DEFAULT CURRENT_TIMESTAMP(3) ON UPDATE CURRENT_TIMESTAMP(3),
  `is_deleted`           TINYINT(1)   NOT NULL DEFAULT 0,
  `deleted_at`           DATETIME(3)  NULL     DEFAULT NULL,
  PRIMARY KEY (`id`),
  KEY `idx_mil_leaves_service` (`military_service_id`, `is_deleted`, `start_date`),
  CONSTRAINT `fk_mil_leaves_service` FOREIGN KEY (`military_service_id`) REFERENCES `military_services` (`id`) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci COMMENT='군 출타(정기휴가/포상휴가/외박/외출) 기록 (MilitaryLeaveRecord)';

-- ============================================================================
-- 9. EXAMS (자격증 파이프라인 + 학교 중간/기말 타임테이블)
-- ============================================================================

CREATE TABLE `exam_profiles` (
  `id`                     VARCHAR(36)  NOT NULL,
  `user_id`                VARCHAR(36)  NOT NULL,
  `category_id`            VARCHAR(36)  NOT NULL,
  `title`                  VARCHAR(150) NOT NULL,
  `exam_type`              VARCHAR(20)  NOT NULL DEFAULT 'qualification' COMMENT 'qualification|midterm|finalExam|custom',
  `category_name`          VARCHAR(40)  NOT NULL DEFAULT '국가기술자격',
  `color_hex`              VARCHAR(16)  NOT NULL DEFAULT '#3B82F6',
  `target_score`           VARCHAR(60)  NULL,
  `show_in_main_calendar`  TINYINT(1)   NOT NULL DEFAULT 1,
  `is_hidden`              TINYINT(1)   NOT NULL DEFAULT 0,
  `sort_order`             INT          NOT NULL DEFAULT 0,
  `created_at`             DATETIME(3)  NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  `updated_at`             DATETIME(3)  NOT NULL DEFAULT CURRENT_TIMESTAMP(3) ON UPDATE CURRENT_TIMESTAMP(3),
  `is_deleted`             TINYINT(1)   NOT NULL DEFAULT 0,
  `deleted_at`             DATETIME(3)  NULL     DEFAULT NULL,
  PRIMARY KEY (`id`),
  KEY `idx_exam_profiles_cat` (`category_id`, `is_deleted`, `sort_order`),
  CONSTRAINT `fk_exam_profiles_user` FOREIGN KEY (`user_id`) REFERENCES `users` (`id`) ON DELETE CASCADE,
  CONSTRAINT `fk_exam_profiles_cat` FOREIGN KEY (`category_id`) REFERENCES `categories` (`id`) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci COMMENT='사용자 등록 시험 종합 프로필 (ExamProfile)';

CREATE TABLE `exam_stages` (
  `id`                   VARCHAR(36)  NOT NULL,
  `exam_profile_id`      VARCHAR(36)  NOT NULL,
  `stage_type`           VARCHAR(24)  NOT NULL COMMENT 'application|writtenTest|writtenResult|practicalTest|finalResult',
  `name`                 VARCHAR(120) NOT NULL,
  `start_date`           DATE         NOT NULL,
  `end_date`             DATE         NULL,
  `is_completed`         TINYINT(1)   NOT NULL DEFAULT 0,
  `test_time`            VARCHAR(100) NULL,
  `location`             VARCHAR(200) NULL,
  `seat_number`          VARCHAR(40)  NULL,
  `registration_number`  VARCHAR(60)  NULL,
  `checklist_json`       JSON         NULL     COMMENT '준비물 문자열 배열',
  `memo`                 TEXT         NULL,
  `created_at`           DATETIME(3)  NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  `updated_at`           DATETIME(3)  NOT NULL DEFAULT CURRENT_TIMESTAMP(3) ON UPDATE CURRENT_TIMESTAMP(3),
  `is_deleted`           TINYINT(1)   NOT NULL DEFAULT 0,
  `deleted_at`           DATETIME(3)  NULL     DEFAULT NULL,
  PRIMARY KEY (`id`),
  KEY `idx_exam_stages_profile` (`exam_profile_id`, `start_date`),
  CONSTRAINT `fk_exam_stages_profile` FOREIGN KEY (`exam_profile_id`) REFERENCES `exam_profiles` (`id`) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci COMMENT='자격증/공인시험 단계별 일정 (ExamStageItem)';

CREATE TABLE `exam_subjects` (
  `id`               VARCHAR(36)  NOT NULL,
  `exam_profile_id`  VARCHAR(36)  NOT NULL,
  `subject_name`     VARCHAR(100) NOT NULL,
  `exam_date`        DATE         NOT NULL,
  `period`           INT          NOT NULL DEFAULT 1 COMMENT '교시 (1, 2, 3...)',
  `start_time`       CHAR(5)      NULL     COMMENT 'HH:mm',
  `end_time`         CHAR(5)      NULL     COMMENT 'HH:mm',
  `classroom`        VARCHAR(100) NULL,
  `seat_number`      VARCHAR(40)  NULL,
  `checklist_json`   JSON         NULL,
  `memo`             TEXT         NULL,
  `is_completed`     TINYINT(1)   NOT NULL DEFAULT 0,
  `created_at`       DATETIME(3)  NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  `updated_at`       DATETIME(3)  NOT NULL DEFAULT CURRENT_TIMESTAMP(3) ON UPDATE CURRENT_TIMESTAMP(3),
  `is_deleted`       TINYINT(1)   NOT NULL DEFAULT 0,
  `deleted_at`       DATETIME(3)  NULL     DEFAULT NULL,
  PRIMARY KEY (`id`),
  KEY `idx_exam_subjects_profile` (`exam_profile_id`, `exam_date`, `period`),
  CONSTRAINT `fk_exam_subjects_profile` FOREIGN KEY (`exam_profile_id`) REFERENCES `exam_profiles` (`id`) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci COMMENT='중간/기말고사 과목별 타임테이블 (ExamSubjectItem)';

-- ============================================================================
-- 10. BABY (아기 프로필 · 4대 케어 로그 · 예방접종 · 영유아 검진 · 성장기록)
-- ============================================================================

CREATE TABLE `baby_profiles` (
  `id`                        VARCHAR(36)   NOT NULL,
  `user_id`                   VARCHAR(36)   NOT NULL,
  `category_id`               VARCHAR(36)   NOT NULL,
  `name`                      VARCHAR(50)   NOT NULL,
  `birth_date`                DATE          NOT NULL,
  `birth_time`                CHAR(5)       NULL     COMMENT 'HH:mm',
  `gender`                    VARCHAR(10)   NOT NULL DEFAULT 'none' COMMENT 'boy | girl | none',
  `blood_type`                VARCHAR(10)   NULL     COMMENT 'A | B | O | AB',
  `photo_url`                 VARCHAR(1000) NULL,
  `feeding_interval_minutes`  INT           NOT NULL DEFAULT 180 COMMENT '분 단위 수유텀 (0=없음)',
  `section_order_json`        JSON          NULL     COMMENT '["careQuickBar","vaccineTimeline","healthCheckup","growthRecords","countUpList","dDayList"]',
  `hidden_sections_json`      JSON          NULL,
  `section_guide_shown`       TINYINT(1)    NOT NULL DEFAULT 0,
  `created_at`                DATETIME(3)   NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  `updated_at`                DATETIME(3)   NOT NULL DEFAULT CURRENT_TIMESTAMP(3) ON UPDATE CURRENT_TIMESTAMP(3),
  `is_deleted`                TINYINT(1)    NOT NULL DEFAULT 0,
  `deleted_at`                DATETIME(3)   NULL     DEFAULT NULL,
  PRIMARY KEY (`id`),
  UNIQUE KEY `uk_baby_category` (`category_id`),
  CONSTRAINT `fk_baby_user` FOREIGN KEY (`user_id`) REFERENCES `users` (`id`) ON DELETE CASCADE,
  CONSTRAINT `fk_baby_category` FOREIGN KEY (`category_id`) REFERENCES `categories` (`id`) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci COMMENT='아기 상세 종합 프로필 (BabyProfile)';

CREATE TABLE `baby_care_logs` (
  `id`                VARCHAR(36)  NOT NULL,
  `baby_profile_id`   VARCHAR(36)  NOT NULL,
  `care_type`         VARCHAR(20)  NOT NULL COMMENT 'feeding | babyFood | sleep | diaper',
  `logged_at`         DATETIME(3)  NOT NULL,
  `amount`            DECIMAL(7,2) NULL     COMMENT 'ml(수유) 또는 g(이유식)',
  `sub_type`          VARCHAR(40)  NULL     COMMENT '모유/분유/유축, 대변/소변/대소변, 낮잠/밤잠',
  `duration_minutes`  INT          NULL     COMMENT '수면 시간(분)',
  `memo`              VARCHAR(500) NULL,
  `created_at`        DATETIME(3)  NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  `updated_at`        DATETIME(3)  NOT NULL DEFAULT CURRENT_TIMESTAMP(3) ON UPDATE CURRENT_TIMESTAMP(3),
  `is_deleted`        TINYINT(1)   NOT NULL DEFAULT 0,
  `deleted_at`        DATETIME(3)  NULL     DEFAULT NULL,
  PRIMARY KEY (`id`),
  KEY `idx_baby_care_logged` (`baby_profile_id`, `is_deleted`, `logged_at`),
  CONSTRAINT `fk_baby_care_profile` FOREIGN KEY (`baby_profile_id`) REFERENCES `baby_profiles` (`id`) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci COMMENT='아기 4대 케어 타임로그 (BabyCareLogItem)';

CREATE TABLE `baby_vaccine_records` (
  `id`                     BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
  `baby_profile_id`        VARCHAR(36)     NOT NULL,
  `vaccine_code`           VARCHAR(40)     NOT NULL COMMENT '예: vac-bcg-1 (preset_baby_vaccines.code)',
  `name`                   VARCHAR(100)    NOT NULL,
  `disease`                VARCHAR(100)    NOT NULL,
  `recommended_age_months` INT             NOT NULL DEFAULT 0,
  `recommended_age_label`  VARCHAR(60)     NOT NULL,
  `is_completed`           TINYINT(1)      NOT NULL DEFAULT 0,
  `completed_date`         DATE            NULL,
  `memo`                   VARCHAR(500)    NULL,
  `created_at`             DATETIME(3)     NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  `updated_at`             DATETIME(3)     NOT NULL DEFAULT CURRENT_TIMESTAMP(3) ON UPDATE CURRENT_TIMESTAMP(3),
  `is_deleted`             TINYINT(1)      NOT NULL DEFAULT 0,
  `deleted_at`             DATETIME(3)     NULL     DEFAULT NULL,
  PRIMARY KEY (`id`),
  UNIQUE KEY `uk_baby_vaccine` (`baby_profile_id`, `vaccine_code`),
  CONSTRAINT `fk_baby_vaccine_profile` FOREIGN KEY (`baby_profile_id`) REFERENCES `baby_profiles` (`id`) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci COMMENT='아기 예방접종 차수별 완료 기록 (VaccineDose)';

CREATE TABLE `baby_checkup_records` (
  `id`               BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
  `baby_profile_id`  VARCHAR(36)     NOT NULL,
  `stage`            INT             NOT NULL COMMENT '1~8차',
  `name`             VARCHAR(100)    NOT NULL,
  `start_days`       INT             NOT NULL,
  `end_days`         INT             NOT NULL,
  `period_label`     VARCHAR(60)     NOT NULL,
  `is_completed`     TINYINT(1)      NOT NULL DEFAULT 0,
  `completed_date`   DATE            NULL,
  `memo`             VARCHAR(500)    NULL,
  `created_at`       DATETIME(3)     NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  `updated_at`       DATETIME(3)     NOT NULL DEFAULT CURRENT_TIMESTAMP(3) ON UPDATE CURRENT_TIMESTAMP(3),
  `is_deleted`       TINYINT(1)      NOT NULL DEFAULT 0,
  `deleted_at`       DATETIME(3)     NULL     DEFAULT NULL,
  PRIMARY KEY (`id`),
  UNIQUE KEY `uk_baby_checkup` (`baby_profile_id`, `stage`),
  CONSTRAINT `fk_baby_checkup_profile` FOREIGN KEY (`baby_profile_id`) REFERENCES `baby_profiles` (`id`) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci COMMENT='아기 영유아 건강검진 1~8차 완료 기록 (HealthCheckupDose)';

CREATE TABLE `baby_growth_records` (
  `id`                     VARCHAR(36)  NOT NULL,
  `baby_profile_id`        VARCHAR(36)  NOT NULL,
  `measured_date`          DATE         NOT NULL,
  `height_cm`              DECIMAL(5,2) NULL,
  `weight_kg`              DECIMAL(5,2) NULL,
  `head_circumference_cm`  DECIMAL(5,2) NULL,
  `memo`                   VARCHAR(500) NULL,
  `created_at`             DATETIME(3)  NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  `updated_at`             DATETIME(3)  NOT NULL DEFAULT CURRENT_TIMESTAMP(3) ON UPDATE CURRENT_TIMESTAMP(3),
  `is_deleted`             TINYINT(1)   NOT NULL DEFAULT 0,
  `deleted_at`             DATETIME(3)  NULL     DEFAULT NULL,
  PRIMARY KEY (`id`),
  KEY `idx_baby_growth_date` (`baby_profile_id`, `is_deleted`, `measured_date`),
  CONSTRAINT `fk_baby_growth_profile` FOREIGN KEY (`baby_profile_id`) REFERENCES `baby_profiles` (`id`) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci COMMENT='아기 신체 성장 측정 기록 (GrowthRecord)';

-- ============================================================================
-- 11. PET, BIRTHDAY, FANDOM, SOLO
-- ============================================================================

CREATE TABLE `pet_profiles` (
  `id`                VARCHAR(36)   NOT NULL,
  `user_id`           VARCHAR(36)   NOT NULL,
  `category_id`       VARCHAR(36)   NOT NULL,
  `name`              VARCHAR(50)   NOT NULL,
  `species`           VARCHAR(60)   NOT NULL DEFAULT '강아지' COMMENT '품종명 또는 대분류',
  `icon`              VARCHAR(64)   NOT NULL DEFAULT '🐶',
  `photo_url`         VARCHAR(1000) NULL,
  `personality`       VARCHAR(200)  NOT NULL DEFAULT '',
  `adoption_date`     DATE          NOT NULL COMMENT '입양일/데려온 날',
  `birth_date`        DATE          NULL,
  `is_birth_unknown`  TINYINT(1)    NOT NULL DEFAULT 0,
  `approx_age_text`   VARCHAR(40)   NOT NULL DEFAULT '',
  `color_hex`         VARCHAR(16)   NULL,
  `created_at`        DATETIME(3)   NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  `updated_at`        DATETIME(3)   NOT NULL DEFAULT CURRENT_TIMESTAMP(3) ON UPDATE CURRENT_TIMESTAMP(3),
  `is_deleted`        TINYINT(1)    NOT NULL DEFAULT 0,
  `deleted_at`        DATETIME(3)   NULL     DEFAULT NULL,
  PRIMARY KEY (`id`),
  KEY `idx_pet_profiles_cat` (`category_id`, `is_deleted`),
  CONSTRAINT `fk_pet_user` FOREIGN KEY (`user_id`) REFERENCES `users` (`id`) ON DELETE CASCADE,
  CONSTRAINT `fk_pet_category` FOREIGN KEY (`category_id`) REFERENCES `categories` (`id`) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci COMMENT='반려동물 패밀리 프로필 (PetProfile)';

CREATE TABLE `birthday_profiles` (
  `id`                  VARCHAR(36)   NOT NULL,
  `user_id`             VARCHAR(36)   NOT NULL,
  `category_id`         VARCHAR(36)   NOT NULL,
  `name`                VARCHAR(60)   NOT NULL,
  `birth_date`          DATE          NOT NULL,
  `has_year`            TINYINT(1)    NOT NULL DEFAULT 1 COMMENT 'false면 월/일만 표시',
  `is_lunar`            TINYINT(1)    NOT NULL DEFAULT 0 COMMENT '음력 생일 여부',
  `avatar_type`         VARCHAR(20)   NOT NULL DEFAULT 'emoji' COMMENT 'photo | emoji | customAvatar',
  `photo_url`           VARCHAR(1000) NULL,
  `emoji`               VARCHAR(32)   NULL     DEFAULT '🎂',
  `avatar_config_json`  JSON          NULL     COMMENT 'CustomAvatarConfig JSON',
  `memo`                VARCHAR(500)  NULL,
  `created_at`          DATETIME(3)   NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  `updated_at`          DATETIME(3)   NOT NULL DEFAULT CURRENT_TIMESTAMP(3) ON UPDATE CURRENT_TIMESTAMP(3),
  `is_deleted`          TINYINT(1)    NOT NULL DEFAULT 0,
  `deleted_at`          DATETIME(3)   NULL     DEFAULT NULL,
  PRIMARY KEY (`id`),
  KEY `idx_birthday_cat` (`category_id`, `is_deleted`),
  CONSTRAINT `fk_birthday_user` FOREIGN KEY (`user_id`) REFERENCES `users` (`id`) ON DELETE CASCADE,
  CONSTRAINT `fk_birthday_category` FOREIGN KEY (`category_id`) REFERENCES `categories` (`id`) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci COMMENT='생일 친구 프로필 (BirthdayProfile)';

CREATE TABLE `fandom_profiles` (
  `id`                 VARCHAR(36)  NOT NULL,
  `user_id`            VARCHAR(36)  NOT NULL,
  `category_id`        VARCHAR(36)  NOT NULL,
  `star_name`          VARCHAR(80)  NOT NULL,
  `fandom_name`        VARCHAR(80)  NOT NULL DEFAULT '',
  `debut_date`         DATE         NULL,
  `fandom_start_date`  DATE         NULL     COMMENT '입덕일',
  `topkku_json`        JSON         NULL     COMMENT 'FandomTopkkuCard JSON (포토카드 탑꾸)',
  `album_photos_json`  JSON         NULL     COMMENT '덕질 미니 앨범 사진 URL 배열',
  `created_at`         DATETIME(3)  NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  `updated_at`         DATETIME(3)  NOT NULL DEFAULT CURRENT_TIMESTAMP(3) ON UPDATE CURRENT_TIMESTAMP(3),
  `is_deleted`         TINYINT(1)   NOT NULL DEFAULT 0,
  `deleted_at`         DATETIME(3)  NULL     DEFAULT NULL,
  PRIMARY KEY (`id`),
  UNIQUE KEY `uk_fandom_category` (`category_id`),
  CONSTRAINT `fk_fandom_user` FOREIGN KEY (`user_id`) REFERENCES `users` (`id`) ON DELETE CASCADE,
  CONSTRAINT `fk_fandom_category` FOREIGN KEY (`category_id`) REFERENCES `categories` (`id`) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci COMMENT='덕질 아티스트/탑꾸/앨범 프로필';

CREATE TABLE `fandom_members` (
  `id`                 VARCHAR(36)   NOT NULL,
  `fandom_profile_id`  VARCHAR(36)   NOT NULL,
  `name`               VARCHAR(60)   NOT NULL,
  `birth_date`         DATE          NOT NULL,
  `photo_url`          VARCHAR(1000) NULL,
  `emoji`              VARCHAR(32)   NOT NULL DEFAULT '🎤',
  `position`           VARCHAR(80)   NOT NULL DEFAULT '',
  `memo`               VARCHAR(500)  NOT NULL DEFAULT '',
  `bias_rank`          VARCHAR(16)   NOT NULL DEFAULT 'member' COMMENT 'first | second | third | member',
  `created_at`         DATETIME(3)   NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  `updated_at`         DATETIME(3)   NOT NULL DEFAULT CURRENT_TIMESTAMP(3) ON UPDATE CURRENT_TIMESTAMP(3),
  `is_deleted`         TINYINT(1)    NOT NULL DEFAULT 0,
  `deleted_at`         DATETIME(3)   NULL     DEFAULT NULL,
  PRIMARY KEY (`id`),
  KEY `idx_fandom_members_profile` (`fandom_profile_id`, `is_deleted`),
  CONSTRAINT `fk_fandom_members_profile` FOREIGN KEY (`fandom_profile_id`) REFERENCES `fandom_profiles` (`id`) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci COMMENT='덕질 멤버 및 최애/차애/삼애 순위 (FandomMember)';

CREATE TABLE `solo_profiles` (
  `id`                   VARCHAR(36) NOT NULL,
  `user_id`              VARCHAR(36) NOT NULL,
  `category_id`          VARCHAR(36) NOT NULL,
  `mode`                 VARCHAR(20) NOT NULL DEFAULT 'selfCare' COMMENT 'selfCare | crush',
  `self_care_start_date` DATE        NOT NULL,
  `crush_start_date`     DATE        NOT NULL,
  `show_top_card`        TINYINT(1)  NOT NULL DEFAULT 1,
  `tags_json`            JSON        NOT NULL,
  `created_at`           DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  `updated_at`           DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3) ON UPDATE CURRENT_TIMESTAMP(3),
  `is_deleted`           TINYINT(1)  NOT NULL DEFAULT 0,
  `deleted_at`           DATETIME(3) NULL     DEFAULT NULL,
  PRIMARY KEY (`id`),
  UNIQUE KEY `uk_solo_category` (`category_id`),
  CONSTRAINT `fk_solo_user` FOREIGN KEY (`user_id`) REFERENCES `users` (`id`) ON DELETE CASCADE,
  CONSTRAINT `fk_solo_category` FOREIGN KEY (`category_id`) REFERENCES `categories` (`id`) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci COMMENT='솔로 프로필 (레거시 백업 호환용, SoloProfile)';

-- ============================================================================
-- 12. TRAVEL (여행 · 동행친구 스냅샷 · 짐싸기 · 일자별 일정 · 좌석 · 가계부 · 사이계획)
-- ============================================================================

CREATE TABLE `travel_plans` (
  `id`               VARCHAR(36)  NOT NULL,
  `user_id`          VARCHAR(36)  NOT NULL,
  `category_id`      VARCHAR(36)  NULL,
  `destination`      VARCHAR(150) NOT NULL,
  `emoji`            VARCHAR(32)  NOT NULL DEFAULT '',
  `start_date`       DATE         NOT NULL,
  `end_date`         DATE         NOT NULL,
  `theme_color_hex`  VARCHAR(16)  NOT NULL DEFAULT '#0369A1',
  `memo`             TEXT         NULL,
  `created_at`       DATETIME(3)  NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  `updated_at`       DATETIME(3)  NOT NULL DEFAULT CURRENT_TIMESTAMP(3) ON UPDATE CURRENT_TIMESTAMP(3),
  `is_deleted`       TINYINT(1)   NOT NULL DEFAULT 0,
  `deleted_at`       DATETIME(3)  NULL     DEFAULT NULL,
  PRIMARY KEY (`id`),
  KEY `idx_travel_user_dates` (`user_id`, `is_deleted`, `start_date`, `end_date`),
  CONSTRAINT `fk_travel_user` FOREIGN KEY (`user_id`) REFERENCES `users` (`id`) ON DELETE CASCADE,
  CONSTRAINT `fk_travel_category` FOREIGN KEY (`category_id`) REFERENCES `categories` (`id`) ON DELETE SET NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci COMMENT='여행 마스터 (TripItem / TravelModel)';

CREATE TABLE `travel_companions` (
  `id`                  BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
  `travel_plan_id`      VARCHAR(36)     NOT NULL,
  `companion_user_id`   VARCHAR(36)     NULL     COMMENT '친구 삭제 시 NULL로 detach하되 companion_name 영구 보존',
  `companion_name`      VARCHAR(60)     NOT NULL COMMENT '동행 친구 닉네임 영구 보존 스냅샷',
  `created_at`          DATETIME(3)     NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  `updated_at`          DATETIME(3)     NOT NULL DEFAULT CURRENT_TIMESTAMP(3) ON UPDATE CURRENT_TIMESTAMP(3),
  `is_deleted`          TINYINT(1)      NOT NULL DEFAULT 0,
  `deleted_at`          DATETIME(3)     NULL     DEFAULT NULL,
  PRIMARY KEY (`id`),
  KEY `idx_travel_comp_plan` (`travel_plan_id`, `is_deleted`),
  CONSTRAINT `fk_travel_comp_plan` FOREIGN KEY (`travel_plan_id`) REFERENCES `travel_plans` (`id`) ON DELETE CASCADE,
  CONSTRAINT `fk_travel_comp_user` FOREIGN KEY (`companion_user_id`) REFERENCES `users` (`id`) ON DELETE SET NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci COMMENT='여행 동행자 (친구 해제 시에도 이름 텍스트 영구 보존)';

CREATE TABLE `travel_checklists` (
  `id`              VARCHAR(36)  NOT NULL,
  `travel_plan_id`  VARCHAR(36)  NOT NULL,
  `title`           VARCHAR(150) NOT NULL,
  `category`        VARCHAR(40)  NOT NULL DEFAULT '기타',
  `is_checked`      TINYINT(1)   NOT NULL DEFAULT 0,
  `sort_order`      INT          NOT NULL DEFAULT 0,
  `created_at`      DATETIME(3)  NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  `updated_at`      DATETIME(3)  NOT NULL DEFAULT CURRENT_TIMESTAMP(3) ON UPDATE CURRENT_TIMESTAMP(3),
  `is_deleted`      TINYINT(1)   NOT NULL DEFAULT 0,
  `deleted_at`      DATETIME(3)  NULL     DEFAULT NULL,
  PRIMARY KEY (`id`),
  KEY `idx_travel_check_plan` (`travel_plan_id`, `is_deleted`, `sort_order`),
  CONSTRAINT `fk_travel_check_plan` FOREIGN KEY (`travel_plan_id`) REFERENCES `travel_plans` (`id`) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci COMMENT='여행 짐싸기 체크리스트 (PackingCheckItem)';

CREATE TABLE `travel_day_schedules` (
  `id`                           VARCHAR(36)  NOT NULL,
  `travel_plan_id`               VARCHAR(36)  NOT NULL,
  `day_number`                   INT          NOT NULL DEFAULT 1,
  `schedule_date`                DATE         NULL,
  `schedule_time`                CHAR(5)      NULL     COMMENT 'HH:mm',
  `title`                        VARCHAR(200) NOT NULL,
  `location`                     VARCHAR(200) NULL,
  `reservation_code`             VARCHAR(80)  NULL,
  `memo`                         TEXT         NULL,
  `transport_type`               VARCHAR(16)  NOT NULL DEFAULT 'none' COMMENT 'none | flight | train',
  `flight_or_train_no`           VARCHAR(40)  NULL,
  `seat_number`                  VARCHAR(40)  NULL,
  `apply_same_transport_to_all`  TINYINT(1)   NOT NULL DEFAULT 1,
  `sort_order`                   INT          NOT NULL DEFAULT 0,
  `created_at`                   DATETIME(3)  NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  `updated_at`                   DATETIME(3)  NOT NULL DEFAULT CURRENT_TIMESTAMP(3) ON UPDATE CURRENT_TIMESTAMP(3),
  `is_deleted`                   TINYINT(1)   NOT NULL DEFAULT 0,
  `deleted_at`                   DATETIME(3)  NULL     DEFAULT NULL,
  PRIMARY KEY (`id`),
  KEY `idx_travel_day_plan` (`travel_plan_id`, `is_deleted`, `day_number`, `sort_order`),
  CONSTRAINT `fk_travel_day_plan` FOREIGN KEY (`travel_plan_id`) REFERENCES `travel_plans` (`id`) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci COMMENT='여행 일자별(Day 1..N) 세부 일정 (DayScheduleItem)';

CREATE TABLE `travel_transport_tickets` (
  `id`                   BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
  `day_schedule_id`      VARCHAR(36)     NOT NULL,
  `traveler_name`        VARCHAR(60)     NOT NULL,
  `carrier_or_flight_no` VARCHAR(40)     NOT NULL DEFAULT '',
  `seat_number`          VARCHAR(40)     NOT NULL DEFAULT '',
  `created_at`           DATETIME(3)     NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  `updated_at`           DATETIME(3)     NOT NULL DEFAULT CURRENT_TIMESTAMP(3) ON UPDATE CURRENT_TIMESTAMP(3),
  `is_deleted`           TINYINT(1)      NOT NULL DEFAULT 0,
  `deleted_at`           DATETIME(3)     NULL     DEFAULT NULL,
  PRIMARY KEY (`id`),
  KEY `idx_travel_ticket_sched` (`day_schedule_id`),
  CONSTRAINT `fk_travel_ticket_sched` FOREIGN KEY (`day_schedule_id`) REFERENCES `travel_day_schedules` (`id`) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci COMMENT='동행 인원별 항공권/기차 좌석 정보 (TransportSeatEntry)';

CREATE TABLE `travel_expenses` (
  `id`              VARCHAR(36)  NOT NULL,
  `travel_plan_id`  VARCHAR(36)  NOT NULL,
  `payer_name`      VARCHAR(60)  NOT NULL,
  `amount`          BIGINT       NOT NULL,
  `description`     VARCHAR(200) NOT NULL,
  `spent_at`        DATETIME(3)  NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  `created_at`      DATETIME(3)  NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  `updated_at`      DATETIME(3)  NOT NULL DEFAULT CURRENT_TIMESTAMP(3) ON UPDATE CURRENT_TIMESTAMP(3),
  `is_deleted`      TINYINT(1)   NOT NULL DEFAULT 0,
  `deleted_at`      DATETIME(3)  NULL     DEFAULT NULL,
  PRIMARY KEY (`id`),
  KEY `idx_travel_exp_plan` (`travel_plan_id`, `is_deleted`, `spent_at`),
  CONSTRAINT `fk_travel_exp_plan` FOREIGN KEY (`travel_plan_id`) REFERENCES `travel_plans` (`id`) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci COMMENT='여행 독립 가계부 지출 내역 (TripExpenseItem)';

CREATE TABLE `inter_trip_plans` (
  `id`              VARCHAR(36)  NOT NULL,
  `user_id`         VARCHAR(36)  NOT NULL,
  `title`           VARCHAR(200) NOT NULL,
  `plan_date`       DATE         NOT NULL,
  `plan_time`       CHAR(5)      NULL,
  `is_completed`    TINYINT(1)   NOT NULL DEFAULT 0,
  `before_trip_id`  VARCHAR(36)  NULL,
  `after_trip_id`   VARCHAR(36)  NULL,
  `memo`            TEXT         NULL,
  `created_at`      DATETIME(3)  NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  `updated_at`      DATETIME(3)  NOT NULL DEFAULT CURRENT_TIMESTAMP(3) ON UPDATE CURRENT_TIMESTAMP(3),
  `is_deleted`      TINYINT(1)   NOT NULL DEFAULT 0,
  `deleted_at`      DATETIME(3)  NULL     DEFAULT NULL,
  PRIMARY KEY (`id`),
  KEY `idx_inter_trip_user` (`user_id`, `is_deleted`, `plan_date`),
  CONSTRAINT `fk_inter_trip_user` FOREIGN KEY (`user_id`) REFERENCES `users` (`id`) ON DELETE CASCADE,
  CONSTRAINT `fk_inter_trip_before` FOREIGN KEY (`before_trip_id`) REFERENCES `travel_plans` (`id`) ON DELETE SET NULL,
  CONSTRAINT `fk_inter_trip_after` FOREIGN KEY (`after_trip_id`) REFERENCES `travel_plans` (`id`) ON DELETE SET NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci COMMENT='여행 사이사이 사전 준비 마일스톤 (InterTripPlan)';

-- ============================================================================
-- 13. WEDDING (웨딩 프로필 · 체크리스트 · 예산표 · 청첩장 모임 · 사후관리)
-- ============================================================================

CREATE TABLE `wedding_profiles` (
  `id`                      VARCHAR(36) NOT NULL,
  `user_id`                 VARCHAR(36) NOT NULL,
  `category_id`             VARCHAR(36) NULL,
  `wedding_date`            DATE        NULL     COMMENT '본식 예정일',
  `target_budget`           BIGINT      NOT NULL DEFAULT 40000000 COMMENT '목표 결혼 예산(원)',
  `guaranteed_guests`       INT         NOT NULL DEFAULT 250 COMMENT '웨딩홀 계약 보증인원',
  `extra_confirmed_guests`  INT         NOT NULL DEFAULT 0 COMMENT '청모 외 추가 확정 하객수',
  `section_order_json`      JSON        NOT NULL COMMENT '["checklist","invitationMeetings","budget"]',
  `hidden_sections_json`    JSON        NOT NULL,
  `created_at`              DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  `updated_at`              DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3) ON UPDATE CURRENT_TIMESTAMP(3),
  `is_deleted`              TINYINT(1)  NOT NULL DEFAULT 0,
  `deleted_at`              DATETIME(3) NULL     DEFAULT NULL,
  PRIMARY KEY (`id`),
  KEY `idx_wedding_profile_user` (`user_id`, `is_deleted`),
  CONSTRAINT `fk_wedding_profile_user` FOREIGN KEY (`user_id`) REFERENCES `users` (`id`) ON DELETE CASCADE,
  CONSTRAINT `fk_wedding_profile_cat` FOREIGN KEY (`category_id`) REFERENCES `categories` (`id`) ON DELETE SET NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci COMMENT='결혼 준비 종합 프로필 (WeddingExtrasState + TargetBudget)';

CREATE TABLE `wedding_checklists` (
  `id`                     VARCHAR(36)  NOT NULL,
  `wedding_profile_id`     VARCHAR(36)  NOT NULL,
  `template_code`          VARCHAR(40)  NULL     COMMENT '원본 표준 템플릿 코드 (예: wedding-std-1)',
  `order_index`            INT          NOT NULL DEFAULT 1,
  `title`                  VARCHAR(200) NOT NULL,
  `standard_offset_days`   INT          NOT NULL DEFAULT 0 COMMENT '본식일 기준 역산 D-Day',
  `stage`                  VARCHAR(32)  NOT NULL COMMENT 'hallAndPlanner|studimeAndRing|studioShoot|houseAndLiving|invitationAndGuest|finalCheckAndCeremony',
  `domain_group_override`  VARCHAR(32)  NULL     COMMENT 'hallAndCeremony|studimeAndShoot|ringAndSuit|honeymoonAndHome|beautyAndCare',
  `target_date`            DATE         NULL,
  `deadline_time`          CHAR(5)      NULL     COMMENT 'HH:mm',
  `is_completed`           TINYINT(1)   NOT NULL DEFAULT 0,
  `completed_at`           DATETIME(3)  NULL,
  `location`               VARCHAR(200) NOT NULL DEFAULT '',
  `memo`                   TEXT         NOT NULL,
  `budget`                 BIGINT       NULL,
  `actual_cost`            BIGINT       NULL,
  `is_weekday_preferred`   TINYINT(1)   NOT NULL DEFAULT 0,
  `weekday_notice`         VARCHAR(255) NULL,
  `assignee`               VARCHAR(16)  NOT NULL DEFAULT 'joint' COMMENT 'joint | groom | bride',
  `synced_schedule_id`     VARCHAR(36)  NULL     COMMENT '통합 캘린더 미러 일정 FK',
  `created_at`             DATETIME(3)  NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  `updated_at`             DATETIME(3)  NOT NULL DEFAULT CURRENT_TIMESTAMP(3) ON UPDATE CURRENT_TIMESTAMP(3),
  `is_deleted`             TINYINT(1)   NOT NULL DEFAULT 0,
  `deleted_at`             DATETIME(3)  NULL     DEFAULT NULL,
  PRIMARY KEY (`id`),
  KEY `idx_wedding_check_profile` (`wedding_profile_id`, `is_deleted`, `target_date`, `order_index`),
  CONSTRAINT `fk_wedding_check_profile` FOREIGN KEY (`wedding_profile_id`) REFERENCES `wedding_profiles` (`id`) ON DELETE CASCADE,
  CONSTRAINT `fk_wedding_check_sched` FOREIGN KEY (`synced_schedule_id`) REFERENCES `unified_schedules` (`id`) ON DELETE SET NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci COMMENT='결혼 준비 체크리스트 항목 (WeddingItem)';

CREATE TABLE `wedding_budgets` (
  `id`                         VARCHAR(36)  NOT NULL,
  `wedding_profile_id`         VARCHAR(36)  NOT NULL,
  `title`                      VARCHAR(200) NOT NULL,
  `budget_category`            VARCHAR(32)  NOT NULL DEFAULT 'hallAndMeal' COMMENT 'greeting|hallAndMeal|studioShoot|dressAndSuit|hairAndBeauty|ceremonyDirecting|homeAndAppliances|giftsAndFavors',
  `expense_phase`              VARCHAR(20)  NOT NULL DEFAULT 'preWedding' COMMENT 'preWedding | postWedding',
  `estimated_budget`           BIGINT       NOT NULL DEFAULT 0,
  `deposit`                    BIGINT       NOT NULL DEFAULT 0,
  `balance`                    BIGINT       NOT NULL DEFAULT 0,
  `payer`                      VARCHAR(16)  NOT NULL DEFAULT 'joint' COMMENT 'groom | bride | joint',
  `payment_status`             VARCHAR(20)  NOT NULL DEFAULT 'pending' COMMENT 'pending | contracted | fullyPaid',
  `is_deposit_paid`            TINYINT(1)   NOT NULL DEFAULT 0,
  `is_balance_paid`            TINYINT(1)   NOT NULL DEFAULT 0,
  `balance_due_date`           DATE         NULL,
  `synced_balance_schedule_id` VARCHAR(36)  NULL,
  `payment_method`             VARCHAR(20)  NOT NULL DEFAULT 'creditCard' COMMENT 'creditCard|debitCard|bankTransfer|cash',
  `installment_months`         INT          NOT NULL DEFAULT 0 COMMENT '0 = 일시불',
  `cash_receipt_issued`        TINYINT(1)   NOT NULL DEFAULT 0,
  `memo`                       TEXT         NOT NULL,
  `created_at`                 DATETIME(3)  NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  `updated_at`                 DATETIME(3)  NOT NULL DEFAULT CURRENT_TIMESTAMP(3) ON UPDATE CURRENT_TIMESTAMP(3),
  `is_deleted`                 TINYINT(1)   NOT NULL DEFAULT 0,
  `deleted_at`                 DATETIME(3)  NULL     DEFAULT NULL,
  PRIMARY KEY (`id`),
  KEY `idx_wedding_budget_profile` (`wedding_profile_id`, `is_deleted`, `budget_category`),
  CONSTRAINT `fk_wedding_budget_profile` FOREIGN KEY (`wedding_profile_id`) REFERENCES `wedding_profiles` (`id`) ON DELETE CASCADE,
  CONSTRAINT `fk_wedding_budget_sched` FOREIGN KEY (`synced_balance_schedule_id`) REFERENCES `unified_schedules` (`id`) ON DELETE SET NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci COMMENT='결혼 예산 및 지출 정리표 (WeddingBudgetItem)';

CREATE TABLE `wedding_invitation_meetings` (
  `id`                    VARCHAR(36)  NOT NULL,
  `wedding_profile_id`    VARCHAR(36)  NOT NULL,
  `title`                 VARCHAR(150) NOT NULL,
  `meeting_date`          DATE         NULL,
  `location`              VARCHAR(200) NOT NULL DEFAULT '',
  `affiliation`           VARCHAR(16)  NOT NULL DEFAULT 'joint' COMMENT 'groom | bride | joint',
  `attendee_count`        INT          NOT NULL DEFAULT 4,
  `meal_cost_per_person`  INT          NOT NULL DEFAULT 50000,
  `is_completed`          TINYINT(1)   NOT NULL DEFAULT 0,
  `created_at`            DATETIME(3)  NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  `updated_at`            DATETIME(3)  NOT NULL DEFAULT CURRENT_TIMESTAMP(3) ON UPDATE CURRENT_TIMESTAMP(3),
  `is_deleted`            TINYINT(1)   NOT NULL DEFAULT 0,
  `deleted_at`            DATETIME(3)  NULL     DEFAULT NULL,
  PRIMARY KEY (`id`),
  KEY `idx_wedding_meeting_profile` (`wedding_profile_id`, `is_deleted`, `meeting_date`),
  CONSTRAINT `fk_wedding_meeting_profile` FOREIGN KEY (`wedding_profile_id`) REFERENCES `wedding_profiles` (`id`) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci COMMENT='청첩장 모임(청모) 기록 (WeddingInvitationMeeting)';

CREATE TABLE `wedding_after_tasks` (
  `id`                  VARCHAR(36)  NOT NULL,
  `wedding_profile_id`  VARCHAR(36)  NOT NULL,
  `title`               VARCHAR(200) NOT NULL,
  `is_completed`        TINYINT(1)   NOT NULL DEFAULT 0,
  `cost_amount`         BIGINT       NOT NULL DEFAULT 0,
  `memo`                VARCHAR(500) NOT NULL DEFAULT '',
  `created_at`          DATETIME(3)  NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  `updated_at`          DATETIME(3)  NOT NULL DEFAULT CURRENT_TIMESTAMP(3) ON UPDATE CURRENT_TIMESTAMP(3),
  `is_deleted`          TINYINT(1)   NOT NULL DEFAULT 0,
  `deleted_at`          DATETIME(3)  NULL     DEFAULT NULL,
  PRIMARY KEY (`id`),
  KEY `idx_wedding_after_profile` (`wedding_profile_id`, `is_deleted`),
  CONSTRAINT `fk_wedding_after_profile` FOREIGN KEY (`wedding_profile_id`) REFERENCES `wedding_profiles` (`id`) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci COMMENT='본식 후 정산 및 답례 항목 (AfterWeddingTask)';

-- ============================================================================
-- 14. HOBBY & PROFESSIONAL (일정/약속 · 목표/버킷리스트 · 루틴/주간계획)
-- ============================================================================

CREATE TABLE `hobbies` (
  `id`          VARCHAR(36)   NOT NULL,
  `user_id`     VARCHAR(36)   NOT NULL,
  `category_id` VARCHAR(36)   NULL,
  `name`        VARCHAR(80)   NOT NULL,
  `icon`        VARCHAR(64)   NOT NULL DEFAULT '🎨',
  `image_url`   VARCHAR(1000) NULL,
  `start_date`  DATE          NOT NULL,
  `color_hex`   VARCHAR(16)   NOT NULL DEFAULT '#354235',
  `memo`        VARCHAR(500)  NULL,
  `created_at`  DATETIME(3)   NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  `updated_at`  DATETIME(3)   NOT NULL DEFAULT CURRENT_TIMESTAMP(3) ON UPDATE CURRENT_TIMESTAMP(3),
  `is_deleted`  TINYINT(1)    NOT NULL DEFAULT 0,
  `deleted_at`  DATETIME(3)   NULL     DEFAULT NULL,
  PRIMARY KEY (`id`),
  KEY `idx_hobbies_user` (`user_id`, `is_deleted`),
  CONSTRAINT `fk_hobbies_user` FOREIGN KEY (`user_id`) REFERENCES `users` (`id`) ON DELETE CASCADE,
  CONSTRAINT `fk_hobbies_cat` FOREIGN KEY (`category_id`) REFERENCES `categories` (`id`) ON DELETE SET NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci COMMENT='사용자 취미 목록 (HobbyItem)';

CREATE TABLE `hobby_schedules` (
  `id`            VARCHAR(36)  NOT NULL,
  `hobby_id`      VARCHAR(36)  NOT NULL,
  `title`         VARCHAR(200) NOT NULL,
  `schedule_at`   DATETIME(3)  NOT NULL,
  `has_time`      TINYINT(1)   NOT NULL DEFAULT 1,
  `location`      VARCHAR(200) NULL,
  `memo`          TEXT         NULL,
  `is_completed`  TINYINT(1)   NOT NULL DEFAULT 0,
  `created_at`    DATETIME(3)  NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  `updated_at`    DATETIME(3)  NOT NULL DEFAULT CURRENT_TIMESTAMP(3) ON UPDATE CURRENT_TIMESTAMP(3),
  `is_deleted`    TINYINT(1)   NOT NULL DEFAULT 0,
  `deleted_at`    DATETIME(3)  NULL     DEFAULT NULL,
  PRIMARY KEY (`id`),
  KEY `idx_hobby_sched_hobby` (`hobby_id`, `is_deleted`, `schedule_at`),
  CONSTRAINT `fk_hobby_sched_hobby` FOREIGN KEY (`hobby_id`) REFERENCES `hobbies` (`id`) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci COMMENT='취미 세부 일정 (HobbyScheduleItem)';

CREATE TABLE `appointments` (
  `id`                VARCHAR(36)  NOT NULL,
  `user_id`           VARCHAR(36)  NOT NULL,
  `category_id`       VARCHAR(36)  NOT NULL,
  `title`             VARCHAR(200) NOT NULL,
  `appointment_date`  DATE         NOT NULL,
  `appointment_time`  CHAR(5)      NULL     COMMENT 'HH:mm',
  `is_all_day`        TINYINT(1)   NOT NULL DEFAULT 0,
  `location`          VARCHAR(200) NULL,
  `with_people_json`  JSON         NOT NULL COMMENT '함께하는 사람 이름 배열',
  `memo`              TEXT         NULL,
  `is_archived`       TINYINT(1)   NOT NULL DEFAULT 0,
  `created_at`        DATETIME(3)  NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  `updated_at`        DATETIME(3)  NOT NULL DEFAULT CURRENT_TIMESTAMP(3) ON UPDATE CURRENT_TIMESTAMP(3),
  `is_deleted`        TINYINT(1)   NOT NULL DEFAULT 0,
  `deleted_at`        DATETIME(3)  NULL     DEFAULT NULL,
  PRIMARY KEY (`id`),
  KEY `idx_appointments_cat` (`category_id`, `is_deleted`, `appointment_date`),
  CONSTRAINT `fk_appointments_user` FOREIGN KEY (`user_id`) REFERENCES `users` (`id`) ON DELETE CASCADE,
  CONSTRAINT `fk_appointments_cat` FOREIGN KEY (`category_id`) REFERENCES `categories` (`id`) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci COMMENT='육하원칙 일정/약속 (AppointmentItem)';

CREATE TABLE `appointment_subtasks` (
  `id`              VARCHAR(36)  NOT NULL,
  `appointment_id`  VARCHAR(36)  NOT NULL,
  `title`           VARCHAR(200) NOT NULL,
  `is_done`         TINYINT(1)   NOT NULL DEFAULT 0,
  `sort_order`      INT          NOT NULL DEFAULT 0,
  `created_at`      DATETIME(3)  NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  `updated_at`      DATETIME(3)  NOT NULL DEFAULT CURRENT_TIMESTAMP(3) ON UPDATE CURRENT_TIMESTAMP(3),
  `is_deleted`      TINYINT(1)   NOT NULL DEFAULT 0,
  `deleted_at`      DATETIME(3)  NULL     DEFAULT NULL,
  PRIMARY KEY (`id`),
  KEY `idx_apt_subtasks_apt` (`appointment_id`, `sort_order`),
  CONSTRAINT `fk_apt_subtasks_apt` FOREIGN KEY (`appointment_id`) REFERENCES `appointments` (`id`) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci COMMENT='일정/약속 하위 체크리스트 (SubTaskItem)';

CREATE TABLE `goals` (
  `id`                VARCHAR(36)  NOT NULL,
  `user_id`           VARCHAR(36)  NOT NULL,
  `category_id`       VARCHAR(36)  NOT NULL,
  `title`             VARCHAR(200) NOT NULL,
  `goal_type`         VARCHAR(16)  NOT NULL DEFAULT 'yearly' COMMENT 'yearly | monthly | bucket',
  `target_year`       INT          NULL,
  `target_month`      TINYINT      NULL,
  `deadline`          DATE         NULL,
  `status`            VARCHAR(20)  NOT NULL DEFAULT 'notStarted' COMMENT 'notStarted | inProgress | completed',
  `is_completed`      TINYINT(1)   NOT NULL DEFAULT 0,
  `completed_at`      DATETIME(3)  NULL,
  `highlighter`       VARCHAR(16)  NOT NULL DEFAULT 'none' COMMENT 'none | yellow | mint | pink',
  `show_in_calendar`  TINYINT(1)   NOT NULL DEFAULT 0,
  `memo`              TEXT         NULL,
  `created_at`        DATETIME(3)  NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  `updated_at`        DATETIME(3)  NOT NULL DEFAULT CURRENT_TIMESTAMP(3) ON UPDATE CURRENT_TIMESTAMP(3),
  `is_deleted`        TINYINT(1)   NOT NULL DEFAULT 0,
  `deleted_at`        DATETIME(3)  NULL     DEFAULT NULL,
  PRIMARY KEY (`id`),
  KEY `idx_goals_cat` (`category_id`, `is_deleted`, `goal_type`),
  CONSTRAINT `fk_goals_user` FOREIGN KEY (`user_id`) REFERENCES `users` (`id`) ON DELETE CASCADE,
  CONSTRAINT `fk_goals_cat` FOREIGN KEY (`category_id`) REFERENCES `categories` (`id`) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci COMMENT='목표 및 버킷리스트 (GoalItem)';

CREATE TABLE `routines` (
  `id`                 VARCHAR(36)  NOT NULL,
  `user_id`            VARCHAR(36)  NOT NULL,
  `category_id`        VARCHAR(36)  NOT NULL,
  `title`              VARCHAR(200) NOT NULL,
  `days_of_week_json`  JSON         NOT NULL COMMENT '[1..7] (1=월 ~ 7=일)',
  `start_time`         CHAR(5)      NOT NULL COMMENT 'HH:mm',
  `end_time`           CHAR(5)      NOT NULL COMMENT 'HH:mm',
  `color_hex`          VARCHAR(16)  NOT NULL DEFAULT '#DBEAFE',
  `location`           VARCHAR(200) NULL,
  `memo`               TEXT         NULL,
  `is_archived`        TINYINT(1)   NOT NULL DEFAULT 0,
  `created_at`         DATETIME(3)  NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  `updated_at`         DATETIME(3)  NOT NULL DEFAULT CURRENT_TIMESTAMP(3) ON UPDATE CURRENT_TIMESTAMP(3),
  `is_deleted`         TINYINT(1)   NOT NULL DEFAULT 0,
  `deleted_at`         DATETIME(3)  NULL     DEFAULT NULL,
  PRIMARY KEY (`id`),
  KEY `idx_routines_cat` (`category_id`, `is_deleted`),
  CONSTRAINT `fk_routines_user` FOREIGN KEY (`user_id`) REFERENCES `users` (`id`) ON DELETE CASCADE,
  CONSTRAINT `fk_routines_cat` FOREIGN KEY (`category_id`) REFERENCES `categories` (`id`) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci COMMENT='루틴 및 주간 계획표 (RoutineItem)';
```

---

### 2.5 프리셋 / 마스터 데이터 전용 테이블 DDL

클라이언트에 하드코딩되어 있던 모든 프리셋을 서버 DB에서 동적으로 관리(앱 심사 없이 공시 일정/아티스트/웨딩 템플릿 업데이트 가능)하기 위한 마스터 테이블입니다.

```sql
-- ============================================================================
-- 15. MASTER PRESET TABLES (클라이언트 하드코딩 0% 달성용)
-- ============================================================================

CREATE TABLE `preset_category_types` (
  `category_key`          VARCHAR(32)  NOT NULL,
  `label_ko`              VARCHAR(40)  NOT NULL,
  `category_group`        VARCHAR(16)  NOT NULL COMMENT 'emotional | practical',
  `default_icon_key`      VARCHAR(64)  NOT NULL,
  `default_color_hex`     VARCHAR(16)  NOT NULL,
  `title_placeholder`     VARCHAR(150) NOT NULL,
  `default_google_sync`   TINYINT(1)   NOT NULL DEFAULT 0,
  `google_color_id`       VARCHAR(4)   NOT NULL DEFAULT '1',
  `sort_order`            INT          NOT NULL DEFAULT 0,
  `created_at`            DATETIME(3)  NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  `updated_at`            DATETIME(3)  NOT NULL DEFAULT CURRENT_TIMESTAMP(3) ON UPDATE CURRENT_TIMESTAMP(3),
  `is_deleted`            TINYINT(1)   NOT NULL DEFAULT 0,
  `deleted_at`            DATETIME(3)  NULL     DEFAULT NULL,
  PRIMARY KEY (`category_key`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci COMMENT='기본 14대 카테고리 메타데이터 프리셋';

CREATE TABLE `preset_icons` (
  `icon_key`           VARCHAR(64)  NOT NULL COMMENT '예: simple_heart, line_cake',
  `slug`               VARCHAR(40)  NOT NULL,
  `label_ko`           VARCHAR(40)  NOT NULL,
  `icon_group`         VARCHAR(30)  NOT NULL COMMENT '하트/기호|기념일/음식|동물/자연|목표/시험|시스템',
  `style`              VARCHAR(16)  NOT NULL COMMENT 'simple | line',
  `asset_path`         VARCHAR(200) NOT NULL,
  `is_quick_preset`    TINYINT(1)   NOT NULL DEFAULT 0,
  `is_profile_preset`  TINYINT(1)   NOT NULL DEFAULT 0,
  `is_group_preset`    TINYINT(1)   NOT NULL DEFAULT 0,
  `sort_order`         INT          NOT NULL DEFAULT 0,
  `created_at`         DATETIME(3)  NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  `updated_at`         DATETIME(3)  NOT NULL DEFAULT CURRENT_TIMESTAMP(3) ON UPDATE CURRENT_TIMESTAMP(3),
  `is_deleted`         TINYINT(1)   NOT NULL DEFAULT 0,
  `deleted_at`         DATETIME(3)  NULL     DEFAULT NULL,
  PRIMARY KEY (`icon_key`),
  KEY `idx_preset_icons_group_style` (`icon_group`, `style`, `sort_order`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci COMMENT='화이트리스트 번들 벡터 아이콘 카탈로그 (114종)';

CREATE TABLE `preset_color_palettes` (
  `id`             BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
  `palette_type`   VARCHAR(32)     NOT NULL COMMENT 'free_7|room_pastel_50|themed_group|routine|y2k_tape',
  `group_name`     VARCHAR(40)     NOT NULL COMMENT '기본|단순|화려한|파스텔|시원한|세련된 등',
  `color_name`     VARCHAR(40)     NULL,
  `hex_code`       VARCHAR(16)     NOT NULL,
  `sort_order`     INT             NOT NULL DEFAULT 0,
  `created_at`     DATETIME(3)     NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  `updated_at`     DATETIME(3)     NOT NULL DEFAULT CURRENT_TIMESTAMP(3) ON UPDATE CURRENT_TIMESTAMP(3),
  `is_deleted`     TINYINT(1)      NOT NULL DEFAULT 0,
  `deleted_at`     DATETIME(3)     NULL     DEFAULT NULL,
  PRIMARY KEY (`id`),
  KEY `idx_palette_type_order` (`palette_type`, `group_name`, `sort_order`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci COMMENT='앱 전역 컬러 팔레트 마스터';

CREATE TABLE `preset_skin_themes` (
  `id`                VARCHAR(50)  NOT NULL,
  `name`              VARCHAR(60)  NOT NULL,
  `background_color`  VARCHAR(16)  NOT NULL,
  `pattern_type`      VARCHAR(24)  NOT NULL,
  `pattern_color`     VARCHAR(16)  NOT NULL,
  `pattern_opacity`   DECIMAL(4,2) NOT NULL DEFAULT 0.20,
  `border_style`      VARCHAR(24)  NOT NULL,
  `border_color`      VARCHAR(16)  NOT NULL,
  `border_width`      DECIMAL(4,1) NOT NULL DEFAULT 1.5,
  `border_radius`     DECIMAL(5,1) NOT NULL DEFAULT 16.0,
  `accent_emoji`      VARCHAR(16)  NOT NULL,
  `text_color`        VARCHAR(16)  NOT NULL,
  `sort_order`        INT          NOT NULL DEFAULT 0,
  `created_at`        DATETIME(3)  NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  `updated_at`        DATETIME(3)  NOT NULL DEFAULT CURRENT_TIMESTAMP(3) ON UPDATE CURRENT_TIMESTAMP(3),
  `is_deleted`        TINYINT(1)   NOT NULL DEFAULT 0,
  `deleted_at`        DATETIME(3)  NULL     DEFAULT NULL,
  PRIMARY KEY (`id`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci COMMENT='Y2K 감성형 카테고리 스킨 프리셋 (6종)';

CREATE TABLE `preset_calendar_themes` (
  `id`                     BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
  `name`                   VARCHAR(40)     NOT NULL,
  `accent_color_hex`       VARCHAR(16)     NOT NULL,
  `selected_bg_color_hex`  VARCHAR(16)     NOT NULL,
  `selected_border_hex`    VARCHAR(16)     NOT NULL,
  `sort_order`             INT             NOT NULL DEFAULT 0,
  `created_at`             DATETIME(3)     NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  `updated_at`             DATETIME(3)     NOT NULL DEFAULT CURRENT_TIMESTAMP(3) ON UPDATE CURRENT_TIMESTAMP(3),
  `is_deleted`             TINYINT(1)      NOT NULL DEFAULT 0,
  `deleted_at`             DATETIME(3)     NULL     DEFAULT NULL,
  PRIMARY KEY (`id`),
  UNIQUE KEY `uk_cal_theme_name` (`name`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci COMMENT='칩 캘린더 테마 프리셋 (5종)';

CREATE TABLE `preset_official_exams` (
  `id`                      VARCHAR(40)  NOT NULL,
  `group_category`          VARCHAR(40)  NOT NULL COMMENT '어학/상시|국가기술자격|공무원/공기업|입시/수능|학교시험',
  `title`                   VARCHAR(150) NOT NULL,
  `description`             VARCHAR(300) NOT NULL,
  `color_hex`               VARCHAR(16)  NOT NULL,
  `exam_type`               VARCHAR(20)  NOT NULL COMMENT 'qualification|midterm|finalExam|custom',
  `default_checklist_json`  JSON         NOT NULL,
  `sort_order`              INT          NOT NULL DEFAULT 0,
  `created_at`              DATETIME(3)  NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  `updated_at`              DATETIME(3)  NOT NULL DEFAULT CURRENT_TIMESTAMP(3) ON UPDATE CURRENT_TIMESTAMP(3),
  `is_deleted`              TINYINT(1)   NOT NULL DEFAULT 0,
  `deleted_at`              DATETIME(3)  NULL     DEFAULT NULL,
  PRIMARY KEY (`id`),
  KEY `idx_official_exams_cat` (`group_category`, `sort_order`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci COMMENT='공식 시험/자격증 마스터 (OfficialExamPreset)';

CREATE TABLE `preset_official_exam_rounds` (
  `id`                      BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
  `exam_preset_id`          VARCHAR(40)     NOT NULL,
  `round_name`              VARCHAR(120)    NOT NULL,
  `exam_year`               INT             NOT NULL,
  `registration_start_date` DATE            NULL     COMMENT 'OfficialExamScheduleEntity 1:1 매핑',
  `registration_end_date`   DATE            NULL,
  `exam_date`               DATE            NOT NULL,
  `result_date`             DATE            NULL     COMMENT '최종 발표일 익일 자정 자동 만료 기준',
  `sort_order`              INT             NOT NULL DEFAULT 0,
  `created_at`              DATETIME(3)     NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  `updated_at`              DATETIME(3)     NOT NULL DEFAULT CURRENT_TIMESTAMP(3) ON UPDATE CURRENT_TIMESTAMP(3),
  `is_deleted`              TINYINT(1)      NOT NULL DEFAULT 0,
  `deleted_at`              DATETIME(3)     NULL     DEFAULT NULL,
  PRIMARY KEY (`id`),
  KEY `idx_exam_rounds_preset` (`exam_preset_id`, `exam_year`, `result_date`),
  CONSTRAINT `fk_exam_rounds_preset` FOREIGN KEY (`exam_preset_id`) REFERENCES `preset_official_exams` (`id`) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci COMMENT='공식 시험 연간 회차 일정 (OfficialExamRound + OfficialExamScheduleEntity)';

CREATE TABLE `preset_official_exam_stages` (
  `id`              VARCHAR(40)  NOT NULL,
  `round_id`        BIGINT UNSIGNED NOT NULL,
  `stage_type`      VARCHAR(24)  NOT NULL COMMENT 'application|writtenTest|writtenResult|practicalTest|finalResult',
  `name`            VARCHAR(120) NOT NULL,
  `start_date`      DATE         NOT NULL,
  `end_date`        DATE         NULL,
  `test_time`       VARCHAR(100) NULL,
  `location`        VARCHAR(150) NULL,
  `checklist_json`  JSON         NULL,
  `sort_order`      INT          NOT NULL DEFAULT 0,
  `created_at`      DATETIME(3)  NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  `updated_at`      DATETIME(3)  NOT NULL DEFAULT CURRENT_TIMESTAMP(3) ON UPDATE CURRENT_TIMESTAMP(3),
  `is_deleted`      TINYINT(1)   NOT NULL DEFAULT 0,
  `deleted_at`      DATETIME(3)  NULL     DEFAULT NULL,
  PRIMARY KEY (`id`),
  KEY `idx_exam_stages_round` (`round_id`, `sort_order`),
  CONSTRAINT `fk_exam_stages_round` FOREIGN KEY (`round_id`) REFERENCES `preset_official_exam_rounds` (`id`) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci COMMENT='공식 시험 회차별 세부 단계 (ExamStageItem)';

CREATE TABLE `preset_pet_species` (
  `species_key`  VARCHAR(32) NOT NULL,
  `label_ko`     VARCHAR(40) NOT NULL,
  `emoji`        VARCHAR(16) NOT NULL,
  `sort_order`   INT         NOT NULL DEFAULT 0,
  `created_at`   DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  `updated_at`   DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3) ON UPDATE CURRENT_TIMESTAMP(3),
  `is_deleted`   TINYINT(1)  NOT NULL DEFAULT 0,
  `deleted_at`   DATETIME(3) NULL     DEFAULT NULL,
  PRIMARY KEY (`species_key`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci COMMENT='반려동물 1단계 대분류 (28종)';

CREATE TABLE `preset_pet_breeds` (
  `id`           BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
  `species_key`  VARCHAR(32)     NOT NULL,
  `breed_name`   VARCHAR(60)     NOT NULL,
  `sort_order`   INT             NOT NULL DEFAULT 0,
  `created_at`   DATETIME(3)     NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  `updated_at`   DATETIME(3)     NOT NULL DEFAULT CURRENT_TIMESTAMP(3) ON UPDATE CURRENT_TIMESTAMP(3),
  `is_deleted`   TINYINT(1)      NOT NULL DEFAULT 0,
  `deleted_at`   DATETIME(3)     NULL     DEFAULT NULL,
  PRIMARY KEY (`id`),
  UNIQUE KEY `uk_pet_breed` (`species_key`, `breed_name`),
  CONSTRAINT `fk_pet_breed_species` FOREIGN KEY (`species_key`) REFERENCES `preset_pet_species` (`species_key`) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci COMMENT='반려동물 2단계 세부 품종 마스터';

CREATE TABLE `preset_baby_vaccines` (
  `vaccine_code`            VARCHAR(40)  NOT NULL,
  `name`                    VARCHAR(80)  NOT NULL,
  `disease`                 VARCHAR(100) NOT NULL,
  `recommended_age_months`  INT          NOT NULL,
  `recommended_age_label`   VARCHAR(60)  NOT NULL,
  `memo`                    VARCHAR(300) NOT NULL,
  `sort_order`              INT          NOT NULL DEFAULT 0,
  `created_at`              DATETIME(3)  NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  `updated_at`              DATETIME(3)  NOT NULL DEFAULT CURRENT_TIMESTAMP(3) ON UPDATE CURRENT_TIMESTAMP(3),
  `is_deleted`              TINYINT(1)   NOT NULL DEFAULT 0,
  `deleted_at`              DATETIME(3)  NULL     DEFAULT NULL,
  PRIMARY KEY (`vaccine_code`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci COMMENT='질병관리청 국가 필수 예방접종 표준 35차수';

CREATE TABLE `preset_baby_checkups` (
  `stage`         INT          NOT NULL COMMENT '1~8차',
  `name`          VARCHAR(100) NOT NULL,
  `start_days`    INT          NOT NULL,
  `end_days`      INT          NOT NULL,
  `period_label`  VARCHAR(60)  NOT NULL,
  `memo`          VARCHAR(300) NOT NULL,
  `created_at`    DATETIME(3)  NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  `updated_at`    DATETIME(3)  NOT NULL DEFAULT CURRENT_TIMESTAMP(3) ON UPDATE CURRENT_TIMESTAMP(3),
  `is_deleted`    TINYINT(1)   NOT NULL DEFAULT 0,
  `deleted_at`    DATETIME(3)  NULL     DEFAULT NULL,
  PRIMARY KEY (`stage`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci COMMENT='국민건강보험공단 영유아 건강검진 1~8차';

CREATE TABLE `preset_baby_milestones` (
  `id`              BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
  `milestone_days`  INT             NOT NULL,
  `label`           VARCHAR(40)     NOT NULL,
  `description`     VARCHAR(255)    NOT NULL,
  `checklist_json`  JSON            NULL     COMMENT '100일/돌 준비물 체크리스트',
  `created_at`      DATETIME(3)     NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  `updated_at`      DATETIME(3)     NOT NULL DEFAULT CURRENT_TIMESTAMP(3) ON UPDATE CURRENT_TIMESTAMP(3),
  `is_deleted`      TINYINT(1)      NOT NULL DEFAULT 0,
  `deleted_at`      DATETIME(3)     NULL     DEFAULT NULL,
  PRIMARY KEY (`id`),
  UNIQUE KEY `uk_baby_milestone_days` (`milestone_days`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci COMMENT='아기 성장 마일스톤 및 준비물 추천';

CREATE TABLE `preset_kpop_artists` (
  `id`                  VARCHAR(40) NOT NULL,
  `group_name`          VARCHAR(80) NOT NULL,
  `fandom_name`         VARCHAR(80) NOT NULL,
  `debut_date`          DATE        NOT NULL,
  `official_color_hex`  VARCHAR(16) NOT NULL,
  `emoji`               VARCHAR(16) NOT NULL,
  `sort_order`          INT         NOT NULL DEFAULT 0,
  `created_at`          DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  `updated_at`          DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3) ON UPDATE CURRENT_TIMESTAMP(3),
  `is_deleted`          TINYINT(1)  NOT NULL DEFAULT 0,
  `deleted_at`          DATETIME(3) NULL     DEFAULT NULL,
  PRIMARY KEY (`id`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci COMMENT='K-POP 아티스트 그룹 프리셋 (16그룹)';

CREATE TABLE `preset_kpop_members` (
  `id`          BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
  `artist_id`   VARCHAR(40)     NOT NULL,
  `name`        VARCHAR(60)     NOT NULL,
  `birth_date`  DATE            NOT NULL,
  `position`    VARCHAR(80)     NOT NULL,
  `emoji`       VARCHAR(16)     NOT NULL,
  `sort_order`  INT             NOT NULL DEFAULT 0,
  `created_at`  DATETIME(3)     NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  `updated_at`  DATETIME(3)     NOT NULL DEFAULT CURRENT_TIMESTAMP(3) ON UPDATE CURRENT_TIMESTAMP(3),
  `is_deleted`  TINYINT(1)      NOT NULL DEFAULT 0,
  `deleted_at`  DATETIME(3)     NULL     DEFAULT NULL,
  PRIMARY KEY (`id`),
  KEY `idx_kpop_members_artist` (`artist_id`, `sort_order`),
  CONSTRAINT `fk_kpop_members_artist` FOREIGN KEY (`artist_id`) REFERENCES `preset_kpop_artists` (`id`) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci COMMENT='K-POP 아티스트 멤버 프리셋 (107명)';

CREATE TABLE `preset_hobby_icons` (
  `id`          BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
  `icon`        VARCHAR(16)     NOT NULL,
  `label`       VARCHAR(40)     NOT NULL,
  `icon_group`  VARCHAR(30)     NOT NULL COMMENT '운동/레저|음악/악기|공예/창작|힐링/라이프',
  `sort_order`  INT             NOT NULL DEFAULT 0,
  `created_at`  DATETIME(3)     NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  `updated_at`  DATETIME(3)     NOT NULL DEFAULT CURRENT_TIMESTAMP(3) ON UPDATE CURRENT_TIMESTAMP(3),
  `is_deleted`  TINYINT(1)      NOT NULL DEFAULT 0,
  `deleted_at`  DATETIME(3)     NULL     DEFAULT NULL,
  PRIMARY KEY (`id`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci COMMENT='취미 카테고리 아이콘 마스터 (30종)';

CREATE TABLE `preset_travel_packing_items` (
  `id`          VARCHAR(32)  NOT NULL,
  `title`       VARCHAR(100) NOT NULL,
  `category`    VARCHAR(40)  NOT NULL DEFAULT '기본필수',
  `sort_order`  INT          NOT NULL DEFAULT 0,
  `created_at`  DATETIME(3)  NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  `updated_at`  DATETIME(3)  NOT NULL DEFAULT CURRENT_TIMESTAMP(3) ON UPDATE CURRENT_TIMESTAMP(3),
  `is_deleted`  TINYINT(1)   NOT NULL DEFAULT 0,
  `deleted_at`  DATETIME(3)  NULL     DEFAULT NULL,
  PRIMARY KEY (`id`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci COMMENT='여행 기본 짐싸기 템플릿 (5종)';

CREATE TABLE `preset_wedding_checklists` (
  `id`                    VARCHAR(32)  NOT NULL COMMENT 'wedding-std-1..57',
  `order_index`           INT          NOT NULL,
  `title`                 VARCHAR(150) NOT NULL,
  `standard_offset_days`  INT          NOT NULL,
  `stage`                 VARCHAR(32)  NOT NULL,
  `is_weekday_preferred`  TINYINT(1)   NOT NULL DEFAULT 0,
  `weekday_notice`        VARCHAR(255) NULL,
  `is_starter_item`       TINYINT(1)   NOT NULL DEFAULT 0 COMMENT '초기 스타터 5개 여부',
  `created_at`            DATETIME(3)  NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  `updated_at`            DATETIME(3)  NOT NULL DEFAULT CURRENT_TIMESTAMP(3) ON UPDATE CURRENT_TIMESTAMP(3),
  `is_deleted`            TINYINT(1)   NOT NULL DEFAULT 0,
  `deleted_at`            DATETIME(3)  NULL     DEFAULT NULL,
  PRIMARY KEY (`id`),
  KEY `idx_preset_wed_check_order` (`order_index`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci COMMENT='웨딩 표준 체크리스트 57종 마스터';

CREATE TABLE `preset_wedding_budget_templates` (
  `id`                        VARCHAR(20)  NOT NULL COMMENT 'bdg-1..60',
  `order_index`               INT          NOT NULL,
  `budget_category`           VARCHAR(32)  NOT NULL,
  `title`                     VARCHAR(150) NOT NULL,
  `default_estimated_budget`  BIGINT       NOT NULL DEFAULT 0,
  `default_deposit`           BIGINT       NOT NULL DEFAULT 0,
  `default_balance`           BIGINT       NOT NULL DEFAULT 0,
  `default_payer`             VARCHAR(16)  NOT NULL DEFAULT 'joint',
  `tip`                       VARCHAR(300) NOT NULL DEFAULT '',
  `created_at`                DATETIME(3)  NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  `updated_at`                DATETIME(3)  NOT NULL DEFAULT CURRENT_TIMESTAMP(3) ON UPDATE CURRENT_TIMESTAMP(3),
  `is_deleted`                TINYINT(1)   NOT NULL DEFAULT 0,
  `deleted_at`                DATETIME(3)  NULL     DEFAULT NULL,
  PRIMARY KEY (`id`),
  KEY `idx_preset_wed_bdg_order` (`order_index`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci COMMENT='웨딩 60대 표준 예산 마스터 템플릿';

CREATE TABLE `preset_wedding_after_tasks` (
  `id`          VARCHAR(20)  NOT NULL,
  `title`       VARCHAR(150) NOT NULL,
  `sort_order`  INT          NOT NULL DEFAULT 0,
  `created_at`  DATETIME(3)  NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  `updated_at`  DATETIME(3)  NOT NULL DEFAULT CURRENT_TIMESTAMP(3) ON UPDATE CURRENT_TIMESTAMP(3),
  `is_deleted`  TINYINT(1)   NOT NULL DEFAULT 0,
  `deleted_at`  DATETIME(3)  NULL     DEFAULT NULL,
  PRIMARY KEY (`id`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci COMMENT='웨딩 본식 후 정산/답례 기본 6대 프리셋';

CREATE TABLE `preset_y2k_stickers` (
  `id`                  VARCHAR(32) NOT NULL,
  `pack_category`       VARCHAR(24) NOT NULL COMMENT 'retroFancy|memoTape|stampPraise|y2kSpecial|stampBoard',
  `name`                VARCHAR(60) NOT NULL,
  `icon`                VARCHAR(16) NOT NULL,
  `is_pro`              TINYINT(1)  NOT NULL DEFAULT 0,
  `is_tape`             TINYINT(1)  NOT NULL DEFAULT 0,
  `default_tape_color`  VARCHAR(16) NOT NULL DEFAULT '#FFE4E6',
  `sort_order`          INT         NOT NULL DEFAULT 0,
  `created_at`          DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  `updated_at`          DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3) ON UPDATE CURRENT_TIMESTAMP(3),
  `is_deleted`          TINYINT(1)  NOT NULL DEFAULT 0,
  `deleted_at`          DATETIME(3) NULL     DEFAULT NULL,
  PRIMARY KEY (`id`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci COMMENT='Y2K 다이어리 스티커 팩(22종) 및 칭찬 도장(6종)';

CREATE TABLE `preset_military_branches` (
  `branch_code`           VARCHAR(20) NOT NULL,
  `label_ko`              VARCHAR(30) NOT NULL,
  `total_service_months`  INT         NOT NULL,
  `months_to_pfc`         INT         NOT NULL DEFAULT 2,
  `months_to_corporal`    INT         NOT NULL DEFAULT 8,
  `months_to_sergeant`    INT         NOT NULL DEFAULT 14,
  `created_at`            DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  `updated_at`            DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3) ON UPDATE CURRENT_TIMESTAMP(3),
  `is_deleted`            TINYINT(1)  NOT NULL DEFAULT 0,
  `deleted_at`            DATETIME(3) NULL     DEFAULT NULL,
  PRIMARY KEY (`branch_code`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci COMMENT='대한민국 군종별 복무기간 및 진급 규정';

CREATE TABLE `preset_korean_holidays` (
  `month_day`    CHAR(5)     NOT NULL COMMENT 'MM-DD',
  `holiday_name` VARCHAR(40) NOT NULL,
  `is_solar`     TINYINT(1)  NOT NULL DEFAULT 1,
  `created_at`   DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  `updated_at`   DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3) ON UPDATE CURRENT_TIMESTAMP(3),
  `is_deleted`   TINYINT(1)  NOT NULL DEFAULT 0,
  `deleted_at`   DATETIME(3) NULL     DEFAULT NULL,
  PRIMARY KEY (`month_day`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci COMMENT='대한민국 고정 양력 공휴일';

CREATE TABLE `preset_forbidden_nicknames` (
  `id`          BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
  `token`       VARCHAR(40)     NOT NULL,
  `reason`      VARCHAR(40)     NOT NULL DEFAULT 'RESERVED_OR_PROFANITY',
  `created_at`  DATETIME(3)     NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  `updated_at`  DATETIME(3)     NOT NULL DEFAULT CURRENT_TIMESTAMP(3) ON UPDATE CURRENT_TIMESTAMP(3),
  `is_deleted`  TINYINT(1)      NOT NULL DEFAULT 0,
  `deleted_at`  DATETIME(3)     NULL     DEFAULT NULL,
  PRIMARY KEY (`id`),
  UNIQUE KEY `uk_forbidden_token` (`token`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci COMMENT='닉네임 금칙어/운영진 사칭 예약어';

CREATE TABLE `preset_legal_documents` (
  `doc_type`     VARCHAR(32)  NOT NULL COMMENT 'SERVICE_TERMS | PRIVACY_POLICY | MARKETING_CONSENT',
  `version`      VARCHAR(20)  NOT NULL DEFAULT '1.0',
  `title`        VARCHAR(120) NOT NULL,
  `body`         LONGTEXT     NOT NULL,
  `is_required`  TINYINT(1)   NOT NULL DEFAULT 1,
  `created_at`   DATETIME(3)  NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  `updated_at`   DATETIME(3)  NOT NULL DEFAULT CURRENT_TIMESTAMP(3) ON UPDATE CURRENT_TIMESTAMP(3),
  `is_deleted`   TINYINT(1)   NOT NULL DEFAULT 0,
  `deleted_at`   DATETIME(3)  NULL     DEFAULT NULL,
  PRIMARY KEY (`doc_type`, `version`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci COMMENT='법적 약관 전문 마스터';

CREATE TABLE `preset_quick_suggestions` (
  `id`               BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
  `suggestion_type`  VARCHAR(40)     NOT NULL COMMENT 'group_category_tag|group_regular_cycle|group_quick_title|hobby_quick_title|travel_inter_plan|baby_feeding_interval|timezone|minimal_emoticon|birthday_emoji|fandom_emoji|solo_default_tag',
  `value_key`        VARCHAR(80)     NOT NULL,
  `label`            VARCHAR(150)    NOT NULL,
  `extra_meta`       VARCHAR(150)    NULL,
  `sort_order`       INT             NOT NULL DEFAULT 0,
  `created_at`       DATETIME(3)     NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  `updated_at`       DATETIME(3)     NOT NULL DEFAULT CURRENT_TIMESTAMP(3) ON UPDATE CURRENT_TIMESTAMP(3),
  `is_deleted`       TINYINT(1)      NOT NULL DEFAULT 0,
  `deleted_at`       DATETIME(3)     NULL     DEFAULT NULL,
  PRIMARY KEY (`id`),
  KEY `idx_quick_sugg_type` (`suggestion_type`, `sort_order`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci COMMENT='도메인별 빠른 선택지/추천 문구/이모지/타임존 프리셋';
```

---

## 3. 초기 프리셋 데이터 적재 SQL (INSERT INTO 전수 스크립트)

> 아래 SQL 스크립트는 Flutter 코드베이스에서 추출한 **모든 정적 프리셋 데이터를 누락·축약 없이 100% 원문 그대로** MariaDB에 적재하는 실행 가능 스크립트입니다. Flyway(`V2__seed_presets.sql`) 또는 Liquibase 초기 마이그레이션 파일로 바로 사용할 수 있습니다.

### 3.1 공통 카테고리 메타데이터 · 아이콘(114종) · 컬러(104종) · 스킨/테마/공휴일/금칙어/약관

```sql
USE `haruchip`;
SET NAMES utf8mb4 COLLATE utf8mb4_unicode_ci;

-- ----------------------------------------------------------------------------
-- 3.1.1 기본 14대 카테고리 메타데이터 (preset_category_types)
-- 출처: onboarding_categories.dart, category_types.dart, external_calendar_push_service.dart
-- ----------------------------------------------------------------------------
INSERT INTO `preset_category_types`
(`category_key`, `label_ko`, `category_group`, `default_icon_key`, `default_color_hex`, `title_placeholder`, `default_google_sync`, `google_color_id`, `sort_order`)
VALUES
('couple',   '커플',              'emotional', 'simple_heart',       '#FF8DA1', '예: 우리 100일, 여행 기념일',                0, '4',  1),
('fandom',   '덕질',              'emotional', 'simple_star',        '#FBBF24', '예: 최애 컴백일, 콘서트 티켓팅, 팬미팅',      0, '5',  2),
('baby',     '아기',              'emotional', 'simple_baby_bottle', '#FDE047', '예: 첫 뒤집기, 백일 사진',                   0, '5',  3),
('military', '군대 (곰신)',       'practical', 'simple_bear',        '#A3E635', '예: 전역까지, 첫 휴가',                      0, '8',  4),
('exam',     '시험 / 자격증',     'practical', 'simple_book',        '#818CF8', '예: 정보처리기사 필기, 토익',                1, '9',  5),
('wedding',  '결혼 준비',         'emotional', 'simple_ring',        '#FDA4AF', '예: 웨딩홀 투어, 스튜디오 촬영, 본식',       0, '4',  6),
('birthday', '생일',              'emotional', 'simple_cake',        '#F472B6', '예: 엄마 생신, ○○이 생일',                   0, '4',  7),
('pet',      '반려동물',          'emotional', 'simple_paw',         '#FB923C', '예: 병원 예약, 산책',                        0, '6',  8),
('plan',     '일정 / 약속',       'practical', 'simple_calendar',    '#60A5FA', '예: 클라이언트 미팅, 친구와의 약속',         1, '1',  9),
('goal',     '목표 / 버킷리스트', 'practical', 'simple_target',      '#60A5FA', '예: 올해 토익 900점, 유럽 배낭여행',         1, '1', 10),
('routine',  '루틴 / 주간 계획표','practical', 'simple_sprout',      '#60A5FA', '예: 매주 월/수 필라테스, 매일 독서 30분',    1, '1', 11),
('hobby',    '취미',              'emotional', 'simple_palette',     '#6EE7B7', '예: 기타 연습, 러닝 크루, 독서',             0, '2', 12),
('travel',   '여행',              'emotional', 'simple_airplane',    '#38BDF8', '예: 오사카 여행, 제주도 한 달 살기',         0, '7', 13),
('custom',   '직접 설정하기',     'practical', 'simple_sparkle',     '#60A5FA', '예: 우리 가족 기념일, 버킷리스트, 여행',     0, '1', 14);

-- ----------------------------------------------------------------------------
-- 3.1.2 화이트리스트 벡터 아이콘 카탈로그 114종 (preset_icons)
-- 출처: lib/core/icons/haruchip_icon_registry.dart
-- ----------------------------------------------------------------------------
INSERT INTO `preset_icons`
(`icon_key`, `slug`, `label_ko`, `icon_group`, `style`, `asset_path`, `is_quick_preset`, `is_profile_preset`, `is_group_preset`, `sort_order`)
VALUES
-- 시스템 Fallback (2종)
('simple_default_chip', 'default_chip', '기본 칩', '시스템', 'simple', 'assets/icons/simple/default_chip.svg', 0, 0, 0, 0),
('line_default_chip',   'default_chip', '기본 칩', '시스템', 'line',   'assets/icons/line/default_chip.svg',   0, 0, 0, 0),
-- 1. 하트/기호 (10종 × Simple/Line)
('simple_heart',    'heart',    '하트',   '하트/기호', 'simple', 'assets/icons/simple/heart.svg',    1, 1, 1,  1),
('line_heart',      'heart',    '하트',   '하트/기호', 'line',   'assets/icons/line/heart.svg',      0, 0, 0,  1),
('simple_star',     'star',     '별',     '하트/기호', 'simple', 'assets/icons/simple/star.svg',     1, 1, 1,  2),
('line_star',       'star',     '별',     '하트/기호', 'line',   'assets/icons/line/star.svg',       0, 0, 0,  2),
('simple_sparkle',  'sparkle',  '반짝이', '하트/기호', 'simple', 'assets/icons/simple/sparkle.svg',  0, 0, 0,  3),
('line_sparkle',    'sparkle',  '반짝이', '하트/기호', 'line',   'assets/icons/line/sparkle.svg',    0, 0, 0,  3),
('simple_ring',     'ring',     '반지',   '하트/기호', 'simple', 'assets/icons/simple/ring.svg',     1, 0, 0,  4),
('line_ring',       'ring',     '반지',   '하트/기호', 'line',   'assets/icons/line/ring.svg',       0, 0, 0,  4),
('simple_ribbon',   'ribbon',   '리본',   '하트/기호', 'simple', 'assets/icons/simple/ribbon.svg',   0, 0, 0,  5),
('line_ribbon',     'ribbon',   '리본',   '하트/기호', 'line',   'assets/icons/line/ribbon.svg',     0, 0, 0,  5),
('simple_letter',   'letter',   '편지',   '하트/기호', 'simple', 'assets/icons/simple/letter.svg',   0, 0, 0,  6),
('line_letter',     'letter',   '편지',   '하트/기호', 'line',   'assets/icons/line/letter.svg',     0, 0, 0,  6),
('simple_smile',    'smile',    '스마일', '하트/기호', 'simple', 'assets/icons/simple/smile.svg',    0, 1, 0,  7),
('line_smile',      'smile',    '스마일', '하트/기호', 'line',   'assets/icons/line/smile.svg',      0, 0, 0,  7),
('simple_crown',    'crown',    '왕관',   '하트/기호', 'simple', 'assets/icons/simple/crown.svg',    0, 1, 1,  8),
('line_crown',      'crown',    '왕관',   '하트/기호', 'line',   'assets/icons/line/crown.svg',      0, 0, 0,  8),
('simple_infinity', 'infinity', '무한대', '하트/기호', 'simple', 'assets/icons/simple/infinity.svg', 0, 0, 0,  9),
('line_infinity',   'infinity', '무한대', '하트/기호', 'line',   'assets/icons/line/infinity.svg',   0, 0, 0,  9),
('simple_music',    'music',    '음악',   '하트/기호', 'simple', 'assets/icons/simple/music.svg',    0, 0, 1, 10),
('line_music',      'music',    '음악',   '하트/기호', 'line',   'assets/icons/line/music.svg',      0, 0, 0, 10),
-- 2. 기념일/음식 (10종 × Simple/Line)
('simple_cake',        'cake',        '케이크', '기념일/음식', 'simple', 'assets/icons/simple/cake.svg',        1, 0, 0, 11),
('line_cake',          'cake',        '케이크', '기념일/음식', 'line',   'assets/icons/line/cake.svg',          0, 0, 0, 11),
('simple_gift',        'gift',        '선물',   '기념일/음식', 'simple', 'assets/icons/simple/gift.svg',        1, 0, 0, 12),
('line_gift',          'gift',        '선물',   '기념일/음식', 'line',   'assets/icons/line/gift.svg',          0, 0, 0, 12),
('simple_party',       'party',       '파티',   '기념일/음식', 'simple', 'assets/icons/simple/party.svg',       0, 0, 1, 13),
('line_party',         'party',       '파티',   '기념일/음식', 'line',   'assets/icons/line/party.svg',         0, 0, 0, 13),
('simple_balloon',     'balloon',     '풍선',   '기념일/음식', 'simple', 'assets/icons/simple/balloon.svg',     0, 0, 0, 14),
('line_balloon',       'balloon',     '풍선',   '기념일/음식', 'line',   'assets/icons/line/balloon.svg',       0, 0, 0, 14),
('simple_coffee',      'coffee',      '커피',   '기념일/음식', 'simple', 'assets/icons/simple/coffee.svg',      1, 1, 1, 15),
('line_coffee',        'coffee',      '커피',   '기념일/음식', 'line',   'assets/icons/line/coffee.svg',        0, 0, 0, 15),
('simple_baby_bottle', 'baby_bottle', '젖병',   '기념일/음식', 'simple', 'assets/icons/simple/baby_bottle.svg', 1, 0, 0, 16),
('line_baby_bottle',   'baby_bottle', '젖병',   '기념일/음식', 'line',   'assets/icons/line/baby_bottle.svg',   0, 0, 0, 16),
('simple_beer',        'beer',        '모임',   '기념일/음식', 'simple', 'assets/icons/simple/beer.svg',        1, 0, 1, 17),
('line_beer',          'beer',        '모임',   '기념일/음식', 'line',   'assets/icons/line/beer.svg',          0, 0, 0, 17),
('simple_pizza',       'pizza',       '피자',   '기념일/음식', 'simple', 'assets/icons/simple/pizza.svg',       0, 0, 1, 18),
('line_pizza',         'pizza',       '피자',   '기념일/음식', 'line',   'assets/icons/line/pizza.svg',         0, 0, 0, 18),
('simple_strawberry',  'strawberry',  '딸기',   '기념일/음식', 'simple', 'assets/icons/simple/strawberry.svg',  0, 0, 0, 19),
('line_strawberry',    'strawberry',  '딸기',   '기념일/음식', 'line',   'assets/icons/line/strawberry.svg',    0, 0, 0, 19),
('simple_wine',        'wine',        '와인',   '기념일/음식', 'simple', 'assets/icons/simple/wine.svg',        0, 0, 1, 20),
('line_wine',          'wine',        '와인',   '기념일/음식', 'line',   'assets/icons/line/wine.svg',          0, 0, 0, 20),
-- 3. 동물/자연 (26종 × Simple/Line)
('simple_paw',      'paw',      '발바닥', '동물/자연', 'simple', 'assets/icons/simple/paw.svg',      1, 1, 0, 21),
('line_paw',        'paw',      '발바닥', '동물/자연', 'line',   'assets/icons/line/paw.svg',        0, 0, 0, 21),
('simple_dog',      'dog',      '강아지', '동물/자연', 'simple', 'assets/icons/simple/dog.svg',      0, 1, 0, 22),
('line_dog',        'dog',      '강아지', '동물/자연', 'line',   'assets/icons/line/dog.svg',        0, 0, 0, 22),
('simple_cat',      'cat',      '고양이', '동물/자연', 'simple', 'assets/icons/simple/cat.svg',      0, 1, 0, 23),
('line_cat',        'cat',      '고양이', '동물/자연', 'line',   'assets/icons/line/cat.svg',        0, 0, 0, 23),
('simple_bear',     'bear',     '곰돌이', '동물/자연', 'simple', 'assets/icons/simple/bear.svg',     0, 1, 0, 24),
('line_bear',       'bear',     '곰돌이', '동물/자연', 'line',   'assets/icons/line/bear.svg',       0, 0, 0, 24),
('simple_chick',    'chick',    '병아리', '동물/자연', 'simple', 'assets/icons/simple/chick.svg',    0, 1, 0, 25),
('line_chick',      'chick',    '병아리', '동물/자연', 'line',   'assets/icons/line/chick.svg',      0, 0, 0, 25),
('simple_panda',    'panda',    '판다',   '동물/자연', 'simple', 'assets/icons/simple/panda.svg',    0, 0, 0, 26),
('line_panda',      'panda',    '판다',   '동물/자연', 'line',   'assets/icons/line/panda.svg',      0, 0, 0, 26),
('simple_fox',      'fox',      '여우',   '동물/자연', 'simple', 'assets/icons/simple/fox.svg',      0, 0, 0, 27),
('line_fox',        'fox',      '여우',   '동물/자연', 'line',   'assets/icons/line/fox.svg',        0, 0, 0, 27),
('simple_tiger',    'tiger',    '호랑이', '동물/자연', 'simple', 'assets/icons/simple/tiger.svg',    0, 0, 0, 28),
('line_tiger',      'tiger',    '호랑이', '동물/자연', 'line',   'assets/icons/line/tiger.svg',      0, 0, 0, 28),
('simple_hamster',  'hamster',  '햄스터', '동물/자연', 'simple', 'assets/icons/simple/hamster.svg',  0, 0, 0, 29),
('line_hamster',    'hamster',  '햄스터', '동물/자연', 'line',   'assets/icons/line/hamster.svg',    0, 0, 0, 29),
('simple_squirrel', 'squirrel', '다람쥐', '동물/자연', 'simple', 'assets/icons/simple/squirrel.svg', 0, 0, 0, 30),
('line_squirrel',   'squirrel', '다람쥐', '동물/자연', 'line',   'assets/icons/line/squirrel.svg',   0, 0, 0, 30),
('simple_frog',     'frog',     '개구리', '동물/자연', 'simple', 'assets/icons/simple/frog.svg',     0, 0, 0, 31),
('line_frog',       'frog',     '개구리', '동물/자연', 'line',   'assets/icons/line/frog.svg',       0, 0, 0, 31),
('simple_pig',      'pig',      '돼지',   '동물/자연', 'simple', 'assets/icons/simple/pig.svg',      0, 0, 0, 32),
('line_pig',        'pig',      '돼지',   '동물/자연', 'line',   'assets/icons/line/pig.svg',        0, 0, 0, 32),
('simple_monkey',   'monkey',   '원숭이', '동물/자연', 'simple', 'assets/icons/simple/monkey.svg',   0, 0, 0, 33),
('line_monkey',     'monkey',   '원숭이', '동물/자연', 'line',   'assets/icons/line/monkey.svg',     0, 0, 0, 33),
('simple_deer',     'deer',     '사슴',   '동물/자연', 'simple', 'assets/icons/simple/deer.svg',     0, 0, 0, 34),
('line_deer',       'deer',     '사슴',   '동물/자연', 'line',   'assets/icons/line/deer.svg',       0, 0, 0, 34),
('simple_penguin',  'penguin',  '펭귄',   '동물/자연', 'simple', 'assets/icons/simple/penguin.svg',  0, 0, 0, 35),
('line_penguin',    'penguin',  '펭귄',   '동물/자연', 'line',   'assets/icons/line/penguin.svg',    0, 0, 0, 35),
('simple_koala',    'koala',    '코알라', '동물/자연', 'simple', 'assets/icons/simple/koala.svg',    0, 0, 0, 36),
('line_koala',      'koala',    '코알라', '동물/자연', 'line',   'assets/icons/line/koala.svg',      0, 0, 0, 36),
('simple_dolphin',  'dolphin',  '돌고래', '동물/자연', 'simple', 'assets/icons/simple/dolphin.svg',  0, 0, 0, 37),
('line_dolphin',    'dolphin',  '돌고래', '동물/자연', 'line',   'assets/icons/line/dolphin.svg',    0, 0, 0, 37),
('simple_duck',     'duck',     '오리',   '동물/자연', 'simple', 'assets/icons/simple/duck.svg',     0, 0, 0, 38),
('line_duck',       'duck',     '오리',   '동물/자연', 'line',   'assets/icons/line/duck.svg',       0, 0, 0, 38),
('simple_rabbit',   'rabbit',   '토끼',   '동물/자연', 'simple', 'assets/icons/simple/rabbit.svg',   0, 0, 0, 39),
('line_rabbit',     'rabbit',   '토끼',   '동물/자연', 'line',   'assets/icons/line/rabbit.svg',     0, 0, 0, 39),
('simple_lion',     'lion',     '사자',   '동물/자연', 'simple', 'assets/icons/simple/lion.svg',     0, 0, 0, 40),
('line_lion',       'lion',     '사자',   '동물/자연', 'line',   'assets/icons/line/lion.svg',       0, 0, 0, 40),
('simple_owl',      'owl',      '부엉이', '동물/자연', 'simple', 'assets/icons/simple/owl.svg',      0, 0, 0, 41),
('line_owl',        'owl',      '부엉이', '동물/자연', 'line',   'assets/icons/line/owl.svg',        0, 0, 0, 41),
('simple_flower',   'flower',   '꽃',     '동물/자연', 'simple', 'assets/icons/simple/flower.svg',   0, 1, 0, 42),
('line_flower',     'flower',   '꽃',     '동물/자연', 'line',   'assets/icons/line/flower.svg',     0, 0, 0, 42),
('simple_clover',   'clover',   '클로버', '동물/자연', 'simple', 'assets/icons/simple/clover.svg',   0, 1, 1, 43),
('line_clover',     'clover',   '클로버', '동물/자연', 'line',   'assets/icons/line/clover.svg',     0, 0, 0, 43),
('simple_sprout',   'sprout',   '새싹',   '동물/자연', 'simple', 'assets/icons/simple/sprout.svg',   0, 0, 0, 44),
('line_sprout',     'sprout',   '새싹',   '동물/자연', 'line',   'assets/icons/line/sprout.svg',     0, 0, 0, 44),
('simple_sun',      'sun',      '태양',   '동물/자연', 'simple', 'assets/icons/simple/sun.svg',      0, 0, 0, 45),
('line_sun',        'sun',      '태양',   '동물/자연', 'line',   'assets/icons/line/sun.svg',        0, 0, 0, 45),
('simple_moon',     'moon',     '달',     '동물/자연', 'simple', 'assets/icons/simple/moon.svg',     0, 0, 0, 46),
('line_moon',       'moon',     '달',     '동물/자연', 'line',   'assets/icons/line/moon.svg',       0, 0, 0, 46),
-- 4. 목표/시험 (10종 × Simple/Line)
('simple_book',       'book',       '책',     '목표/시험', 'simple', 'assets/icons/simple/book.svg',       1, 0, 1, 47),
('line_book',         'book',       '책',     '목표/시험', 'line',   'assets/icons/line/book.svg',         0, 0, 0, 47),
('simple_pencil',     'pencil',     '연필',   '목표/시험', 'simple', 'assets/icons/simple/pencil.svg',     0, 0, 0, 48),
('line_pencil',       'pencil',     '연필',   '목표/시험', 'line',   'assets/icons/line/pencil.svg',       0, 0, 0, 48),
('simple_graduation', 'graduation', '학사모', '목표/시험', 'simple', 'assets/icons/simple/graduation.svg', 0, 0, 0, 49),
('line_graduation',   'graduation', '학사모', '목표/시험', 'line',   'assets/icons/line/graduation.svg',   0, 0, 0, 49),
('simple_target',     'target',     '목표',   '목표/시험', 'simple', 'assets/icons/simple/target.svg',     0, 0, 0, 50),
('line_target',       'target',     '목표',   '목표/시험', 'line',   'assets/icons/line/target.svg',       0, 0, 0, 50),
('simple_calendar',   'calendar',   '달력',   '목표/시험', 'simple', 'assets/icons/simple/calendar.svg',   0, 0, 0, 51),
('line_calendar',     'calendar',   '달력',   '목표/시험', 'line',   'assets/icons/line/calendar.svg',     0, 0, 0, 51),
('simple_airplane',   'airplane',   '비행기', '목표/시험', 'simple', 'assets/icons/simple/airplane.svg',   1, 0, 1, 52),
('line_airplane',     'airplane',   '비행기', '목표/시험', 'line',   'assets/icons/line/airplane.svg',     0, 0, 0, 52),
('simple_suitcase',   'suitcase',   '캐리어', '목표/시험', 'simple', 'assets/icons/simple/suitcase.svg',   0, 0, 0, 53),
('line_suitcase',     'suitcase',   '캐리어', '목표/시험', 'line',   'assets/icons/line/suitcase.svg',     0, 0, 0, 53),
('simple_laptop',     'laptop',     '노트북', '목표/시험', 'simple', 'assets/icons/simple/laptop.svg',     0, 0, 0, 54),
('line_laptop',       'laptop',     '노트북', '목표/시험', 'line',   'assets/icons/line/laptop.svg',       0, 0, 0, 54),
('simple_palette',    'palette',    '팔레트', '목표/시험', 'simple', 'assets/icons/simple/palette.svg',    1, 0, 0, 55),
('line_palette',      'palette',    '팔레트', '목표/시험', 'line',   'assets/icons/line/palette.svg',      0, 0, 0, 55),
('simple_medal',      'medal',      '메달',   '목표/시험', 'simple', 'assets/icons/simple/medal.svg',      0, 0, 0, 56),
('line_medal',        'medal',      '메달',   '목표/시험', 'line',   'assets/icons/line/medal.svg',        0, 0, 0, 56);

-- ----------------------------------------------------------------------------
-- 3.1.3 전역 컬러 팔레트 104종 (preset_color_palettes)
-- ----------------------------------------------------------------------------
INSERT INTO `preset_color_palettes` (`palette_type`, `group_name`, `color_name`, `hex_code`, `sort_order`) VALUES
-- 무료 프리셋 7종 (kFreeColorPresets)
('free_7', '무료프리셋', '레드',   '#EF4444', 1),
('free_7', '무료프리셋', '오렌지', '#F97316', 2),
('free_7', '무료프리셋', '옐로우', '#EAB308', 3),
('free_7', '무료프리셋', '그린',   '#22C55E', 4),
('free_7', '무료프리셋', '블루',   '#3B82F6', 5),
('free_7', '무료프리셋', '퍼플',   '#A855F7', 6),
('free_7', '무료프리셋', '핑크',   '#EC4899', 7),
-- 모임 1인1색 50종 파스텔 팔레트 (kPreset50PastelColors)
('room_pastel_50', '파스텔50', NULL, '#FFD1DC',  1), ('room_pastel_50', '파스텔50', NULL, '#FFE4E1',  2),
('room_pastel_50', '파스텔50', NULL, '#FFD8BE',  3), ('room_pastel_50', '파스텔50', NULL, '#FFE5D9',  4),
('room_pastel_50', '파스텔50', NULL, '#FFF1E6',  5), ('room_pastel_50', '파스텔50', NULL, '#FDE2E4',  6),
('room_pastel_50', '파스텔50', NULL, '#FAD2E1',  7), ('room_pastel_50', '파스텔50', NULL, '#E2ECE9',  8),
('room_pastel_50', '파스텔50', NULL, '#BEE1E6',  9), ('room_pastel_50', '파스텔50', NULL, '#DFE7FD', 10),
('room_pastel_50', '파스텔50', NULL, '#CDDAFD', 11), ('room_pastel_50', '파스텔50', NULL, '#C5D3E8', 12),
('room_pastel_50', '파스텔50', NULL, '#D0F4DE', 13), ('room_pastel_50', '파스텔50', NULL, '#A9DEF9', 14),
('room_pastel_50', '파스텔50', NULL, '#E4C1F9', 15), ('room_pastel_50', '파스텔50', NULL, '#F3C4FB', 16),
('room_pastel_50', '파스텔50', NULL, '#FFDFD3', 17), ('room_pastel_50', '파스텔50', NULL, '#E8DFF5', 18),
('room_pastel_50', '파스텔50', NULL, '#FCF6BD', 19), ('room_pastel_50', '파스텔50', NULL, '#D0F0C0', 20),
('room_pastel_50', '파스텔50', NULL, '#B5EAD7', 21), ('room_pastel_50', '파스텔50', NULL, '#C7CEEA', 22),
('room_pastel_50', '파스텔50', NULL, '#FFDAC1', 23), ('room_pastel_50', '파스텔50', NULL, '#FFB7B2', 24),
('room_pastel_50', '파스텔50', NULL, '#E2F0CB', 25), ('room_pastel_50', '파스텔50', NULL, '#B5E2FA', 26),
('room_pastel_50', '파스텔50', NULL, '#EDC9FF', 27), ('room_pastel_50', '파스텔50', NULL, '#F9F871', 28),
('room_pastel_50', '파스텔50', NULL, '#98D8AA', 29), ('room_pastel_50', '파스텔50', NULL, '#F7D060', 30),
('room_pastel_50', '파스텔50', NULL, '#FF6B6B', 31), ('room_pastel_50', '파스텔50', NULL, '#4D96FF', 32),
('room_pastel_50', '파스텔50', NULL, '#6BCB77', 33), ('room_pastel_50', '파스텔50', NULL, '#FFD93D', 34),
('room_pastel_50', '파스텔50', NULL, '#F47C7C', 35), ('room_pastel_50', '파스텔50', NULL, '#F4ABC4', 36),
('room_pastel_50', '파스텔50', NULL, '#59CE8F', 37), ('room_pastel_50', '파스텔50', NULL, '#E1AEFF', 38),
('room_pastel_50', '파스텔50', NULL, '#FFBD80', 39), ('room_pastel_50', '파스텔50', NULL, '#A8D1D1', 40),
('room_pastel_50', '파스텔50', NULL, '#9EA1D4', 41), ('room_pastel_50', '파스텔50', NULL, '#FD8A8A', 42),
('room_pastel_50', '파스텔50', NULL, '#F1F7B5', 43), ('room_pastel_50', '파스텔50', NULL, '#A8ECE7', 44),
('room_pastel_50', '파스텔50', NULL, '#8062D6', 45), ('room_pastel_50', '파스텔50', NULL, '#9288F8', 46),
('room_pastel_50', '파스텔50', NULL, '#FFB4B4', 47), ('room_pastel_50', '파스텔50', NULL, '#FFDEB4', 48),
('room_pastel_50', '파스텔50', NULL, '#FFF9CA', 49), ('room_pastel_50', '파스텔50', NULL, '#B5F1CC', 50),
-- 타임트리 스타일 6대 테마 팔레트 36종 (kThemedColorPaletteGroups)
('themed_group', '기본',   NULL, '#FF4B63', 1), ('themed_group', '기본',   NULL, '#E83A78', 2),
('themed_group', '기본',   NULL, '#F7931E', 3), ('themed_group', '기본',   NULL, '#39B54A', 4),
('themed_group', '기본',   NULL, '#29ABE2', 5), ('themed_group', '기본',   NULL, '#9E7DDE', 6),
('themed_group', '단순',   NULL, '#FF4D4F', 1), ('themed_group', '단순',   NULL, '#FADB14', 2),
('themed_group', '단순',   NULL, '#73D13D', 3), ('themed_group', '단순',   NULL, '#5CDBD3', 4),
('themed_group', '단순',   NULL, '#4096FF', 5), ('themed_group', '단순',   NULL, '#B37FEB', 6),
('themed_group', '화려한', NULL, '#FF8585', 1), ('themed_group', '화려한', NULL, '#FF85A2', 2),
('themed_group', '화려한', NULL, '#FFB973', 3), ('themed_group', '화려한', NULL, '#8EC5FC', 4),
('themed_group', '화려한', NULL, '#6EE7B7', 5), ('themed_group', '화려한', NULL, '#D4BBFC', 6),
('themed_group', '파스텔', NULL, '#FFD1D5', 1), ('themed_group', '파스텔', NULL, '#FAD4F0', 2),
('themed_group', '파스텔', NULL, '#FFE09E', 3), ('themed_group', '파스텔', NULL, '#BAFFC9', 4),
('themed_group', '파스텔', NULL, '#BAE1FF', 5), ('themed_group', '파스텔', NULL, '#E8D7FF', 6),
('themed_group', '시원한', NULL, '#2B6CB0', 1), ('themed_group', '시원한', NULL, '#5A89A8', 2),
('themed_group', '시원한', NULL, '#8FA8B8', 3), ('themed_group', '시원한', NULL, '#6E85B7', 4),
('themed_group', '시원한', NULL, '#94A3B8', 5), ('themed_group', '시원한', NULL, '#B4B4C7', 6),
('themed_group', '세련된', NULL, '#8E3A4E', 1), ('themed_group', '세련된', NULL, '#9C7A5B', 2),
('themed_group', '세련된', NULL, '#7A688A', 3), ('themed_group', '세련된', NULL, '#7D7D7D', 4),
('themed_group', '세련된', NULL, '#4E6274', 5), ('themed_group', '세련된', NULL, '#1F2429', 6),
-- 루틴 컬러 프리셋 6종
('routine', '루틴', '블루',   '#DBEAFE', 1), ('routine', '루틴', '옐로우', '#FEF08A', 2),
('routine', '루틴', '민트',   '#DCFCE7', 3), ('routine', '루틴', '핑크',   '#FCE7F3', 4),
('routine', '루틴', '라벤더', '#F3E8FF', 5), ('routine', '루틴', '살구',   '#FFEDD5', 6),
-- Y2K 마스킹 테이프 컬러 5종
('y2k_tape', '테이프', '스트로베리 핑크', '#FFE4E6', 1),
('y2k_tape', '테이프', '바닐라 옐로우',   '#FEF3C7', 2),
('y2k_tape', '테이프', '라벤더 퍼플',     '#F3E8FF', 3),
('y2k_tape', '테이프', '민트 그린',       '#D1FAE5', 4),
('y2k_tape', '테이프', '스카이 블루',     '#E0F2FE', 5);

-- ----------------------------------------------------------------------------
-- 3.1.4 Y2K 스킨 테마 프리셋 6종 (preset_skin_themes)
-- ----------------------------------------------------------------------------
INSERT INTO `preset_skin_themes`
(`id`, `name`, `background_color`, `pattern_type`, `pattern_color`, `pattern_opacity`, `border_style`, `border_color`, `border_width`, `border_radius`, `accent_emoji`, `text_color`, `sort_order`)
VALUES
('cyber_pink_2000',       '사이버 핑크 2000',    '#FFE8F0', 'dot',              '#FFFFFF', 0.35, 'solid',          '#FF85A2', 2.0, 18.0, '💖', '#9C1A45', 1),
('windows_pixel_classic', '윈도우 픽셀 클래식',  '#C5CBD9', 'none',             '#FFFFFF', 0.20, 'window98_bevel', '#808080', 3.0,  0.0, '💻', '#000080', 2),
('milk_yellow_diary',     '밀크 옐로우 다이어리','#FFF9E6', 'grid',             '#E6D5AC', 0.35, 'dashed',         '#8C6D52', 1.8, 14.0, '📖', '#5D4037', 3),
('mint_soda_retro',       '민트 소다 레트로',    '#E0F7F6', 'pixel_heart',      '#80CBC4', 0.30, 'retro_double',   '#00897B', 3.0, 18.0, '🫧', '#004D40', 4),
('clean_minimal',         '클린 미니멀',         '#F8FAFC', 'none',             '#CBD5E1', 0.15, 'none',           '#E2E8F0', 0.0, 20.0, '✨', '#1E293B', 5),
('stripe_retro',          '스트라이프 레트로',   '#FFF0F5', 'diagonal_stripes', '#F8BBD0', 0.28, 'dotted',         '#EC407A', 2.0, 16.0, '🎀', '#880E4F', 6);

-- ----------------------------------------------------------------------------
-- 3.1.5 칩 캘린더 테마 프리셋 5종 (preset_calendar_themes)
-- ----------------------------------------------------------------------------
INSERT INTO `preset_calendar_themes`
(`name`, `accent_color_hex`, `selected_bg_color_hex`, `selected_border_hex`, `sort_order`)
VALUES
('포테이토 칩', '#D99B26', '#FFF8E6', '#F2C97D', 1),
('심플 블루',   '#476A92', '#EFF6FF', '#93C5FD', 2),
('소프트 핑크', '#E86A82', '#FFF1F2', '#FDA4AF', 3),
('세이지 그린', '#3E8E63', '#ECFDF5', '#6EE7B7', 4),
('라벤더',      '#7C5CBF', '#F5F3FF', '#C4B5FD', 5);

-- ----------------------------------------------------------------------------
-- 3.1.6 대한민국 고정 양력 공휴일(8일) · 닉네임 금칙어(15개) · 법적 약관(3종)
-- ----------------------------------------------------------------------------
INSERT INTO `preset_korean_holidays` (`month_day`, `holiday_name`, `is_solar`) VALUES
('01-01', '신정',     1),
('03-01', '삼일절',   1),
('05-05', '어린이날', 1),
('06-06', '현충일',   1),
('08-15', '광복절',   1),
('10-03', '개천절',   1),
('10-09', '한글날',   1),
('12-25', '성탄절',   1);

INSERT INTO `preset_forbidden_nicknames` (`token`, `reason`) VALUES
('운영자', 'RESERVED'), ('관리자', 'RESERVED'), ('admin', 'RESERVED'),
('administrator', 'RESERVED'), ('root', 'RESERVED'),
('시발', 'PROFANITY'), ('씨발', 'PROFANITY'), ('병신', 'PROFANITY'),
('개새끼', 'PROFANITY'), ('미친', 'PROFANITY'), ('존나', 'PROFANITY'),
('야동', 'ADULT'), ('섹스', 'ADULT'), ('성인', 'ADULT'), ('음란', 'ADULT');

INSERT INTO `preset_legal_documents` (`doc_type`, `version`, `title`, `body`, `is_required`) VALUES
('SERVICE_TERMS', '1.0', '서비스 이용약관 (필수)',
 '제1조 (목적)\n본 약관은 하루칩(HaruChip)이 제공하는 D-Day 관리, 캘린더, 모임 일정 조율 및 부가 서비스의 이용 조건과 절차, 회사와 이용자의 권리·의무 및 책임 사항을 규정함을 목적으로 합니다.\n\n제2조 (서비스의 제공 및 변경)\n1. 회사는 이용자에게 개인 기념일·카테고리 관리, 통합 칩 캘린더, 배틀태그 기반 친구 연결 및 모임 공유 캘린더 기능을 제공합니다.\n2. 회사는 서비스 품질 향상을 위해 기능의 일부를 개선하거나 변경할 수 있으며, 중요한 변경 사항은 앱 내 공지를 통해 사전 안내합니다.\n\n제3조 (이용자의 의무)\n1. 이용자는 타인의 개인정보를 도용하거나 운영자 사칭, 욕설·비방 등 건전한 서비스 이용을 저해하는 행위를 하여서는 안 됩니다.\n2. 이용자가 등록한 일정·사진·메모 등 콘텐츠에 대한 책임은 해당 이용자에게 있습니다.\n\n제4조 (계정 해지 및 데이터 삭제)\n이용자는 언제든지 앱 내 설정 메뉴를 통해 서비스 이용 계약을 해지(회원 탈퇴)할 수 있으며, 관계 법령상 보존 의무가 있는 경우를 제외하고 즉시 파기됩니다.', 1),
('PRIVACY_POLICY', '1.0', '개인정보 수집 및 이용 동의 (필수)',
 '하루칩(HaruChip)은 「개인정보 보호법」에 따라 서비스 제공을 위해 아래와 같이 개인정보를 수집·이용합니다.\n\n1. 수집 항목\n- 필수: 회원 식별자(UID), 닉네임 및 배틀태그(#TAG), 소셜 로그인 이메일(구글/애플 연동 시)\n- 선택: 프로필 사진, 카테고리별 D-Day·기념일·일정·메모 데이터, 외부 캘린더 연동 토큰(OAuth 동의 시)\n\n2. 수집 및 이용 목적\n- 회원 식별, 배틀태그 기반 친구 검색·연결 및 1:1/모임 일정 실시간 동기화\n- D-Day 알림 발송, 고객 문의 대응 및 부정 이용 방지\n\n3. 보유 및 이용 기간\n- 회원 탈퇴 시까지 보유하며, 탈퇴 요청 시 지체 없이 파기합니다.\n- 단, 관계 법령에 의해 보존이 필요한 경우 해당 법령에서 정한 기간 동안 보관합니다.\n\n4. 동의 거부 권리 및 불이익\n이용자는 개인정보 수집·이용에 대한 동의를 거부할 수 있으나, 필수 항목 미동의 시 하루칩 서비스 가입 및 이용이 제한됩니다.', 1),
('MARKETING_CONSENT', '1.0', '혜택 및 마케팅 정보 수신 동의 (선택)',
 '하루칩(HaruChip)에서 제공하는 신규 기능 안내, 시즌 이벤트, 맞춤형 혜택 정보를 앱 푸시 알림·문자·카카오톡 채널을 통해 받아보실 수 있습니다.\n\n1. 수집 및 이용 항목: 회원 식별자(UID), 푸시 알림 토큰, 마케팅 수신 동의 일시\n2. 이용 목적: 신규 업데이트, 프로모션 및 맞춤형 이벤트 정보 안내 (야간 21시~08시 발송 제한)\n3. 보유 기간: 동의 철회 또는 회원 탈퇴 시까지\n\n※ 본 동의는 선택 사항이며, 동의하지 않아도 하루칩의 모든 핵심 기능을 정상적으로 이용하실 수 있습니다. 동의 후에도 [프로필 & 설정]에서 언제든지 철회할 수 있습니다.', 0);
```

---

### 3.2 시험/자격증 공식 공시 일정 DB (16개 시험 · 35개 회차 · 122개 단계)

```sql
-- 출처: lib/features/categories/data/official_exam_database.dart
INSERT INTO `preset_official_exams`
(`id`, `group_category`, `title`, `description`, `color_hex`, `exam_type`, `default_checklist_json`, `sort_order`)
VALUES
('preset-toeic',         '어학/상시',     '토익 (TOEIC)',                               'YBM 한국TOEIC위원회 주관 전국 정기 시험 (일요일 오전 09:20)',                           '#2563EB', 'qualification', '["신분증 (주민등록증/운전면허증/여권)","연필(2B)","지우개","아날로그 손목시계"]', 1),
('preset-toefl',         '어학/상시',     '토플 (TOEFL iBT)',                           'ETS 주관 전 세계 인정 공인 영어능력평가 시험 (시험 4~8일 후 성적 확인)',                 '#0284C7', 'qualification', '["유효한 여권 (필수)","등록 확인서","간식 및 음료 (쉬는시간용)"]',               2),
('preset-tos',           '어학/상시',     '토익스피킹 (TOEIC Speaking / 토스)',         'YBM 주관 공인 영어 말하기 시험 (주말 정기 시행, 시험 5일 후 성적 발표)',                 '#0891B2', 'qualification', '["규정 신분증 (주민등록증/운전면허증/여권)"]',                                   3),
('preset-opic',          '어학/상시',     '오픽 (OPIc 영어/외국어 말하기)',             'ACTFL 공인 영어 말하기 평가 (시험일 3~5일 후 빠른 성적 발표)',                           '#059669', 'qualification', '["규정 신분증 (필수 지참)"]',                                                   4),
('preset-comhwal',       '어학/상시',     '컴퓨터활용능력 1급/2급 (대한상공회의소)',    '상시 시험 개설 (필기 익일 발표, 실기 2주 뒤 금요일 발표)',                               '#0284C7', 'qualification', '["신분증","수험표","필기도구"]',                                                 5),
('preset-history',       '어학/상시',     '한국사능력검정시험 (한능검)',                '국사편찬위원회 주관 공인 자격 평가 (심화/기본)',                                         '#B45309', 'qualification', '["수험표","규정 신분증","컴퓨터용 수성사인펜","수정테이프"]',                    6),
('preset-qnet-cs',       '국가기술자격',  '정보처리기사 (Q-Net 정기 기사)',             '한국산업인력공단 정기 국가기술자격 필기·실기 시험 일정',                                 '#6366F1', 'qualification', '["신분증","수험표","검정색 필기도구(볼펜)","컴퓨터용 싸인펜","수정테이프"]',      7),
('preset-qnet-cs-ind',   '국가기술자격',  '정보처리산업기사 (Q-Net 정기 산업기사)',     '한국산업인력공단 IT 개발 및 인프라 실무 국가기술자격 시험 일정',                         '#3B82F6', 'qualification', '["신분증","수험표","검정색 볼펜","컴퓨터용 사인펜"]',                            8),
('preset-realtor',       '국가기술자격',  '공인중개사 (한국산업인력공단)',              '부동산 중개 전문자격증 1차·2차 시험 일정 (연 1회 시행)',                                 '#047857', 'qualification', '["수험표","신분증","컴퓨터용 싸인펜","수정테이프","단기 계산기"]',               9),
('preset-qnet-elec',     '국가기술자격',  '전기기사 (Q-Net 정기 기사)',                 '한국산업인력공단 전기분야 핵심 국가기술자격',                                           '#D97706', 'qualification', '["신분증","수험표","공학용 계산기(기종 확인)","검정 볼펜"]',                    10),
('preset-gov-9',         '공무원/공기업', '국가직 9급 공무원 공채',                     '인사혁신처 사이버국가고시센터 주관 공개경쟁채용시험',                                   '#0891B2', 'qualification', '["응시표","규정 신분증","컴퓨터용 흑색 사인펜","수정테이프"]',                  11),
('preset-local-9',       '공무원/공기업', '지방직 9급 공무원 공채',                     '지자체별 지방공무원 공개경쟁임용 필기/면접 시험',                                       '#0D9488', 'qualification', '["응시표","규정 신분증","컴퓨터용 사인펜","수정테이프"]',                       12),
('preset-public-corp',   '공무원/공기업', '주요 공기업 채용 (NCS & 직무시험)',          '공기업/공공기관 블라인드 채용 통합 5단계 (서류 -> NCS 필기 -> 전공 -> 면접 -> 최종)',   '#1D4ED8', 'qualification', '["수험표","규정 신분증","컴퓨터용 사인펜","수정테이프","필기도구"]',            13),
('preset-suneung',       '입시/수능',     '2027학년도 대학수학능력시험 (수능)',         '한국교육과정평가원 주관 2027학년도 대입 수능 (11월 셋째 주 목요일)',                     '#DC2626', 'qualification', '["수험표","신분증","컴퓨터용 사인펜","수정테이프","샤프심(0.5mm)","도시락/물"]', 14),
('preset-school-midterm','학교시험',      '2학기 중간고사 (타임테이블 템플릿)',         '중·고·대학교 중간고사 과목별 날짜 & 교시 타임테이블',                                    '#6366F1', 'midterm',       '["학생증/신분증","컴퓨터용 싸인펜","수정테이프","계산기","필기도구"]',          15),
('preset-school-final',  '학교시험',      '2학기 기말고사 (타임테이블 템플릿)',         '학기말 총정리 기말고사 과목별 타임테이블',                                               '#6366F1', 'finalExam',     '["학생증/신분증","컴퓨터용 싸인펜","수정테이프","필기도구"]',                   16);

-- 공식 시험 연간 회차 (25건)
INSERT INTO `preset_official_exam_rounds`
(`id`, `exam_preset_id`, `round_name`, `exam_year`, `registration_start_date`, `registration_end_date`, `exam_date`, `result_date`, `sort_order`)
VALUES
( 1, 'preset-toeic',          '제538회 (2026.09.27)',                 2026, '2026-08-10', '2026-09-21', '2026-09-27', '2026-10-07', 1),
( 2, 'preset-toeic',          '제539회 (2026.10.25)',                 2026, '2026-09-07', '2026-10-19', '2026-10-25', '2026-11-04', 2),
( 3, 'preset-toeic',          '제540회 (2026.11.29)',                 2026, '2026-10-12', '2026-11-23', '2026-11-29', '2026-12-09', 3),
( 4, 'preset-toeic',          '제541회 (2026.12.13)',                 2026, '2026-10-26', '2026-12-07', '2026-12-13', '2026-12-23', 4),
( 5, 'preset-toefl',          '2026년 11월 정기시험 (2026.11.21)',    2026, '2026-10-01', '2026-11-17', '2026-11-21', '2026-11-27', 1),
( 6, 'preset-toefl',          '2026년 12월 정기시험 (2026.12.19)',    2026, '2026-11-01', '2026-12-15', '2026-12-19', '2026-12-25', 2),
( 7, 'preset-toefl',          '2027년 1월 정기시험 (2027.01.16)',     2027, '2026-12-01', '2027-01-12', '2027-01-16', '2027-01-22', 3),
( 8, 'preset-tos',            '11월 4주차 (2026.11.28 토)',           2026, '2026-11-01', '2026-11-27', '2026-11-28', '2026-12-03', 1),
( 9, 'preset-tos',            '12월 2주차 (2026.12.12 토)',           2026, '2026-11-15', '2026-12-11', '2026-12-12', '2026-12-17', 2),
(10, 'preset-tos',            '2027년 1월 2주차 (2027.01.09 토)',     2027, '2026-12-15', '2027-01-08', '2027-01-09', '2027-01-14', 3),
(11, 'preset-opic',           '10월 정기 회차 (상시)',                2026, '2026-10-01', '2026-10-15', '2026-10-17', '2026-10-22', 1),
(12, 'preset-opic',           '11월 정기 회차 (상시)',                2026, '2026-11-01', '2026-11-12', '2026-11-14', '2026-11-19', 2),
(13, 'preset-comhwal',        '2026 상시 1차 (필기/실기)',            2026, '2026-10-01', '2026-10-16', '2026-10-20', '2026-12-04', 1),
(14, 'preset-history',        '제74회 한능검 (2026.10.18)',           2026, '2026-09-08', '2026-09-15', '2026-10-18', '2026-10-30', 1),
(15, 'preset-history',        '제75회 한능검 (2026.12.06)',           2026, '2026-11-03', '2026-11-10', '2026-12-06', '2026-12-18', 2),
(16, 'preset-history',        '제76회 한능검 (2027.02.14)',           2027, '2027-01-12', '2027-01-19', '2027-02-14', '2027-02-27', 3),
(17, 'preset-qnet-cs',        '2026년 정기 기사 2회차',               2026, '2026-04-15', '2026-04-18', '2026-05-10', '2026-09-04', 1),
(18, 'preset-qnet-cs',        '2026년 정기 기사 3회차',               2026, '2026-06-18', '2026-06-21', '2026-07-12', '2026-12-11', 2),
(19, 'preset-qnet-cs',        '2027년 정기 기사 1회차',               2027, '2027-01-18', '2027-01-21', '2027-02-15', '2027-06-18', 3),
(20, 'preset-qnet-cs-ind',    '2026년 정기 산업기사 3회차',           2026, '2026-09-10', '2026-09-13', '2026-10-19', '2026-12-11', 1),
(21, 'preset-qnet-cs-ind',    '2027년 정기 산업기사 1회차',           2027, '2027-01-18', '2027-01-21', '2027-02-15', '2027-06-18', 2),
(22, 'preset-realtor',        '제37회 공인중개사 (2026년)',           2026, '2026-08-10', '2026-08-14', '2026-10-31', '2026-11-30', 1),
(23, 'preset-realtor',        '제38회 공인중개사 (2027년)',           2027, '2027-08-09', '2027-08-13', '2027-10-30', '2027-12-01', 2),
(24, 'preset-qnet-elec',      '2026년 정기 기사 3회차',               2026, '2026-06-18', '2026-06-21', '2026-07-15', '2026-12-11', 1),
(25, 'preset-gov-9',          '2026년도 국가직 9급 공채',             2026, '2026-01-18', '2026-01-22', '2026-03-28', '2026-06-20', 1),
(26, 'preset-gov-9',          '2027년도 국가직 9급 공채',             2027, '2027-01-18', '2027-01-22', '2027-03-27', '2027-06-18', 2),
(27, 'preset-local-9',        '2026년도 지방직 9급 공채',             2026, '2026-03-25', '2026-03-29', '2026-06-20', '2026-09-10', 1),
(28, 'preset-local-9',        '2027년도 지방직 9급 공채',             2027, '2027-03-22', '2027-03-26', '2027-06-19', '2027-09-08', 2),
(29, 'preset-public-corp',    '2026년 하반기 통합 공채',              2026, '2026-10-15', '2026-10-28', '2026-11-21', '2026-12-24', 1),
(30, 'preset-public-corp',    '2027년 상반기 통합 공채',              2027, '2027-03-10', '2027-03-24', '2027-04-17', '2027-05-28', 2),
(31, 'preset-suneung',        '2027학년도 수능 본시험',               2026, '2026-08-20', '2026-09-04', '2026-11-19', '2026-12-08', 1),
(32, 'preset-suneung',        '2026년 9월 평가원 모의평가',           2026, '2026-06-22', '2026-07-02', '2026-09-02', '2026-09-30', 2),
(33, 'preset-school-midterm', '2학기 중간고사 (3일간)',               2026, NULL,         NULL,         '2026-10-19', '2026-10-23', 1),
(34, 'preset-school-final',   '2학기 기말고사 (4일간)',               2026, NULL,         NULL,         '2026-12-14', '2026-12-24', 1);

-- 공식 시험 회차별 세부 단계 전수 (120건)
INSERT INTO `preset_official_exam_stages`
(`id`, `round_id`, `stage_type`, `name`, `start_date`, `end_date`, `test_time`, `location`, `checklist_json`, `sort_order`)
VALUES
-- TOEIC 538~541
('toeic-538-1',  1, 'application',   '원서 접수 마감',             '2026-08-10', '2026-09-21', '마감일 12:00까지', NULL, NULL, 1),
('toeic-538-2',  1, 'writtenTest',   '토익 정기시험일',            '2026-09-27', NULL,         '09:20 입실완료 (09:50~12:10 시험)', NULL, '["규정 신분증","연필 및 지우개","아날로그 시계"]', 2),
('toeic-538-3',  1, 'writtenResult', '성적 발표일',                '2026-10-07', NULL,         '낮 12:00 발표', NULL, NULL, 3),
('toeic-539-1',  2, 'application',   '원서 접수 마감',             '2026-09-07', '2026-10-19', '마감일 12:00까지', NULL, NULL, 1),
('toeic-539-2',  2, 'writtenTest',   '토익 정기시험일',            '2026-10-25', NULL,         '09:20 입실완료 (09:50~12:10 시험)', NULL, '["규정 신분증","연필 및 지우개","아날로그 시계"]', 2),
('toeic-539-3',  2, 'writtenResult', '성적 발표일',                '2026-11-04', NULL,         '낮 12:00 발표', NULL, NULL, 3),
('toeic-540-1',  3, 'application',   '원서 접수 마감',             '2026-10-12', '2026-11-23', '마감일 12:00까지', NULL, NULL, 1),
('toeic-540-2',  3, 'writtenTest',   '토익 정기시험일',            '2026-11-29', NULL,         '09:20 입실완료 (09:50~12:10 시험)', NULL, '["규정 신분증","연필 및 지우개","아날로그 시계"]', 2),
('toeic-540-3',  3, 'writtenResult', '성적 발표일',                '2026-12-09', NULL,         '낮 12:00 발표', NULL, NULL, 3),
('toeic-541-1',  4, 'application',   '원서 접수 마감',             '2026-10-26', '2026-12-07', '마감일 12:00까지', NULL, NULL, 1),
('toeic-541-2',  4, 'writtenTest',   '토익 정기시험일',            '2026-12-13', NULL,         '09:20 입실완료', NULL, NULL, 2),
('toeic-541-3',  4, 'writtenResult', '성적 발표일',                '2026-12-23', NULL,         '낮 12:00 발표', NULL, NULL, 3),
-- TOEFL
('toefl-2611-1', 5, 'application',   '원서 접수 마감',             '2026-10-01', '2026-11-17', '정규등록 마감 (시험 4일전)', NULL, NULL, 1),
('toefl-2611-2', 5, 'writtenTest',   '토플 본시험 (센터/Home)',    '2026-11-21', NULL,         '08:30 입실완료 (09:00~11:00 시험)', NULL, NULL, 2),
('toefl-2611-3', 5, 'writtenResult', '온라인 성적 발표일',         '2026-11-27', NULL,         '오전 중 ETS 계정 공시', NULL, NULL, 3),
('toefl-2612-1', 6, 'application',   '원서 접수 마감',             '2026-11-01', '2026-12-15', NULL, NULL, NULL, 1),
('toefl-2612-2', 6, 'writtenTest',   '토플 본시험',                '2026-12-19', NULL,         '08:30 입실완료', NULL, NULL, 2),
('toefl-2612-3', 6, 'writtenResult', '온라인 성적 발표일',         '2026-12-25', NULL,         NULL, NULL, NULL, 3),
('toefl-2701-1', 7, 'application',   '원서 접수 마감',             '2026-12-01', '2027-01-12', NULL, NULL, NULL, 1),
('toefl-2701-2', 7, 'writtenTest',   '토플 본시험',                '2027-01-16', NULL,         '08:30 입실완료', NULL, NULL, 2),
('toefl-2701-3', 7, 'writtenResult', '온라인 성적 발표일',         '2027-01-22', NULL,         NULL, NULL, NULL, 3),
-- TOEIC Speaking
('tos-2611-1',   8, 'application',   '접수 마감 (시험 전날 23:00)','2026-11-01', '2026-11-27', NULL, NULL, NULL, 1),
('tos-2611-2',   8, 'writtenTest',   '토익스피킹 시험일 (CBT 센터)','2026-11-28', NULL,        '11:30 또는 13:30 입실', NULL, NULL, 2),
('tos-2611-3',   8, 'writtenResult', '성적 발표일',                '2026-12-03', NULL,         '낮 12:00 발표', NULL, NULL, 3),
('tos-2612-1',   9, 'application',   '접수 마감',                  '2026-11-15', '2026-12-11', NULL, NULL, NULL, 1),
('tos-2612-2',   9, 'writtenTest',   '토익스피킹 시험일',          '2026-12-12', NULL,         '지정 입실시간 (약 20분간 시험)', NULL, NULL, 2),
('tos-2612-3',   9, 'writtenResult', '성적 발표일',                '2026-12-17', NULL,         '낮 12:00 발표', NULL, NULL, 3),
('tos-2701-1',  10, 'application',   '접수 마감',                  '2026-12-15', '2027-01-08', NULL, NULL, NULL, 1),
('tos-2701-2',  10, 'writtenTest',   '토익스피킹 시험일',          '2027-01-09', NULL,         NULL, NULL, NULL, 2),
('tos-2701-3',  10, 'writtenResult', '성적 발표일',                '2027-01-14', NULL,         '낮 12:00 발표', NULL, NULL, 3),
-- OPIc
('opic-oct-1',  11, 'application',   '원서 접수 마감 (시험 2일전)','2026-10-01', '2026-10-15', NULL, NULL, NULL, 1),
('opic-oct-2',  11, 'writtenTest',   '오픽 시험일 (센터)',         '2026-10-17', NULL,         '지정 시간 10분 전 입실', NULL, NULL, 2),
('opic-oct-3',  11, 'writtenResult', '성적 발표 (시험 5일 후)',    '2026-10-22', NULL,         '오후 13:00 발표', NULL, NULL, 3),
('opic-nov-1',  12, 'application',   '원서 접수 마감',             '2026-11-01', '2026-11-12', NULL, NULL, NULL, 1),
('opic-nov-2',  12, 'writtenTest',   '오픽 시험일 (센터)',         '2026-11-14', NULL,         '지정 시간 10분 전 입실', NULL, NULL, 2),
('opic-nov-3',  12, 'writtenResult', '성적 발표',                  '2026-11-19', NULL,         '오후 13:00 발표', NULL, NULL, 3),
-- 컴활
('com-1',       13, 'application',   '필기 시험 접수 (시험 4일전 마감)', '2026-10-01', '2026-10-16', NULL, NULL, NULL, 1),
('com-2',       13, 'writtenTest',   '컴활 필기 시험일 (CBT)',           '2026-10-20', NULL,         '지정 교시 입실', NULL, NULL, 2),
('com-3',       13, 'writtenResult', '필기 합격 발표 (익일 오전 10시)',  '2026-10-21', NULL,         '오전 10:00 발표', NULL, NULL, 3),
('com-4',       13, 'practicalTest', '컴활 실기 시험일 (CBT)',           '2026-11-15', NULL,         '지정 교시 입실', NULL, NULL, 4),
('com-5',       13, 'finalResult',   '실기 최종합격 발표 (시험 2주 뒤 금요일)', '2026-12-04', NULL, '오전 09:00 발표', NULL, NULL, 5),
-- 한능검 74~76
('hist-74-1',   14, 'application',   '원서 접수 기간',             '2026-09-08', '2026-09-15', NULL, NULL, NULL, 1),
('hist-74-2',   14, 'writtenTest',   '시험일 (심화/기본)',         '2026-10-18', NULL,         '10:00 입실완료 (10:20~11:40 시험)', NULL, NULL, 2),
('hist-74-3',   14, 'writtenResult', '합격자 성적 발표일',         '2026-10-30', NULL,         '오전 10:00 발표', NULL, NULL, 3),
('hist-75-1',   15, 'application',   '원서 접수 기간',             '2026-11-03', '2026-11-10', '마감일 18:00까지', NULL, NULL, 1),
('hist-75-2',   15, 'writtenTest',   '시험일 (심화/기본)',         '2026-12-06', NULL,         '10:00 입실완료 (10:20~11:40 시험)', NULL, NULL, 2),
('hist-75-3',   15, 'writtenResult', '합격자 성적 발표일',         '2026-12-18', NULL,         '오전 10:00 발표', NULL, NULL, 3),
('hist-76-1',   16, 'application',   '원서 접수 기간',             '2027-01-12', '2027-01-19', NULL, NULL, NULL, 1),
('hist-76-2',   16, 'writtenTest',   '시험일 (심화/기본)',         '2027-02-14', NULL,         '10:00 입실완료', NULL, NULL, 2),
('hist-76-3',   16, 'writtenResult', '합격자 성적 발표일',         '2027-02-27', NULL,         '오전 10:00 발표', NULL, NULL, 3),
-- 정보처리기사
('qnet-cs-2-1',  17, 'application',   '필기 원서접수 마감',         '2026-04-15', '2026-04-18', '마감일 18:00까지', NULL, NULL, 1),
('qnet-cs-2-2',  17, 'writtenTest',   '필기 시험 (CBT)',            '2026-05-10', NULL,         '지정 입실시간 (CBT 시험)', '지정 CBT 시험장', NULL, 2),
('qnet-cs-2-3',  17, 'writtenResult', '필기 합격(예정)자 발표',     '2026-06-10', NULL,         '오전 09:00 Q-Net 공지', NULL, NULL, 3),
('qnet-cs-2-4',  17, 'practicalTest', '실기 시험 (필답형)',         '2026-07-26', NULL,         '09:00 입실완료 (09:30~12:00 시험)', '지정 고사장', '["검정색 볼펜 (필수)","신분증","수험표"]', 4),
('qnet-cs-2-5',  17, 'finalResult',   '최종 합격자 발표',           '2026-09-04', NULL,         '오전 09:00 발표', NULL, NULL, 5),
('qnet-cs-3-1',  18, 'application',   '필기 원서접수 마감',         '2026-06-18', '2026-06-21', '마감일 18:00까지', NULL, NULL, 1),
('qnet-cs-3-2',  18, 'writtenTest',   '필기 시험 (CBT)',            '2026-07-12', NULL,         '지정 입실시간 (CBT 시험)', NULL, NULL, 2),
('qnet-cs-3-3',  18, 'writtenResult', '필기 합격(예정)자 발표',     '2026-08-12', NULL,         '오전 09:00 발표', NULL, NULL, 3),
('qnet-cs-3-4',  18, 'practicalTest', '실기 시험 (필답형)',         '2026-10-18', NULL,         '09:00 입실완료 (09:30~12:00 시험)', NULL, '["검정색 볼펜","신분증","수험표"]', 4),
('qnet-cs-3-5',  18, 'finalResult',   '최종 합격자 발표',           '2026-12-11', NULL,         '오전 09:00 발표', NULL, NULL, 5),
('qnet-cs-271-1',19, 'application',   '필기 원서접수 마감',         '2027-01-18', '2027-01-21', '마감일 18:00까지', NULL, NULL, 1),
('qnet-cs-271-2',19, 'writtenTest',   '필기 시험 (CBT)',            '2027-02-15', '2027-03-07', '지정 입실시간 (CBT 시험)', NULL, NULL, 2),
('qnet-cs-271-3',19, 'writtenResult', '필기 합격(예정)자 발표',     '2027-03-13', NULL,         '오전 09:00 발표', NULL, NULL, 3),
('qnet-cs-271-4',19, 'practicalTest', '실기 시험 (필답형)',         '2027-04-25', NULL,         '09:00 입실완료 (09:30~12:00 시험)', NULL, '["검정색 볼펜","신분증","수험표"]', 4),
('qnet-cs-271-5',19, 'finalResult',   '최종 합격자 발표',           '2027-06-18', NULL,         '오전 09:00 발표', NULL, NULL, 5),
-- 정보처리산업기사
('qnet-csind-3-1',  20, 'application',   '실기 원서접수 마감',      '2026-09-10', '2026-09-13', NULL, NULL, NULL, 1),
('qnet-csind-3-2',  20, 'practicalTest', '실기 시험 (필답형)',      '2026-10-19', NULL,         '09:00 입실완료', NULL, NULL, 2),
('qnet-csind-3-3',  20, 'finalResult',   '최종 합격자 발표',        '2026-12-11', NULL,         '오전 09:00 발표', NULL, NULL, 3),
('qnet-csind-271-1',21, 'application',   '필기 원서접수 마감',      '2027-01-18', '2027-01-21', NULL, NULL, NULL, 1),
('qnet-csind-271-2',21, 'writtenTest',   '필기 시험 (CBT)',         '2027-02-15', '2027-03-07', NULL, NULL, NULL, 2),
('qnet-csind-271-3',21, 'writtenResult', '필기 합격자 발표',        '2027-03-13', NULL,         NULL, NULL, NULL, 3),
('qnet-csind-271-4',21, 'practicalTest', '실기 시험 (필답형)',      '2027-04-25', NULL,         NULL, NULL, NULL, 4),
('qnet-csind-271-5',21, 'finalResult',   '최종 합격자 발표',        '2027-06-18', NULL,         NULL, NULL, NULL, 5),
-- 공인중개사
('realtor-37-1', 22, 'application',   '원서 접수 기간 (동차/1차/2차)', '2026-08-10', '2026-08-14', NULL, NULL, NULL, 1),
('realtor-37-2', 22, 'writtenTest',   '1차 및 2차 본시험',            '2026-10-31', NULL,         '1차 09:00 입실 / 2차 12:30 입실', NULL, NULL, 2),
('realtor-37-3', 22, 'finalResult',   '최종 합격자 발표',             '2026-11-30', NULL,         '오전 09:00 Q-Net 공지', NULL, NULL, 3),
('realtor-38-1', 23, 'application',   '원서 접수 기간',               '2027-08-09', '2027-08-13', NULL, NULL, NULL, 1),
('realtor-38-2', 23, 'writtenTest',   '1차 및 2차 본시험',            '2027-10-30', NULL,         '1차 09:00 입실 / 2차 12:30 입실', NULL, NULL, 2),
('realtor-38-3', 23, 'finalResult',   '최종 합격자 발표',             '2027-12-01', NULL,         '오전 09:00 발표', NULL, NULL, 3),
-- 전기기사
('qnet-el-3-1',  24, 'application',   '필기 원서접수',                '2026-06-18', '2026-06-21', NULL, NULL, NULL, 1),
('qnet-el-3-2',  24, 'writtenTest',   '필기 시험 (CBT)',              '2026-07-15', NULL,         '지정 교시 입실', NULL, NULL, 2),
('qnet-el-3-3',  24, 'writtenResult', '필기 합격 발표',               '2026-08-12', NULL,         NULL, NULL, NULL, 3),
('qnet-el-3-4',  24, 'practicalTest', '실기 시험 (필답형)',           '2026-10-18', NULL,         '09:00 입실완료', NULL, '["공학용 계산기","신분증","검정 볼펜"]', 4),
('qnet-el-3-5',  24, 'finalResult',   '최종 합격 발표',               '2026-12-11', NULL,         NULL, NULL, NULL, 5),
-- 국가직 9급
('gov9-1',       25, 'application',   '원서 접수 기간',               '2026-01-18', '2026-01-22', '마감일 21:00까지', NULL, NULL, 1),
('gov9-2',       25, 'writtenTest',   '필기 시험일',                  '2026-03-28', NULL,         '09:20 입실완료 (10:00~11:40 시험)', '지정 고사장', NULL, 2),
('gov9-3',       25, 'writtenResult', '필기 합격자 발표',             '2026-04-25', NULL,         '오전 09:00 사이버국가고시', NULL, NULL, 3),
('gov9-4',       25, 'practicalTest', '면접 시험',                    '2026-05-28', '2026-06-02', '지정 조별 입실', NULL, NULL, 4),
('gov9-5',       25, 'finalResult',   '최종 합격자 발표',             '2026-06-20', NULL,         '오전 09:00 발표', NULL, NULL, 5),
('gov9-27-1',    26, 'application',   '원서 접수 기간',               '2027-01-18', '2027-01-22', '마감일 21:00까지', NULL, NULL, 1),
('gov9-27-2',    26, 'writtenTest',   '필기 시험일',                  '2027-03-27', NULL,         '09:20 입실완료 (10:00~11:40 시험)', NULL, NULL, 2),
('gov9-27-3',    26, 'writtenResult', '필기 합격자 발표',             '2027-04-23', NULL,         '오전 09:00 사이버국가고시센터', NULL, NULL, 3),
('gov9-27-4',    26, 'practicalTest', '면접 시험',                    '2027-05-28', '2027-06-02', NULL, NULL, NULL, 4),
('gov9-27-5',    26, 'finalResult',   '최종 합격자 발표',             '2027-06-18', NULL,         '오전 09:00 발표', NULL, NULL, 5),
-- 지방직 9급
('loc9-1',       27, 'application',   '원서 접수 기간',               '2026-03-25', '2026-03-29', NULL, NULL, NULL, 1),
('loc9-2',       27, 'writtenTest',   '필기 시험일',                  '2026-06-20', NULL,         '09:20 입실완료 (10:00~11:40 시험)', NULL, NULL, 2),
('loc9-3',       27, 'writtenResult', '필기 합격자 발표 (시·도별)',   '2026-07-18', NULL,         NULL, NULL, NULL, 3),
('loc9-4',       27, 'practicalTest', '면접 시험',                    '2026-08-10', '2026-08-20', NULL, NULL, NULL, 4),
('loc9-5',       27, 'finalResult',   '최종 합격자 발표',             '2026-09-10', NULL,         NULL, NULL, NULL, 5),
('loc9-27-1',    28, 'application',   '원서 접수 기간',               '2027-03-22', '2027-03-26', NULL, NULL, NULL, 1),
('loc9-27-2',    28, 'writtenTest',   '필기 시험일',                  '2027-06-19', NULL,         '09:20 입실완료 (10:00~11:40 시험)', NULL, NULL, 2),
('loc9-27-3',    28, 'writtenResult', '필기 합격자 발표',             '2027-07-16', NULL,         NULL, NULL, NULL, 3),
('loc9-27-4',    28, 'practicalTest', '면접 시험',                    '2027-08-09', '2027-08-19', NULL, NULL, NULL, 4),
('loc9-27-5',    28, 'finalResult',   '최종 합격자 발표',             '2027-09-08', NULL,         NULL, NULL, NULL, 5),
-- 공기업 NCS
('pubcorp-26h-1',29, 'application',   '입사지원서 접수 마감',         '2026-10-15', '2026-10-28', '마감일 17:00까지', NULL, NULL, 1),
('pubcorp-26h-2',29, 'writtenTest',   'NCS 직업기초능력 & 전공 필기시험', '2026-11-21', NULL,     '09:30 입실완료 (10:00~12:00 필기)', NULL, NULL, 2),
('pubcorp-26h-3',29, 'writtenResult', '필기시험 합격자 발표',         '2026-11-27', NULL,         '17:00 채용 홈페이지', NULL, NULL, 3),
('pubcorp-26h-4',29, 'practicalTest', '직무/인성 면접 전형',          '2026-12-07', '2026-12-11', NULL, NULL, NULL, 4),
('pubcorp-26h-5',29, 'finalResult',   '최종 합격자 발표',             '2026-12-24', NULL,         NULL, NULL, NULL, 5),
('pubcorp-27s-1',30, 'application',   '입사지원서 접수 마감',         '2027-03-10', '2027-03-24', NULL, NULL, NULL, 1),
('pubcorp-27s-2',30, 'writtenTest',   'NCS & 전공 필기시험',          '2027-04-17', NULL,         '09:30 입실완료', NULL, NULL, 2),
('pubcorp-27s-3',30, 'writtenResult', '필기 합격 발표',               '2027-04-23', NULL,         NULL, NULL, NULL, 3),
('pubcorp-27s-4',30, 'practicalTest', '면접 전형',                    '2027-05-10', '2027-05-14', NULL, NULL, NULL, 4),
('pubcorp-27s-5',30, 'finalResult',   '최종 합격자 발표',             '2027-05-28', NULL,         NULL, NULL, NULL, 5),
-- 수능 & 9월 모의평가
('sun-1',        31, 'application',   '수능 응시원서 접수',           '2026-08-20', '2026-09-04', '09:00 ~ 17:00 출신고/교육청', NULL, NULL, 1),
('sun-2',        31, 'writtenTest',   '수능 시험일 (D-Day)',          '2026-11-19', NULL,         '08:10까지 입실완료 (08:40~17:45 시험)', '지정 시험장 학교', '["수험표","신분증","도시락","아날로그 시계"]', 2),
('sun-3',        31, 'writtenResult', '수능 성적 통지일',             '2026-12-08', NULL,         '오전 09:00 성적표 배부', NULL, NULL, 3),
('mock9-1',      32, 'application',   '원서 접수 기간',               '2026-06-22', '2026-07-02', NULL, NULL, NULL, 1),
('mock9-2',      32, 'writtenTest',   '9월 모의평가 시험일',          '2026-09-02', NULL,         '08:10 입실완료', NULL, NULL, 2),
('mock9-3',      32, 'writtenResult', '성적 통지일',                  '2026-09-30', NULL,         NULL, NULL, NULL, 3),
-- 학교 시험
('mid-1',        33, 'writtenTest',   '중간고사 시작일 (Day 1)',      '2026-10-19', NULL,         '1교시 09:00 시작', NULL, NULL, 1),
('mid-2',        33, 'writtenResult', '시험 종료 및 성적 확인',       '2026-10-23', NULL,         NULL, NULL, NULL, 2),
('fin-1',        34, 'writtenTest',   '기말고사 시작일 (Day 1)',      '2026-12-14', NULL,         '1교시 09:00 시작', NULL, NULL, 1),
('fin-2',        34, 'writtenResult', '종강 및 성적 공시',            '2026-12-24', NULL,         NULL, NULL, NULL, 2);
```

---

### 3.3 반려동물 대분류(28종) 및 세부 품종(142종) DB

```sql
-- 출처: lib/features/categories/models/pet_profile.dart (kPetCategories)
INSERT INTO `preset_pet_species` (`species_key`, `label_ko`, `emoji`, `sort_order`) VALUES
('dog',        '강아지',        '🐶',  1), ('cat',        '고양이',        '🐱',  2),
('hamster',    '햄스터',        '🐹',  3), ('guinea_pig', '기니피그',      '🐹',  4),
('mouse',      '쥐',            '🐭',  5), ('squirrel',   '다람쥐',        '🐿️',  6),
('hedgehog',   '고슴도치',      '🦔',  7), ('rabbit',     '토끼',          '🐰',  8),
('meerkat',    '미어캣',        '🦦',  9), ('raccoon',    '라쿤/너구리',   '🦝', 10),
('bird',       '앵무새',        '🦜', 11), ('chicken',    '닭',            '🐔', 12),
('duck',       '오리',          '🦆', 13), ('chick',      '병아리',        '🐥', 14),
('sparrow',    '참새',          '🐦', 15), ('cow',        '소/송아지',     '🐮', 16),
('horse',      '말/조랑말',     '🐴', 17), ('sheep',      '양',            '🐑', 18),
('pig',        '돼지',          '🐷', 19), ('fish',       '물고기',        '🐟', 20),
('snake',      '뱀',            '🐍', 21), ('turtle',     '거북이',        '🐢', 22),
('snail',      '달팽이',        '🐌', 23), ('ant',        '개미',          '🐜', 24),
('earthworm',  '지렁이',        '🪱', 25), ('mole',       '두더지',        '🦫', 26),
('reptile',    '도마뱀/파충류', '🦎', 27), ('other',      '기타/소동물',   '🐾', 28);

INSERT INTO `preset_pet_breeds` (`species_key`, `breed_name`, `sort_order`) VALUES
-- 강아지 (12)
('dog','말티즈',1),('dog','푸들',2),('dog','포메라니안',3),('dog','비숑 프리제',4),('dog','시바견',5),('dog','진돗개',6),
('dog','골든 리트리버',7),('dog','닥스훈트',8),('dog','치와와',9),('dog','프렌치 불독',10),('dog','믹스견',11),('dog','기타 (직접 입력)',12),
-- 고양이 (12)
('cat','코리안 숏헤어',1),('cat','페르시안',2),('cat','러시안 블루',3),('cat','샴',4),('cat','브리티시 숏헤어',5),('cat','랙돌',6),
('cat','스코티시 폴드',7),('cat','노르웨이 숲',8),('cat','벵갈',9),('cat','터키시 앙고라',10),('cat','믹스묘',11),('cat','기타 (직접 입력)',12),
-- 소형동물/설치류
('hamster','골든 햄스터',1),('hamster','드워프 햄스터(정글리안/펄/푸딩)',2),('hamster','로보로브스키',3),('hamster','기타 (직접 입력)',4),
('guinea_pig','아메리칸',1),('guinea_pig','아비시니안',2),('guinea_pig','페루비안',3),('guinea_pig','스키니',4),('guinea_pig','기타 (직접 입력)',5),
('mouse','팬시 래트',1),('mouse','덤보 래트',2),('mouse','팬시 마우스',3),('mouse','저빌',4),('mouse','기타 (직접 입력)',5),
('squirrel','줄무늬 다람쥐',1),('squirrel','하늘다람쥐',2),('squirrel','청설모',3),('squirrel','기타 (직접 입력)',4),
('hedgehog','플라티나',1),('hedgehog','스탠다드',2),('hedgehog','화이트초코',3),('hedgehog','스노우샴페인',4),('hedgehog','알비노',5),('hedgehog','기타 (직접 입력)',6),
('rabbit','드워프 토끼',1),('rabbit','롭이어',2),('rabbit','라이언헤드',3),('rabbit','렉스',4),('rabbit','네덜란드 드워프',5),('rabbit','기타 (직접 입력)',6),
('meerkat','미어캣',1),('meerkat','기타 (직접 입력)',2),
('raccoon','라쿤',1),('raccoon','화이트 라쿤',2),('raccoon','너구리',3),('raccoon','기타 (직접 입력)',4),
-- 조류/가금류
('bird','사랑앵무(세키세이)',1),('bird','모란앵무',2),('bird','왕관앵무',3),('bird','코뉴어',4),('bird','카카리키',5),('bird','회색앵무',6),('bird','기타 (직접 입력)',7),
('chicken','실키(오골계)',1),('chicken','반탐',2),('chicken','토종닭',3),('chicken','기타 (직접 입력)',4),
('duck','콜덕',1),('duck','청둥오리',2),('duck','집오리',3),('duck','기타 (직접 입력)',4),
('chick','병아리',1),('chick','메추리',2),('chick','기타 (직접 입력)',3),
('sparrow','참새',1),('sparrow','문조',2),('sparrow','십자매',3),('sparrow','카나리아',4),('sparrow','기타 (직접 입력)',5),
-- 농장/대형동물
('cow','송아지',1),('cow','한우',2),('cow','젖소',3),('cow','기타 (직접 입력)',4),
('horse','포니(조랑말)',1),('horse','제주마',2),('horse','승용마',3),('horse','기타 (직접 입력)',4),
('sheep','면양',1),('sheep','산양/염소',2),('sheep','기타 (직접 입력)',3),
('pig','미니피그',1),('pig','마이크로 피그',2),('pig','기타 (직접 입력)',3),
-- 파충류/곤충/수중생물
('fish','구피',1),('fish','베타',2),('fish','금붕어',3),('fish','네온 테트라',4),('fish','엔젤피쉬',5),('fish','디스커스',6),('fish','시클리드',7),('fish','기타 (직접 입력)',8),
('snake','콘스네이크',1),('snake','볼파이톤',2),('snake','킹스네이크',3),('snake','호그노즈',4),('snake','기타 (직접 입력)',5),
('turtle','리버쿠터',1),('turtle','커먼머스크',2),('turtle','육지거북(설가타/헤르만)',3),('turtle','반수생 거북이',4),('turtle','기타 (직접 입력)',5),
('snail','백와달팽이',1),('snail','흑와달팽이',2),('snail','금와달팽이',3),('snail','기타 (직접 입력)',4),
('ant','일본왕개미',1),('ant','곰개미',2),('ant','수확개미',3),('ant','기타 (직접 입력)',4),
('earthworm','붉은지렁이',1),('earthworm','분변토 지렁이',2),('earthworm','기타 (직접 입력)',3),
('mole','두더지',1),('mole','기타 (직접 입력)',2),
('reptile','크레스티드 게코',1),('reptile','레오파드 게코',2),('reptile','비어디드 드래곤',3),('reptile','개구리/팩맨',4),('reptile','기타 (직접 입력)',5),
('other','페럿',1),('other','친칠라',2),('other','슈가글라이더',3),('other','기타 (직접 입력)',4);
```

---

### 3.4 아기 국가 필수 예방접종(35차수) · 영유아 건강검진(8차수) · 성장 마일스톤(7종) · 준비물 체크리스트

```sql
-- 출처: baby_health_database.dart, baby_milestones.dart
INSERT INTO `preset_baby_vaccines`
(`vaccine_code`, `name`, `disease`, `recommended_age_months`, `recommended_age_label`, `memo`, `sort_order`)
VALUES
('vac-bcg-1',  'BCG (결핵)',             '결핵',                     0, '생후 4주 이내',               '피내용 또는 경피용 1회 접종',               1),
('vac-hepb-1', 'B형간염 1차',            'B형간염',                  0, '출생 시 (0개월)',             '출생 직후 24시간 이내 1차 접종',            2),
('vac-hepb-2', 'B형간염 2차',            'B형간염',                  1, '생후 1개월',                  '1차 접종 후 1개월 뒤',                      3),
('vac-dtap-1', 'DTaP 1차',               '디프테리아/파상풍/백일해', 2, '생후 2개월',                  '콤보백신(5가/6가) 가능',                    4),
('vac-ipv-1',  'IPV(폴리오) 1차',        '소아마비',                 2, '생후 2개월',                  '소아마비 예방',                             5),
('vac-hib-1',  'Hib(뇌수막염) 1차',      'b형헤모필루스인플루엔자',  2, '생후 2개월',                  '뇌수막염 예방',                             6),
('vac-pcv-1',  'PCV(폐렴구균) 1차',      '폐렴구균',                 2, '생후 2개월',                  '단백접합 백신 13가/15가',                   7),
('vac-rota-1', '로타바이러스 1차',       '로타장염',                 2, '생후 2개월',                  '경구 투여 (로타릭스 2회/로타텍 3회)',       8),
('vac-dtap-2', 'DTaP 2차',               '디프테리아/파상풍/백일해', 4, '생후 4개월',                  '2차 접종',                                  9),
('vac-ipv-2',  'IPV(폴리오) 2차',        '소아마비',                 4, '생후 4개월',                  '2차 접종',                                 10),
('vac-hib-2',  'Hib(뇌수막염) 2차',      'b형헤모필루스인플루엔자',  4, '생후 4개월',                  '2차 접종',                                 11),
('vac-pcv-2',  'PCV(폐렴구균) 2차',      '폐렴구균',                 4, '생후 4개월',                  '2차 접종',                                 12),
('vac-rota-2', '로타바이러스 2차',       '로타장염',                 4, '생후 4개월',                  '경구 투여 2차',                            13),
('vac-hepb-3', 'B형간염 3차',            'B형간염',                  6, '생후 6개월',                  '3차 접종 완료',                            14),
('vac-dtap-3', 'DTaP 3차',               '디프테리아/파상풍/백일해', 6, '생후 6개월',                  '3차 접종',                                 15),
('vac-ipv-3',  'IPV(폴리오) 3차',        '소아마비',                 6, '생후 6개월',                  '3차 접종',                                 16),
('vac-hib-3',  'Hib(뇌수막염) 3차',      'b형헤모필루스인플루엔자',  6, '생후 6개월',                  '3차 접종',                                 17),
('vac-pcv-3',  'PCV(폐렴구균) 3차',      '폐렴구균',                 6, '생후 6개월',                  '3차 접종',                                 18),
('vac-flu-1',  '인플루엔자(독감) 1차',   '독감',                     6, '생후 6개월 이후 (매년 가을)', '첫해 4주 간격 2회 접종 후 매년 1회',       19),
('vac-mmr-1',  'MMR 1차',                '홍역/유행성이하선염/풍진',12, '생후 12~15개월',              '1차 접종',                                 20),
('vac-var-1',  '수두 1차',               '수두',                    12, '생후 12~15개월',              '1회 접종',                                 21),
('vac-hepa-1', 'A형간염 1차',            'A형간염',                 12, '생후 12~23개월',              '1차 접종 (6~12개월 후 2차)',               22),
('vac-je-1',   '일본뇌염(사백신) 1차',   '일본뇌염',                12, '생후 12~23개월',              '1차 접종 (1주일 후 2차)',                  23),
('vac-pcv-4',  'PCV(폐렴구균) 4차',      '폐렴구균',                12, '생후 12~15개월',              '4차 추가 접종',                            24),
('vac-hib-4',  'Hib(뇌수막염) 4차',      'b형헤모필루스인플루엔자', 12, '생후 12~15개월',              '4차 추가 접종',                            25),
('vac-dtap-4', 'DTaP 4차',               '디프테리아/파상풍/백일해',15, '생후 15~18개월',              '4차 추가 접종',                            26),
('vac-je-2',   '일본뇌염(사백신) 2차',   '일본뇌염',                12, '1차 후 1~4주 뒤',             '2차 접종',                                 27),
('vac-hepa-2', 'A형간염 2차',            'A형간염',                 24, '1차 후 6~18개월 뒤',          '2차 접종 완료',                            28),
('vac-je-3',   '일본뇌염(사백신) 3차',   '일본뇌염',                24, '2차 후 1년 뒤',               '3차 접종',                                 29),
('vac-dtap-5', 'DTaP 5차',               '디프테리아/파상풍/백일해',48, '만 4~6세',                    '5차 추가 접종',                            30),
('vac-ipv-4',  'IPV(폴리오) 4차',        '소아마비',                48, '만 4~6세',                    '4차 추가 접종',                            31),
('vac-mmr-2',  'MMR 2차',                '홍역/유행성이하선염/풍진',48, '만 4~6세',                    '2차 접종 완료',                            32),
('vac-je-4',   '일본뇌염(사백신) 4차',   '일본뇌염',                72, '만 6세',                      '4차 추가 접종',                            33),
('vac-tdap-6', 'Tdap 6차',               '파상풍/디프테리아/백일해',132,'만 11~12세',                  '6차 추가 접종 (이후 10년마다 Td)',         34),
('vac-je-5',   '일본뇌염(사백신) 5차',   '일본뇌염',                144,'만 12세',                     '5차 접종 완료',                            35);

INSERT INTO `preset_baby_checkups` (`stage`, `name`, `start_days`, `end_days`, `period_label`, `memo`) VALUES
(1, '1차 영유아 건강검진',                 14,   35, '생후 14일 ~ 35일',   '신체 계측, 수유 및 영양, 돌연사 증후군 예방 교육'),
(2, '2차 영유아 건강검진',                120,  209, '생후 4개월 ~ 6개월', '신체 계측, 발달 선별검사, 수면/이유식 교육'),
(3, '3차 영유아 건강검진',                270,  394, '생후 9개월 ~ 12개월','신체 계측, 구강검진(선택), 발달 평가'),
(4, '4차 영유아 건강검진 (구강 1차 포함)',540,  759, '생후 18개월 ~ 24개월','대근육/소근육 발달, 언어 발달, 치아 우식증 예방'),
(5, '5차 영유아 건강검진 (구강 2차 포함)',900, 1124, '생후 30개월 ~ 36개월','인지 및 언어 평가, 정서/사회성 발달 검진'),
(6, '6차 영유아 건강검진 (구강 3차 포함)',1260,1489, '생후 42개월 ~ 48개월','시력 선별 검사, 안전사고 예방 교육'),
(7, '7차 영유아 건강검진',                1620,1854, '생후 54개월 ~ 60개월','학령전기 성장/발달 심층 종합 평가'),
(8, '8차 영유아 건강검진',                1980,2189, '생후 66개월 ~ 71개월','초등학교 입학 전 최종 성장 발달 점검');

INSERT INTO `preset_baby_milestones` (`milestone_days`, `label`, `description`, `checklist_json`) VALUES
(  50, '50일',        '50일 기념 홈스냅 & 터미타임 연습',             NULL),
( 100, '100일',       '백일잔치, 100일 떡, 스튜디오 백일 사진',       '["스튜디오 촬영 예약","손수건/답례품 준비","100일상 소품 대여"]'),
( 200, '200일',       '200일 기념 케이크 & 이유식 중기 시작',         NULL),
( 300, '300일',       '300일 기념 & 잡고 서기 연습',                  NULL),
( 365, '첫돌 (1년)',  '첫돌 잔치, 돌잡이, 돌반지, 돌스냅',            '["돌잔치 장소 예약","돌잡이 소품 준비","한복/드레스 대여","사진 스튜디오 예약"]'),
( 730, '두돌 (2년)',  '두돌 생일 축하 & 언어 폭발기',                 NULL),
(1095, '세돌 (3년)',  '세돌 생일 & 어린이집 적응',                    NULL);
```

---

### 3.5 K-POP 아티스트(16그룹) 및 멤버(107명) 프리셋 DB

```sql
-- 출처: lib/features/categories/data/kpop_artist_presets.dart
INSERT INTO `preset_kpop_artists`
(`id`, `group_name`, `fandom_name`, `debut_date`, `official_color_hex`, `emoji`, `sort_order`)
VALUES
('bts',         '방탄소년단 (BTS)',              '아미 (ARMY)',      '2013-06-13', '#FAF5FF', '💜',   1),
('seventeen',   '세븐틴 (SEVENTEEN)',            '캐럿 (CARAT)',     '2015-05-26', '#FFF0F5', '💎',   2),
('newjeans',    '뉴진스 (NewJeans)',             '버니즈 (Bunnies)', '2022-07-22', '#F0F9FF', '🐰',   3),
('ive',         '아이브 (IVE)',                  '다이브 (DIVE)',    '2021-12-01', '#FFF0F5', '🎀',   4),
('aespa',       '에스파 (aespa)',                'MY (마이)',        '2020-11-17', '#FAF5FF', '🌌',   5),
('txt',         '투모로우바이투게더 (TXT)',       '모아 (MOA)',       '2019-03-04', '#F0F9FF', '⭐',   6),
('straykids',   '스트레이 키즈 (Stray Kids)',     '스테이 (STAY)',    '2018-03-25', '#FFFDF4', '👑',   7),
('day6',        '데이식스 (DAY6)',               '마이데이 (My Day)','2015-09-07', '#F0FDF4', '🍀',   8),
('riize',       '라이즈 (RIIZE)',                '브리즈 (BRIIZE)',  '2023-09-04', '#FFF7ED', '🧡',   9),
('zerobaseone', '제로베이스원 (ZEROBASEONE)',    '제로즈 (ZEROSE)',  '2023-07-10', '#F0F9FF', '🌹',  10),
('nmixx',       '엔믹스 (NMIXX)',                '엔써 (NSWER)',     '2022-02-22', '#F0FDF4', '🌊',  11),
('twice',       '트와이스 (TWICE)',              '원스 (ONCE)',      '2015-10-20', '#FFF7ED', '🍭',  12),
('blackpink',   '블랙핑크 (BLACKPINK)',          '블링크 (BLINK)',   '2016-08-08', '#FFF0F5', '🖤💗', 13),
('lesserafim',  '르세라핌 (LE SSERAFIM)',        '피어나 (FEARNOT)', '2022-05-02', '#F0F9FF', '🪶',  14),
('enhypen',     '엔하이픈 (ENHYPEN)',            '엔진 (ENGENE)',    '2020-11-30', '#FAF5FF', '🔥',  15),
('plave',       '플레이브 (PLAVE)',              '플리 (PLLI)',      '2023-03-12', '#F0F9FF', '💙💜', 16);

INSERT INTO `preset_kpop_members` (`artist_id`, `name`, `birth_date`, `position`, `emoji`, `sort_order`) VALUES
-- BTS (7)
('bts','RM (김남준)','1994-09-12','리더 / 메인래퍼','🐨',1),
('bts','진 (김석진)','1992-12-04','서브보컬','🐹',2),
('bts','슈가 (민윤기)','1993-03-09','리드래퍼','🐱',3),
('bts','제이홉 (정호석)','1994-02-18','메인댄서 / 서브래퍼','🐿️',4),
('bts','지민 (박지민)','1995-10-13','메인댄서 / 리드보컬','🐥',5),
('bts','뷔 (김태형)','1995-12-30','서브보컬','🐻',6),
('bts','정국 (전정국)','1997-09-01','메인보컬 / 리드댄서','🐰',7),
-- SEVENTEEN (13)
('seventeen','에스쿱스 (최승철)','1995-08-08','총괄리더 / 힙합팀','🍒',1),
('seventeen','정한 (윤정한)','1995-10-04','보컬팀','👼',2),
('seventeen','조슈아 (홍지수)','1995-12-30','보컬팀','🦌',3),
('seventeen','준 (문준휘)','1996-06-10','퍼포먼스팀','🐱',4),
('seventeen','호시 (권순영)','1996-06-15','퍼포먼스팀 리더','🐯',5),
('seventeen','원우 (전원우)','1996-07-17','힙합팀','🐈‍⬛',6),
('seventeen','우지 (이지훈)','1996-11-22','보컬팀 리더 / 프로듀서','🍚',7),
('seventeen','디에잇 (서명호)','1997-11-07','퍼포먼스팀','🐸',8),
('seventeen','민규 (김민규)','1997-04-06','힙합팀','🐶',9),
('seventeen','도겸 (이석민)','1997-02-18','메인보컬','🍕',10),
('seventeen','승관 (부승관)','1998-01-16','메인보컬','🍊',11),
('seventeen','버논 (최한솔)','1998-02-18','힙합팀','🐻‍❄️',12),
('seventeen','디노 (이찬)','1999-02-11','퍼포먼스팀','🦦',13),
-- NewJeans (5)
('newjeans','민지 (김민지)','2004-05-07','보컬 / 댄스','🐻',1),
('newjeans','하니 (팜하니)','2004-10-06','보컬 / 댄스','🦭',2),
('newjeans','다니엘 (모지혜)','2005-04-11','보컬 / 댄스','🐶',3),
('newjeans','해린 (강해린)','2006-05-15','보컬 / 댄스','🐱',4),
('newjeans','혜인 (이혜인)','2008-04-21','보컬 / 댄스','🐣',5),
-- IVE (6)
('ive','안유진','2003-09-01','리더 / 보컬','🐶',1),
('ive','가을 (김가을)','2002-09-24','메인래퍼','🐿️',2),
('ive','레이 (나오이 레이)','2004-02-03','래퍼 / 보컬','🦋',3),
('ive','장원영','2004-08-31','보컬','🐰',4),
('ive','리즈 (김지원)','2004-11-21','메인보컬','🐱',5),
('ive','이서 (이현서)','2007-02-21','보컬','🐯',6),
-- aespa (4)
('aespa','카리나 (유지민)','2000-04-11','리더 / 메인댄서 / 리드래퍼','💙',1),
('aespa','지젤 (우치나가 애리)','2000-10-30','메인래퍼 / 서브보컬','🌙',2),
('aespa','윈터 (김민정)','2001-01-01','리드보컬 / 리드댄서','⭐',3),
('aespa','닝닝 (닝이줘)','2002-10-23','메인보컬','🦋',4),
-- TXT (5)
('txt','수빈 (최수빈)','2000-12-05','리더 / 보컬','🐰',1),
('txt','연준 (최연준)','1999-09-13','댄서 / 래퍼 / 보컬','🦊',2),
('txt','범규 (최범규)','2001-03-13','보컬 / 댄서','🐻',3),
('txt','태현 (강태현)','2002-02-05','보컬','🐿️',4),
('txt','휴닝카이','2002-08-14','보컬 / 막내','🐧',5),
-- Stray Kids (8)
('straykids','방찬','1997-10-03','리더 / 프로듀서','🐺',1),
('straykids','리노 (이민호)','1998-10-25','댄스라차 리더 / 보컬','🐱',2),
('straykids','창빈 (서창빈)','1999-08-11','래퍼 / 프로듀서','🐷',3),
('straykids','현진 (황현진)','2000-03-20','메인댄서 / 래퍼','🥟',4),
('straykids','한 (한지성)','2000-09-14','래퍼 / 보컬 / 프로듀서','🐿️',5),
('straykids','필릭스','2000-09-15','댄서 / 래퍼','🐥',6),
('straykids','승민 (김승민)','2000-09-22','메인보컬','🐶',7),
('straykids','아이엔 (양정인)','2001-02-08','보컬 / 막내','🦊',8),
-- DAY6 (4)
('day6','성진 (박성진)','1993-01-16','리더 / 기타 / 보컬','🐻',1),
('day6','Young K (강영현)','1993-12-19','베이스 / 보컬 / 랩','🦊',2),
('day6','원필 (김원필)','1994-04-28','건반 / 보컬','🐰',3),
('day6','도운 (윤도운)','1995-08-25','드럼 / 보컬','🐶',4),
-- RIIZE (6)
('riize','쇼타로','2000-11-25','메인댄서 / 래퍼','🧋',1),
('riize','은석 (송은석)','2001-03-19','보컬','🪨',2),
('riize','성찬 (정성찬)','2001-09-13','래퍼','🦌',3),
('riize','원빈 (박원빈)','2002-03-02','센터 / 보컬 / 댄서','🎸',4),
('riize','소희 (이소희)','2003-11-21','메인보컬','🍨',5),
('riize','앤톤 (이찬영)','2004-03-21','보컬 / 막내','🦕',6),
-- ZEROBASEONE (9)
('zerobaseone','성한빈','2001-06-13','리더','🐹',1),
('zerobaseone','김지웅','1998-12-14','보컬 / 래퍼','🦋',2),
('zerobaseone','장하오','2000-07-25','센터 / 메인보컬','🎻',3),
('zerobaseone','석매튜','2002-05-28','보컬 / 댄스','🦊',4),
('zerobaseone','김태래','2002-07-14','메인보컬','🦆',5),
('zerobaseone','리키','2004-05-20','보컬','🐈‍⬛',6),
('zerobaseone','김규빈','2004-08-30','보컬 / 랩','🐶',7),
('zerobaseone','박건욱','2005-01-10','올라운더','🐯',8),
('zerobaseone','한유진','2007-03-20','메인댄서 / 막내','🐰',9),
-- NMIXX (6)
('nmixx','릴리 (박진)','2002-10-17','메인보컬','🐨',1),
('nmixx','해원 (오해원)','2003-02-25','리더 / 메인보컬','🐻',2),
('nmixx','설윤 (설윤아)','2004-01-26','보컬 / 댄서','🐰',3),
('nmixx','배이 (배진솔)','2004-12-28','보컬 / 댄서','🐥',4),
('nmixx','지우 (김지우)','2005-04-13','메인래퍼 / 메인댄서','🐶',5),
('nmixx','규진 (장규진)','2006-05-26','메인댄서 / 래퍼 / 막내','🐱',6),
-- TWICE (9)
('twice','나연 (임나연)','1995-09-22','리드보컬 / 리드댄서','🐰',1),
('twice','정연 (유정연)','1996-11-01','리드보컬','🐶',2),
('twice','모모 (히라이 모모)','1996-11-09','메인댄서 / 서브보컬','🍑',3),
('twice','사나 (미나토자키 사나)','1996-12-29','서브보컬','🐹',4),
('twice','지효 (박지효)','1997-02-01','리더 / 메인보컬','🦄',5),
('twice','미나 (묘이 미나)','1997-03-24','메인댄서 / 서브보컬','🐧',6),
('twice','다현 (김다현)','1998-05-28','리드래퍼 / 서브보컬','🦅',7),
('twice','채영 (손채영)','1999-04-23','메인래퍼 / 서브보컬','🍓',8),
('twice','쯔위 (저우쯔위)','1999-06-14','리드댄서 / 서브보컬','🦌',9),
-- BLACKPINK (4)
('blackpink','지수 (김지수)','1995-01-03','리드보컬','🐰',1),
('blackpink','제니 (김제니)','1996-01-16','메인래퍼 / 리드보컬','🐻',2),
('blackpink','로제 (박채영)','1997-02-11','메인보컬 / 리드댄서','🐿️',3),
('blackpink','리사 (라리사 마노반)','1997-03-27','메인댄서 / 리드래퍼','🐱',4),
-- LE SSERAFIM (5)
('lesserafim','김채원','2000-08-01','리더 / 보컬','🐯',1),
('lesserafim','사쿠라 (미야와키 사쿠라)','1998-03-19','보컬','🌸',2),
('lesserafim','허윤진','2001-10-08','메인보컬','🦒',3),
('lesserafim','카즈하 (나카무라 카즈하)','2003-08-09','댄서 / 래퍼','🦢',4),
('lesserafim','홍은채','2006-11-10','댄서 / 보컬 / 막내','🐥',5),
-- ENHYPEN (7)
('enhypen','정원 (양정원)','2004-02-09','리더','🐱',1),
('enhypen','희승 (이희승)','2001-10-15','메인보컬','🦌',2),
('enhypen','제이 (박종성)','2002-04-20','보컬 / 랩','🦅',3),
('enhypen','제이크 (심재윤)','2002-11-15','보컬','🐶',4),
('enhypen','성훈 (박성훈)','2002-12-08','보컬 / 댄서','🐧',5),
('enhypen','선우 (김선우)','2003-06-24','보컬','🦊',6),
('enhypen','니키 (니시무라 리키)','2005-12-09','메인댄서 / 막내','🐆',7),
-- PLAVE (5)
('plave','남예준','2001-09-12','리더 / 보컬','🐬',1),
('plave','한노아','2001-02-10','보컬 / 댄서','🦙',2),
('plave','채밤비 (채봉구)','2002-07-15','메인댄서 / 보컬','🦌',3),
('plave','도은호','2003-05-24','메인래퍼 / 보컬','🐺',4),
('plave','유하민','2004-11-01','메인댄서 / 래퍼 / 막내','🐈‍⬛',5);
```

---

### 3.6 취미 아이콘(30종) · 여행 짐싸기(5종) · Y2K 스티커(28종) · 군대 규정(5종) · 빠른 추천 선택지

```sql
-- 취미 아이콘 30종 (hobby_default_data.dart)
INSERT INTO `preset_hobby_icons` (`icon`, `label`, `icon_group`, `sort_order`) VALUES
('🏃','러닝','운동/레저',1),('🏋️','헬스/웨이트','운동/레저',2),('🧘','요가/필라테스','운동/레저',3),('⛳','골프','운동/레저',4),('🧗','클라이밍','운동/레저',5),
('🏊','수영','운동/레저',6),('⛰️','등산','운동/레저',7),('🎣','낚시','운동/레저',8),('🎳','볼링','운동/레저',9),('🚴','자전거','운동/레저',10),
('🎤','노래방','음악/악기',11),('🎸','기타','음악/악기',12),('🎹','피아노','음악/악기',13),('🥁','드럼','음악/악기',14),('🎻','바이올린','음악/악기',15),
('🎷','플룻/색소폰','음악/악기',16),('🎧','LP/음악감상','음악/악기',17),
('🧶','뜨개질/실뜨기','공예/창작',18),('📿','비즈공예','공예/창작',19),('🏺','도자기','공예/창작',20),('🎨','그림/드로잉','공예/창작',21),
('🧁','베이킹','공예/창작',22),('👜','가죽공예','공예/창작',23),('📷','사진촬영','공예/창작',24),
('📚','독서/책','힐링/라이프',25),('🎬','영화감상','힐링/라이프',26),('☕','핸드드립 커피','힐링/라이프',27),
('🍵','차(Tea)','힐링/라이프',28),('🪴','식물/가드닝','힐링/라이프',29),('✍️','글쓰기','힐링/라이프',30);

-- 여행 기본 짐싸기 템플릿 5종 (travel_default_data.dart)
INSERT INTO `preset_travel_packing_items` (`id`, `title`, `category`, `sort_order`) VALUES
('pack-tpl-1', '신분증 / 여권',       '필수', 1),
('pack-tpl-2', '충전기 & 보조배터리', '전자', 2),
('pack-tpl-3', '세면도구 & 칫솔',     '위생', 3),
('pack-tpl-4', '여벌 옷 & 속옷',      '의류', 4),
('pack-tpl-5', '상비약 & 선크림',     '건강', 5);

-- Y2K 스티커 팩 22종 + 칭찬 도장 6종 (y2k_diary_models.dart, y2k_stamp_board.dart)
INSERT INTO `preset_y2k_stickers`
(`id`, `pack_category`, `name`, `icon`, `is_pro`, `is_tape`, `default_tape_color`, `sort_order`)
VALUES
('rf_star',       'retroFancy',  '반짝이 별',   '⭐', 0, 0, '#FFE4E6',  1),
('rf_ribbon',     'retroFancy',  '키치 리본',   '🎀', 0, 0, '#FFE4E6',  2),
('rf_cherry',     'retroFancy',  '체리',        '🍒', 0, 0, '#FFE4E6',  3),
('rf_heart',      'retroFancy',  '보석 하트',   '💖', 0, 0, '#FFE4E6',  4),
('rf_wings',      'retroFancy',  '천사 날개',   '🪽', 0, 0, '#FFE4E6',  5),
('rf_strawberry', 'retroFancy',  '딸기',        '🍓', 0, 0, '#FFE4E6',  6),
('rf_cake',       'retroFancy',  '조각 케이크', '🍰', 0, 0, '#FFE4E6',  7),
('rf_lollipop',   'retroFancy',  '롤리팝',      '🍭', 0, 0, '#FFE4E6',  8),
('rf_magic',      'retroFancy',  '요술봉',      '🪄', 1, 0, '#FFE4E6',  9),
('rf_crystal',    'retroFancy',  '크리스탈',    '🔮', 1, 0, '#FFE4E6', 10),
('mt_lace',       'memoTape',    '레이스 마테', '🎀', 0, 1, '#FFF0F5', 11),
('mt_check',      'memoTape',    '체크 마테',   '🏷️', 0, 1, '#FEF3C7', 12),
('mt_pin',        'memoTape',    '하트 압정',   '📌', 0, 0, '#FFE4E6', 13),
('mt_pink_memo',  'memoTape',    '분홍 메모지', '📝', 0, 0, '#FFE4E6', 14),
('mt_yellow_memo','memoTape',    '노랑 메모지', '📒', 0, 0, '#FFE4E6', 15),
('mt_purple_memo','memoTape',    '보라 메모지', '📋', 1, 0, '#FFE4E6', 16),
('st_great',      'stampPraise', '참 잘했어요!','💮', 0, 0, '#FFE4E6', 17),
('st_wink',       'stampPraise', '윙크 스마일', '😉', 0, 0, '#FFE4E6', 18),
('st_crown',      'stampPraise', '왕관',        '👑', 0, 0, '#FFE4E6', 19),
('st_100',        'stampPraise', '백점만점',    '💯', 0, 0, '#FFE4E6', 20),
('st_thumb',      'stampPraise', '최고야',      '👍', 0, 0, '#FFE4E6', 21),
('st_gold_star',  'stampPraise', '황금 트로피', '🏆', 1, 0, '#FFE4E6', 22),
('sb_1',          'stampBoard',  '참잘했어요',  '💮', 0, 0, '#FFE4E6', 23),
('sb_2',          'stampBoard',  '보석하트',    '💖', 0, 0, '#FFE4E6', 24),
('sb_3',          'stampBoard',  '왕관',        '👑', 0, 0, '#FFE4E6', 25),
('sb_4',          'stampBoard',  '반짝이별',    '⭐', 0, 0, '#FFE4E6', 26),
('sb_5',          'stampBoard',  '상큼딸기',    '🍓', 0, 0, '#FFE4E6', 27),
('sb_6',          'stampBoard',  '백점만점',    '💯', 0, 0, '#FFE4E6', 28);

-- 군종별 복무기간 및 진급 규정 5종 (military_rank.dart)
INSERT INTO `preset_military_branches`
(`branch_code`, `label_ko`, `total_service_months`, `months_to_pfc`, `months_to_corporal`, `months_to_sergeant`)
VALUES
('army',          '육군',         18, 2, 8, 14),
('marines',       '해병대',       18, 2, 8, 14),
('navy',          '해군',         20, 2, 8, 14),
('airForce',      '공군',         21, 2, 8, 14),
('publicService', '사회복무요원', 21, 2, 8, 14);

-- 도메인별 빠른 선택지/추천 문구/수유텀/타임존/이모지 프리셋 (preset_quick_suggestions)
INSERT INTO `preset_quick_suggestions` (`suggestion_type`, `value_key`, `label`, `extra_meta`, `sort_order`) VALUES
-- 모임 성격 뱃지 8종
('group_category_tag','alumni','동창/동문',NULL,1),('group_category_tag','study','스터디',NULL,2),
('group_category_tag','project','프로젝트',NULL,3),('group_category_tag','exercise','운동',NULL,4),
('group_category_tag','hobby','취미',NULL,5),('group_category_tag','family','가족',NULL,6),
('group_category_tag','travel','여행',NULL,7),('group_category_tag','social','친목',NULL,8),
-- 모임 정기 주기 5종
('group_regular_cycle','monthlySecondSaturday','매월 둘째 주 토요일',NULL,1),
('group_regular_cycle','monthlyLastFriday','매월 마지막 주 금요일',NULL,2),
('group_regular_cycle','weeklySunday','매주 일요일 오전 10시',NULL,3),
('group_regular_cycle','biweeklyThursday','격주 목요일 저녁 7시',NULL,4),
('group_regular_cycle','quarterly','분기별 1회 정모',NULL,5),
-- 모임 빠른 일정 제목 6종
('group_quick_title','regular','정기 정모',NULL,1),('group_quick_title','flash','급 번개 모임',NULL,2),
('group_quick_title','dinner','회식 및 뒤풀이',NULL,3),('group_quick_title','weekend_match','주말 정기전',NULL,4),
('group_quick_title','monthly_study','월간 스터디',NULL,5),('group_quick_title','year_end','연말 송년회',NULL,6),
-- 취미 추천 일정 5종
('hobby_quick_title','lesson','원데이 레슨',NULL,1),('hobby_quick_title','running','주말 정기 러닝',NULL,2),
('hobby_quick_title','gear','장비 점검 & 청소',NULL,3),('hobby_quick_title','session','합주 / 연습 세션',NULL,4),
('hobby_quick_title','online','온라인 강좌 수강',NULL,5),
-- 여행 사이사이 계획 추천 6종
('travel_inter_plan','hotel','🏨 숙소 잔금 결제 및 예약 확인',NULL,1),
('travel_inter_plan','exchange','💴 엔화/달러 우대 환전 신청',NULL,2),
('travel_inter_plan','passport','🛂 여권 만료일 확인 및 재발급',NULL,3),
('travel_inter_plan','pass','🎟️ 투어/교통패스 사전 예매',NULL,4),
('travel_inter_plan','esim','📶 여행자 eSIM / 유심 구매',NULL,5),
('travel_inter_plan','insurance','🏥 해외 여행자 보험 가입',NULL,6),
-- 아기 수유텀 옵션 6종
('baby_feeding_interval','0','수유 텀 없음',NULL,1),('baby_feeding_interval','120','2시간',NULL,2),
('baby_feeding_interval','150','2.5시간',NULL,3),('baby_feeding_interval','180','3시간',NULL,4),
('baby_feeding_interval','210','3.5시간',NULL,5),('baby_feeding_interval','240','4시간',NULL,6),
-- 세계 주요 타임존 17종
('timezone','서울','대한민국 (서울)','GMT+9',1),('timezone','도쿄','일본 (도쿄)','GMT+9',2),
('timezone','베이징','중국 (베이징)','GMT+8',3),('timezone','싱가포르','싱가포르','GMT+8',4),
('timezone','홍콩','홍콩','GMT+8',5),('timezone','방콕','태국 (방콕)','GMT+7',6),
('timezone','두바이','아랍에미리트 (두바이)','GMT+4',7),('timezone','파리','프랑스 (파리)','GMT+1',8),
('timezone','베를린','독일 (베를린)','GMT+1',9),('timezone','런던','영국 (런던)','GMT+0',10),
('timezone','뉴욕','미국 (뉴욕)','GMT-5',11),('timezone','토론토','캐나다 (토론토)','GMT-5',12),
('timezone','시카고','미국 (시카고)','GMT-6',13),('timezone','로스앤젤레스','미국 (로스앤젤레스)','GMT-8',14),
('timezone','시드니','호주 (시드니)','GMT+11',15),('timezone','오클랜드','뉴질랜드 (오클랜드)','GMT+12',16),
('timezone','호놀룰루','미국 (호놀룰루)','GMT-10',17),
-- 솔로 기본 태그 5종
('solo_default_tag','solo_travel','나홀로여행',NULL,1),('solo_default_tag','body_profile','바디프로필',NULL,2),
('solo_default_tag','hobby_fit','취미/운동',NULL,3),('solo_default_tag','fresh_start','새출발',NULL,4),
('solo_default_tag','date','데이트/소개팅',NULL,5);
```

---

### 3.7 웨딩 표준 체크리스트(57항목) · 60대 예산 마스터 템플릿(60항목) · 사후 정산(6항목)

```sql
-- 3.7.1 대한민국 웨딩 표준 체크리스트 57항목 (wedding_standard_items.dart + wedding_provider.dart 스타터 5종)
INSERT INTO `preset_wedding_checklists`
(`id`, `order_index`, `title`, `standard_offset_days`, `stage`, `is_weekday_preferred`, `weekday_notice`, `is_starter_item`)
VALUES
('wedding-std-1',  1, '양가 부모님 인사드리기 (신부 쪽)',                 360, 'hallAndPlanner',        0, NULL, 1),
('wedding-std-2',  2, '양가 부모님 인사드리기 (신랑 쪽)',                 350, 'hallAndPlanner',        0, NULL, 0),
('wedding-std-3',  3, '웨딩홀 투어 예약',                                 315, 'hallAndPlanner',        0, NULL, 0),
('wedding-std-4',  4, '웨딩홀 투어 진행',                                 305, 'hallAndPlanner',        0, NULL, 0),
('wedding-std-5',  5, '본식 웨딩홀 계약',                                 300, 'hallAndPlanner',        0, NULL, 1),
('wedding-std-6',  6, '웨딩 플래너 상담 및 계약',                         280, 'hallAndPlanner',        0, NULL, 0),
('wedding-std-7',  7, '본식 스냅 계약',                                   270, 'hallAndPlanner',        0, NULL, 0),
('wedding-std-8',  8, '본식 DVD 계약',                                    270, 'hallAndPlanner',        0, NULL, 0),
('wedding-std-9',  9, '스튜디오 계약',                                    250, 'studimeAndRing',        0, NULL, 0),
('wedding-std-10',10, '드레스샵 계약',                                    240, 'studimeAndRing',        1, '평일 드레스 투어 유리 (주말엔 본식 반출 드레스 다수)', 1),
('wedding-std-11',11, '메이크업샵 계약',                                  240, 'studimeAndRing',        0, NULL, 0),
('wedding-std-12',12, '신혼집 희망 지역 선정',                            230, 'houseAndLiving',        0, NULL, 0),
('wedding-std-13',13, '신혼집 임장 및 가계약',                            210, 'houseAndLiving',        0, NULL, 0),
('wedding-std-14',14, '상견례 장소 예약',                                 200, 'hallAndPlanner',        0, NULL, 0),
('wedding-std-15',15, '상견례 선물 준비',                                 190, 'hallAndPlanner',        0, NULL, 0),
('wedding-std-16',16, '상견례 진행',                                      180, 'hallAndPlanner',        0, NULL, 0),
('wedding-std-17',17, '웨딩 밴드(결혼반지) 투어 및 계약',                 170, 'studimeAndRing',        0, NULL, 0),
('wedding-std-18',18, '결혼반지 수령',                                    130, 'studimeAndRing',        0, NULL, 0),
('wedding-std-19',19, '신랑 촬영 예복 대여',                              140, 'studimeAndRing',        0, NULL, 0),
('wedding-std-20',20, '스튜디오 촬영 옷 준비',                            130, 'studioShoot',           0, NULL, 0),
('wedding-std-21',21, '스튜디오 촬영 소품 준비',                          125, 'studioShoot',           0, NULL, 0),
('wedding-std-22',22, '스튜디오 촬영 간식 준비',                          121, 'studioShoot',           0, NULL, 0),
('wedding-std-23',23, '스튜디오 촬영 헤어변형 예약',                      150, 'studioShoot',           0, NULL, 0),
('wedding-std-24',24, '스튜디오 촬영 부케 예약',                          130, 'studioShoot',           0, NULL, 0),
('wedding-std-25',25, '촬영 전 신랑 헤어/염색',                           123, 'studioShoot',           0, NULL, 0),
('wedding-std-26',26, '촬영 전 신부 헤어/염색',                           123, 'studioShoot',           0, NULL, 0),
('wedding-std-27',27, '스튜디오 촬영 진행',                               120, 'studioShoot',           1, '평일 촬영 진행 시 스튜디오 여유 및 작가 집중도 상승', 1),
('wedding-std-28',28, '스튜디오 원본/수정본 사진 셀렉',                   105, 'studioShoot',           0, NULL, 0),
('wedding-std-29',29, '신혼여행 항공편 예약',                             150, 'houseAndLiving',        0, NULL, 0),
('wedding-std-30',30, '신혼여행 숙소 예약',                               140, 'houseAndLiving',        0, NULL, 0),
('wedding-std-31',31, '신혼여행 렌터카 예약',                             100, 'houseAndLiving',        0, NULL, 0),
('wedding-std-32',32, '가전 품목 정리 및 견적 비교',                       90, 'houseAndLiving',        0, NULL, 0),
('wedding-std-33',33, '가구 품목 정리 및 매장 투어',                       85, 'houseAndLiving',        0, NULL, 0),
('wedding-std-34',34, '가전/가구 최종 계약',                               75, 'houseAndLiving',        0, NULL, 0),
('wedding-std-35',35, '신혼집 입주 청소 예약',                             70, 'houseAndLiving',        0, NULL, 0),
('wedding-std-36',36, '신혼집 이사 및 입주',                               60, 'houseAndLiving',        0, NULL, 0),
('wedding-std-37',37, '혼주 한복 상담 및 계약',                            60, 'studimeAndRing',        0, NULL, 0),
('wedding-std-38',38, '혼주 헤어/메이크업 예약',                           60, 'studimeAndRing',        0, NULL, 0),
('wedding-std-39',39, '청첩장 샘플 신청 및 수량 확정',                     55, 'invitationAndGuest',    0, NULL, 0),
('wedding-std-40',40, '종이 청첩장 인쇄 주문 및 수령',                     45, 'invitationAndGuest',    0, NULL, 0),
('wedding-std-41',41, '모바일 청첩장 제작',                                40, 'invitationAndGuest',    0, NULL, 0),
('wedding-std-42',42, '예상 하객 리스트 작성',                             45, 'invitationAndGuest',    0, NULL, 0),
('wedding-std-43',43, '청첩장 모임(청모) 일정 조율 및 진행',               40, 'invitationAndGuest',    0, NULL, 0),
('wedding-std-44',44, '축가 부탁 및 확인',                                 30, 'finalCheckAndCeremony', 0, NULL, 0),
('wedding-std-45',45, '축사 부탁 및 확인',                                 30, 'finalCheckAndCeremony', 0, NULL, 0),
('wedding-std-46',46, '사회자 섭외 및 확인',                               30, 'finalCheckAndCeremony', 0, NULL, 0),
('wedding-std-47',47, '부케 받을 친구 확인',                               30, 'finalCheckAndCeremony', 0, NULL, 0),
('wedding-std-48',48, '본식 드레스 최종 가봉',                             14, 'studimeAndRing',        1, '평일 가봉 권장 (주말은 예식 일정으로 가봉 예약 제한)', 0),
('wedding-std-49',49, '결혼식 음원(BGM) 및 식전 영상 확정',                14, 'finalCheckAndCeremony', 0, NULL, 0),
('wedding-std-50',50, '식권 도장 찍기 및 어린이 식권 준비',                 7, 'finalCheckAndCeremony', 0, NULL, 0),
('wedding-std-51',51, '감사 답례 봉투 및 당일 사례비 준비',                 5, 'finalCheckAndCeremony', 0, NULL, 0),
('wedding-std-52',52, '웨딩홀 최종 점검 체크리스트 회신',                   3, 'finalCheckAndCeremony', 0, NULL, 0),
('wedding-std-53',53, '웨딩 네일 및 식전 케어',                             2, 'finalCheckAndCeremony', 1, '예식 1~2일 전 평일 케어로 유지력 극대화', 0),
('wedding-std-54',54, '웨딩카 예약 및 기사 섭외',                          10, 'finalCheckAndCeremony', 0, NULL, 0),
('wedding-std-55',55, '가방순이 및 축의대 안내자 사전 동선 점검',           3, 'finalCheckAndCeremony', 0, NULL, 0),
('wedding-std-56',56, '신혼여행 짐 싸기',                                   2, 'finalCheckAndCeremony', 0, NULL, 0),
('wedding-std-57',57, '본식 당일 예식 진행',                                0, 'finalCheckAndCeremony', 0, NULL, 1);

-- 3.7.2 대한민국 표준 60대 결혼 예산 마스터 템플릿 (wedding_budget_master_items.dart)
INSERT INTO `preset_wedding_budget_templates`
(`id`, `order_index`, `budget_category`, `title`, `default_estimated_budget`, `default_deposit`, `default_balance`, `default_payer`, `tip`)
VALUES
-- 1. 상견례 & 양가 인사 (6)
('bdg-1',  1, 'greeting', '신부 측 첫인사 선물 및 식사비',                  350000,       0,   350000, 'groom', '한우 세트, 과일 바구니 또는 도라지 정과 등 첫인사 선물'),
('bdg-2',  2, 'greeting', '신랑 측 첫인사 선물 및 식사비',                  350000,       0,   350000, 'bride', '양주/전통주, 건강식품, 꽃바구니 등 첫인사 선물'),
('bdg-3',  3, 'greeting', '상견례 식사비 (룸 예약)',                        600000,  100000,   500000, 'joint', '독립 룸 한정식 또는 중식 코스 요리 (양가 6~8인 기준)'),
('bdg-4',  4, 'greeting', '상견례 양가 부모님 선물',                        300000,       0,   300000, 'joint', '맞춤 떡케이크, 고급 화과자 또는 프리미엄 티 세트'),
('bdg-5',  5, 'greeting', '상견례 교통비 (타지역 이동 시)',                 200000,       0,   200000, 'joint', 'KTX/SRT 왕복 승차권 및 현지 택시/주유비'),
('bdg-6',  6, 'greeting', '명절/기념일 양가 선물비',                        400000,       0,   400000, 'joint', '결혼 준비 기간 중 맞이하는 명절 양가 선물 예산'),
-- 2. 웨딩홀 & 식대 (8)
('bdg-7',  7, 'hallAndMeal', '웨딩홀 대관료 (생화 장식, 연출료 포함)',     5500000, 1000000,  4500000, 'joint', '홀 대관료, 기본 생화 장식, 음향/조명/특수 연출료 포함'),
('bdg-8',  8, 'hallAndMeal', '하객 보증 식대 (1인 식대 × 보증인원)',      18000000, 2000000, 16000000, 'joint', '1인 60,000원 × 300명 보증인원 기준 (예식 당일 정산)'),
('bdg-9',  9, 'hallAndMeal', '혼구용품비 (방명록, 성혼선언문, 장갑 등)',    150000,       0,   150000, 'joint', '방명록, 축의금 봉투, 성혼선언문 케이스, 흰 장갑 패키지'),
('bdg-10',10, 'hallAndMeal', '웨딩홀 음주류 추가 비용',                     600000,       0,   600000, 'joint', '식대에 주류 미포함 시 병당 추가 계산 예산'),
('bdg-11',11, 'hallAndMeal', '시식 식사비 (추가 인원 발생 시)',             150000,       0,   150000, 'joint', '웨딩홀 무료 시식권(보통 4~6인) 초과 인원 식대'),
('bdg-12',12, 'hallAndMeal', '웨딩홀 수수료 및 봉사료',                     300000,       0,   300000, 'joint', '예식 도우미, 폐백 수발료, 진행 봉사료 등'),
('bdg-13',13, 'hallAndMeal', '당일 주차권/주차 정산비',                     200000,       0,   200000, 'joint', '하객 무료 주차 시간 초과분 및 대형 전세버스 주차 지원'),
('bdg-14',14, 'hallAndMeal', '웨딩홀 보증인원 초과 식대 예비비',           1500000,       0,  1500000, 'joint', '예상 하객 대비 10~20% 초과 유입 시 추가 식대 버퍼'),
-- 3. 스튜디오 & 스냅 촬영 (10)
('bdg-15',15, 'studioShoot', '스튜디오 촬영 기본 계약금',                  1500000,  500000,  1000000, 'joint', '웨딩 리허설 촬영 20P 앨범 1권 + 20R 액자 1개 기본 계약'),
('bdg-16',16, 'studioShoot', '스튜디오 원본/수정본 데이터 구매비',          440000,       0,   440000, 'joint', '스튜디오 촬영 원본 전체 USB/다운로드 + 정밀 수정본 파일'),
('bdg-17',17, 'studioShoot', '앨범 페이지 추가 및 액자 업그레이드비',       500000,       0,   500000, 'joint', '사진 셀렉 시 페이지당 3~4만원 추가금 및 아크릴 액자 변경'),
('bdg-18',18, 'studioShoot', '스튜디오 촬영 드레스/턱시도 대여비',          600000,  200000,   400000, 'joint', '스튜디오 전용 풍성 1벌, 슬림 1벌, 컬러 1벌 + 턱시도 2벌'),
('bdg-19',19, 'studioShoot', '스튜디오 헬퍼 이모님 수고비 (현금)',          250000,       0,   250000, 'joint', '촬영 당일 착용 보조 및 피팅 도우미 (현금 봉투 준비, 5시간 기준)'),
('bdg-20',20, 'studioShoot', '헤어변형 출장비 및 시간 추가금',              350000,  100000,   250000, 'joint', '스튜디오 현장 헤어 아티스트 3~4시간 출장 (웨이브/반묶음/로우번)'),
('bdg-21',21, 'studioShoot', '촬영 생화 부케 및 서브 부케비',               250000,       0,   250000, 'joint', '메인 화이트 부케 + 컬러 서브 부케 + 한송이 꽃/헤어 생화 피스'),
('bdg-22',22, 'studioShoot', '촬영 당일 간식 및 스태프 도시락',             120000,       0,   120000, 'joint', '작가님, 헬퍼 이모님, 헤어변형 쌤, 신랑신부 한입 과일/샌드위치'),
('bdg-23',23, 'studioShoot', '야외 스냅 촬영 대관료 및 작가 출장비',        400000,  100000,   300000, 'joint', '제주도 또는 서울 숲/노을 야외 로케이션 촬영 시 장소/작가비'),
('bdg-24',24, 'studioShoot', '스튜디오 촬영 캐주얼 의상/소품 구매비',       200000,       0,   200000, 'joint', '커플 시밀러룩, 컨버스 운동화, 비눗방울, 풍선, 블랙 드레스'),
-- 4. 드레스 & 턱시도 & 예복 (8)
('bdg-25',25, 'dressAndSuit', '드레스 투어 피팅비 (샵당 5~10만원)',         200000,       0,   200000, 'joint', '3~4개 드레스샵 투어 피팅비 (샵당 5만원 현금/계좌이체)'),
('bdg-26',26, 'dressAndSuit', '본식 드레스 기본 대여료',                   2200000,  500000,  1700000, 'joint', '본식 웨딩 드레스 + 베일 + 티아라/헤어밴드 + 웨딩슈즈 대여'),
('bdg-27',27, 'dressAndSuit', '본식 드레스 라벨 업그레이드(블랙라벨 등) 추가금', 600000, 0,   600000, 'joint', '프리미엄 신상/골드라벨/블랙라벨 선택 시 현장 추가 비용'),
('bdg-28',28, 'dressAndSuit', '본식 헬퍼 이모님 수고비 (현금)',             250000,       0,   250000, 'joint', '본식 당일 샵-웨딩홀 동행 및 예식 연출 보조 (폐백 진행 시 +5만)'),
('bdg-29',29, 'dressAndSuit', '신랑 맞춤 예복/턱시도 구매 및 대여비',      1500000,  500000,  1000000, 'bride', '이태리/영국 수입 원단 맞춤 정장 1벌 + 촬영용 턱시도 2벌 대여'),
('bdg-30',30, 'dressAndSuit', '신랑 수제화 및 셔츠/타이 액세서리',          350000,       0,   350000, 'bride', '천연 소가죽 수제화 + 맞춤 셔츠 2벌 + 보타이/넥타이/커프스링크'),
('bdg-31',31, 'dressAndSuit', '2부(피로연) 드레스 또는 정장 대여비',        400000,  100000,   300000, 'joint', '피로연 하객 인사용 이브닝 드레스, 칵테일 원피스 또는 정장 대여'),
('bdg-32',32, 'dressAndSuit', '가봉 스냅 촬영비',                           500000,  100000,   400000, 'joint', '드레스샵 가봉 현장에서 1~2시간 진행하는 프라이빗 감성 스냅'),
-- 5. 헤어 & 메이크업 & 케어 (6)
('bdg-33',33, 'hairAndBeauty', '본식 신랑/신부 메이크업 & 헤어',            750000,  200000,   550000, 'joint', '본식 당일 청담 뷰티샵 신랑/신부 헤어 스타일링 및 메이크업'),
('bdg-34',34, 'hairAndBeauty', '얼리 스타트(새벽 출발) 추가비',             100000,       0,   100000, 'joint', '오전/낮 예식으로 오전 6시~7시 이전 샵 스타트 시 발생하는 할증'),
('bdg-35',35, 'hairAndBeauty', '혼주(양가 어머님/아버님) 헤어 & 메이크업',  700000,  200000,   500000, 'joint', '양가 부모님 4인 기준 (어머님 헤어 업스타일/메이크업, 아버님 연출)'),
('bdg-36',36, 'hairAndBeauty', '직계 가족/형제자매 헤어 & 메이크업',        300000,       0,   300000, 'joint', '형제, 자매, 조부모님 등 추가 직계 가족 스타일링 예산'),
('bdg-37',37, 'hairAndBeauty', '신부 웨딩 네일 & 페디큐어',                 150000,       0,   150000, 'bride', '반지 교환 컷 및 부케 컷용 화이트/누드 시럽 젤네일 & 파츠'),
('bdg-38',38, 'hairAndBeauty', '식전 피부관리 및 신랑 커트/염색',           500000,       0,   500000, 'joint', '본식 2~4주 전 윤곽/수분 에스테틱 5회권 및 신랑 다운펌/커트'),
-- 6. 본식 스냅 & DVD & 부대 연출 (7)
('bdg-39',39, 'ceremonyDirecting', '본식 원판 및 스냅 촬영 계약비',        1200000,  300000,   900000, 'joint', '대기실-본식-원판-폐백/피로연 촬영 + 앨범 3권 (부모님 양가 전달용)'),
('bdg-40',40, 'ceremonyDirecting', '본식 스냅 작가 추가(2인 촬영) 옵션비',  400000,  100000,   300000, 'joint', '신부대기실 & 로비 하객맞이 동시 커버를 위한 대표/수석 2인 촬영'),
('bdg-41',41, 'ceremonyDirecting', '본식 4K/FHD DVD 영상 제작비',           850000,  200000,   650000, 'joint', '1인 3캠 4K 다큐멘터리 + 하이라이트 영상 + 양가 부모님 인터뷰'),
('bdg-42',42, 'ceremonyDirecting', '아이폰 서브 스냅 계약비',               350000,  100000,   250000, 'joint', '인스타 릴스 및 당일 에어드랍 전송을 위한 전문 아이폰 스냅'),
('bdg-43',43, 'ceremonyDirecting', '본식 웨딩 생화 부케 & 부토니에 & 코사지(6개)', 300000, 0,  300000, 'joint', '신부 메인 부케 + 신랑 부토니에 + 양가 부모님 및 사회자 코사지 6개'),
('bdg-44',44, 'ceremonyDirecting', '전문 사회자 섭외비',                    350000,  100000,   250000, 'joint', '아나운서 출신 전문 MC 섭외 (사전 식순 미팅 및 당일 리허설)'),
('bdg-45',45, 'ceremonyDirecting', '축가 및 연주(재즈/현악 3중주) 섭외비',  400000,  100000,   300000, 'joint', '예식 전 로비 연주 및 입장/행진 라이브 피아노/현악 3중주 연주'),
-- 7. 혼수 & 가전 & 가구 (6)
('bdg-46',46, 'homeAndAppliances', '필수 대형가전 (냉장고, TV, 세탁기, 건조기 등)', 12000000, 3000000, 9000000, 'joint', '오브제/비스포크 4도어 냉장고, 75인치 TV, 워시타워, 식기세척기 패키지'),
('bdg-47',47, 'homeAndAppliances', '필수 소형가전 (청소기, 밥솥, 전자레인지 등)',    2200000,  500000, 1700000, 'joint', '무선 청소기/로봇청소기, IH 압력밥솥, 에어프라이어, 스팀다리미'),
('bdg-48',48, 'homeAndAppliances', '침실 가구 (침대 매트리스, 프레임, 협탁)',        4500000, 1000000, 3500000, 'joint', '라지킹/이스턴킹 프리미엄 매트리스 및 패브릭/원목 조명 프레임'),
('bdg-49',49, 'homeAndAppliances', '거실/주방 가구 (소파, 식탁 세트, 거실장)',       3800000,  800000, 3000000, 'joint', '4인 가죽/기능성 패브릭 소파 + 세라믹/원목 4~6인용 식탁 세트'),
('bdg-50',50, 'homeAndAppliances', '침구류 및 패브릭 (이불 세트, 커튼/블라인드)',    1200000,  300000,  900000, 'joint', '구스다운 사계절 이불솜/차렵이불 + 거실 쉬폰/암막 이중 커튼 시공'),
('bdg-51',51, 'homeAndAppliances', '주방 식기류 및 조리도구 세트',                    900000,       0,  900000, 'joint', '도자기 홈세트 (4인), 인덕션용 냄비 세트, 칼/도마, 커트러리'),
-- 8. 예물 & 예단 & 답례 (9)
('bdg-52',52, 'giftsAndFavors', '웨딩 밴드 (결혼 커플링)',                  3500000, 1000000, 2500000, 'joint', '백화점 하이엔드 또는 청담 디자이너 샵 플래티넘/골드 웨딩밴드'),
('bdg-53',53, 'giftsAndFavors', '다이아몬드 반지 또는 프로포즈 링',         2800000,  800000, 2000000, 'groom', 'GIA 3부~5부 다이아몬드 프로포즈 링'),
('bdg-54',54, 'giftsAndFavors', '신랑/신부 예물 시계 또는 가방',            6000000, 2000000, 4000000, 'joint', '신랑 오토매틱 예물 시계 또는 신부 클래식 명품 백'),
('bdg-55',55, 'giftsAndFavors', '양가 어머님 혼주 맞춤/대여 한복',          1200000,  300000,  900000, 'joint', '청담/종로 본식 고급 본견 실크 한복 대여 (신랑 측 푸른빛, 신부 측 붉은빛)'),
('bdg-56',56, 'giftsAndFavors', '양가 아버님 맞춤 정장 및 넥타이',          1200000,  300000,  900000, 'joint', '양가 아버님 본식 셔츠/정장 맞춤 또는 프리미엄 넥타이 선물'),
('bdg-57',57, 'giftsAndFavors', '청첩장 인쇄 및 모바일 청첩장 제작비',       350000,  350000,       0, 'joint', '종이 청첩장 300매 인쇄 + 봉투/스티커 + 모바일 청첩장 무료 제작'),
('bdg-58',58, 'giftsAndFavors', '청첩장 모임(청모) 식사비',                 1500000,       0, 1500000, 'joint', '직장 동료, 지인, 친구 청첩장 전달 식사 모임 (10~15회 기준)'),
('bdg-59',59, 'giftsAndFavors', '본식 당일 하객 답례품 및 답례 봉투',        500000,       0,  500000, 'joint', '식사 안 하시고 가시는 하객용 답례품(쿠키/와인/홍삼) 및 현금 봉투'),
('bdg-60',60, 'giftsAndFavors', '당일 도우미(가방순이, 축의대 안내, 사회, 축가) 사례비', 700000, 0, 700000, 'joint', '축의대 접수 2인, 가방순이, 친구 축가/사회자 수고 감사 봉투 (각 10~20만)');

-- 3.7.3 본식 후 정산 & 답례 기본 6대 프리셋 (wedding_extras_models.dart)
INSERT INTO `preset_wedding_after_tasks` (`id`, `title`, `sort_order`) VALUES
('after-1', '사회자 / 축가 / 주례 수고비 정산',                         1),
('after-2', '헬퍼 이모님 / 부케순이 / 가방순이 수고비 및 선물 전달',     2),
('after-3', '멀리서 온 하객 차비(교통비) 송금 확인',                     3),
('after-4', '신혼여행 경비 최종 정산 (카드 결제일 잔고 확인)',           4),
('after-5', '직장 및 지인 답례품 전달 체크',                             5),
('after-6', '양가 부모님 감사 인사 및 식사',                             6);
```

---


## 4. Spring Boot 3 (JPA / Hibernate) 엔티티 및 REST API 통합 명세

> **기준 스택**: Java 21 (LTS), Spring Boot 3.4.x, Spring Data JPA (Hibernate 6.6+), Spring Security 6 + JWT, MariaDB Connector/J (`mariadb-java-client`), Lombok, Flyway (DDL 버전 관리).
> **언니(백엔드)를 위한 설계 원칙**:
> - 모든 테이블은 `BaseEntity`를 상속하여 `created_at`, `updated_at`, `is_deleted`, `deleted_at` 감사 및 Soft Delete를 통일합니다.
> - Hibernate 6의 `@SQLRestriction("is_deleted = 0")`을 적용하여 일반 조회 시 삭제된 레코드가 자동 필터링되며, 휴지통/30일 유예 복구 전용 쿼리는 Native Query 또는 별도 조회 메서드로 접근합니다.
> - MariaDB `JSON` 컬럼은 Hibernate 6 네이티브 `@JdbcTypeCode(SqlTypes.JSON)`을 사용하여 별도 Converter 없이 `List<String>`, `Map<String, Object>` 등으로 직접 직렬화/역직렬화합니다.
> - 모든 금액(`BIGINT`), 정산 계산, 권한 검사(`HOST`/`SUB_HOST`/`MEMBER`), 닉네임 금칙어·유니크 핸들 검증은 **반드시 서버에서 최종 검증(OWASP §9-8)** 합니다.

---

### 4.1 공통 기반 설정 (`application.yml`, `BaseEntity`, 공통 Enum)

#### 4.1.1 Spring Boot `application.yml` (MariaDB utf8mb4 + JPA 권장 설정)

```yaml
spring:
  datasource:
    url: jdbc:mariadb://${DB_HOST:localhost}:${DB_PORT:3306}/haruchip?useUnicode=true&characterEncoding=utf8mb4&serverTimezone=Asia/Seoul
    username: ${DB_USERNAME:haruchip_app}
    password: ${DB_PASSWORD}
    driver-class-name: org.mariadb.jdbc.Driver
    hikari:
      maximum-pool-size: 20
      minimum-idle: 5
      connection-timeout: 10000
      idle-timeout: 300000
  jpa:
    hibernate:
      ddl-auto: validate
    properties:
      hibernate:
        dialect: org.hibernate.dialect.MariaDBDialect
        format_sql: true
        default_batch_fetch_size: 100
        jdbc:
          time_zone: Asia/Seoul
    open-in-view: false
  flyway:
    enabled: true
    baseline-on-migrate: true
    locations: classpath:db/migration
```

#### 4.1.2 `BaseEntity.java` 및 `JpaAuditingConfig.java`

```java
package com.haruchip.api.common.entity;

import jakarta.persistence.Column;
import jakarta.persistence.EntityListeners;
import jakarta.persistence.MappedSuperclass;
import lombok.Getter;
import org.springframework.data.annotation.CreatedDate;
import org.springframework.data.annotation.LastModifiedDate;
import org.springframework.data.jpa.domain.support.AuditingEntityListener;

import java.time.LocalDateTime;

@Getter
@MappedSuperclass
@EntityListeners(AuditingEntityListener.class)
public abstract class BaseEntity {

    @CreatedDate
    @Column(name = "created_at", nullable = false, updatable = false, columnDefinition = "DATETIME(3)")
    private LocalDateTime createdAt;

    @LastModifiedDate
    @Column(name = "updated_at", nullable = false, columnDefinition = "DATETIME(3)")
    private LocalDateTime updatedAt;

    @Column(name = "is_deleted", nullable = false, columnDefinition = "TINYINT(1) DEFAULT 0")
    private boolean deleted = false;

    @Column(name = "deleted_at", columnDefinition = "DATETIME(3)")
    private LocalDateTime deletedAt;

    public void softDelete() {
        this.deleted = true;
        this.deletedAt = LocalDateTime.now();
    }

    public void restore() {
        this.deleted = false;
        this.deletedAt = null;
    }
}
```

```java
package com.haruchip.api.common.config;

import org.springframework.context.annotation.Configuration;
import org.springframework.data.jpa.repository.config.EnableJpaAuditing;

@Configuration
@EnableJpaAuditing
public class JpaAuditingConfig {
}
```

#### 4.1.3 도메인 공통 Enum 정의 (`com.haruchip.api.common.enums`)

```java
package com.haruchip.api.common.enums;

public enum FriendStatus { pending, incoming, accepted, blocked }
public enum GroupRole { HOST, SUB_HOST, MEMBER }
public enum InvitationStatus { PENDING, ACCEPTED, REJECTED }
public enum SettlementStatus { DRAFT, CONFIRMED }
public enum DdayType { countdown, countup, anniversary, none }
public enum ScheduleSource { personal, google, naver }
public enum KanbanStatus { todo, inProgress, done }
public enum PlanPriority { low, medium, high }
public enum EventReminder { none, onTime, before10m, before30m, before1h, before1d9am, before3d, before1w }
public enum RepeatType { none, daily, weekly, monthly, yearly }
public enum TrashEntityType { plan, goal, appointment, routine, diary, settlement, notice, vote, event, room, category, exam, birthday }
public enum MilitaryBranch { army, marines, navy, airForce, publicService }
public enum MilitaryLeaveType { regular, reward, overnight, outing, custom }
public enum ExamType { qualification, midterm, finalExam, custom }
public enum ExamStageType { application, writtenTest, writtenResult, practicalTest, finalResult }
public enum BabyGender { boy, girl, none }
public enum BabyCareLogType { feeding, babyFood, sleep, diaper }
public enum BirthdayAvatarType { photo, emoji, customAvatar }
public enum FandomBiasRank { first, second, third, member }
public enum SoloMode { selfCare, crush }
public enum ScheduleTransportType { none, flight, train }
public enum WeddingStage { hallAndPlanner, studimeAndRing, studioShoot, houseAndLiving, invitationAndGuest, finalCheckAndCeremony }
public enum WeddingBudgetCategory { greeting, hallAndMeal, studioShoot, dressAndSuit, hairAndBeauty, ceremonyDirecting, homeAndAppliances, giftsAndFavors }
public enum ExpensePayer { groom, bride, joint }
public enum BudgetPaymentStatus { pending, contracted, fullyPaid }
public enum WeddingPaymentMethod { creditCard, debitCard, bankTransfer, cash }
public enum WeddingExpensePhase { preWedding, postWedding }
public enum GoalType { yearly, monthly, bucket }
public enum GoalStatus { notStarted, inProgress, completed }
public enum HighlighterColor { none, yellow, mint, pink }
```

---

### 4.2 JPA `@Entity` 전체 1:1 매핑 명세 (전 91개 테이블 완비)

#### 4.2.1 핵심 5대 도메인 & 인증 · 설정 · 알림 엔티티 (12개 테이블)

```java
// 1. users (핵심 도메인 ①: AppUser)
package com.haruchip.api.domain.user.entity;

import com.haruchip.api.common.entity.BaseEntity;
import jakarta.persistence.*;
import lombok.*;
import org.hibernate.annotations.SQLRestriction;
import java.time.LocalDateTime;

@Entity
@Table(name = "users")
@SQLRestriction("is_deleted = 0")
@Getter @NoArgsConstructor(access = AccessLevel.PROTECTED) @AllArgsConstructor @Builder
public class User extends BaseEntity {
    @Id
    @Column(name = "id", length = 36, nullable = false)
    private String id;

    @Column(name = "email", length = 255, nullable = false)
    private String email;

    @Column(name = "provider", length = 30, nullable = false)
    private String provider;

    @Column(name = "provider_subject_id", length = 128)
    private String providerSubjectId;

    @Column(name = "nickname", length = 30, nullable = false)
    private String nickname;

    @Column(name = "tag", length = 4, nullable = false, columnDefinition = "CHAR(4)")
    private String tag;

    @Column(name = "full_handle", length = 40, insertable = false, updatable = false)
    private String fullHandle;

    @Column(name = "profile_image_url", length = 1000)
    private String profileImageUrl;

    @Column(name = "avatar_icon", length = 64, nullable = false)
    private String avatarIcon;

    @Column(name = "user_unique_code", length = 32, unique = true)
    private String userUniqueCode;

    @Column(name = "marketing_agreed_at", columnDefinition = "DATETIME(3)")
    private LocalDateTime marketingAgreedAt;

    @Column(name = "last_login_at", columnDefinition = "DATETIME(3)")
    private LocalDateTime lastLoginAt;
}

// 2. user_legal_consents
@Entity
@Table(name = "user_legal_consents")
@SQLRestriction("is_deleted = 0")
@Getter @NoArgsConstructor(access = AccessLevel.PROTECTED) @AllArgsConstructor @Builder
public class UserLegalConsent extends BaseEntity {
    @Id @GeneratedValue(strategy = GenerationType.IDENTITY)
    private Long id;

    @OneToOne(fetch = FetchType.LAZY)
    @JoinColumn(name = "user_id", nullable = false, unique = true)
    private User user;

    @Column(name = "service_terms_agreed", nullable = false)
    private boolean serviceTermsAgreed;

    @Column(name = "service_terms_version", length = 20, nullable = false)
    private String serviceTermsVersion;

    @Column(name = "privacy_policy_agreed", nullable = false)
    private boolean privacyPolicyAgreed;

    @Column(name = "privacy_policy_version", length = 20, nullable = false)
    private String privacyPolicyVersion;

    @Column(name = "required_terms_agreed_at", columnDefinition = "DATETIME(3)")
    private LocalDateTime requiredTermsAgreedAt;

    @Column(name = "marketing_agreed", nullable = false)
    private boolean marketingAgreed;

    @Column(name = "marketing_agreed_at", columnDefinition = "DATETIME(3)")
    private LocalDateTime marketingAgreedAt;
}

// 3. user_settings
@Entity
@Table(name = "user_settings")
@SQLRestriction("is_deleted = 0")
@Getter @NoArgsConstructor(access = AccessLevel.PROTECTED) @AllArgsConstructor @Builder
public class UserSetting extends BaseEntity {
    @Id @GeneratedValue(strategy = GenerationType.IDENTITY)
    private Long id;

    @OneToOne(fetch = FetchType.LAZY)
    @JoinColumn(name = "user_id", nullable = false, unique = true)
    private User user;

    @Column(name = "dashboard_view_mode", length = 20, nullable = false)
    private String dashboardViewMode;

    @Column(name = "app_font_family", length = 32, nullable = false)
    private String appFontFamily;

    @Column(name = "app_font_size", length = 20, nullable = false)
    private String appFontSize;

    @Column(name = "calendar_font_size", length = 10, nullable = false)
    private String calendarFontSize;

    @Column(name = "calendar_font_weight", length = 16, nullable = false)
    private String calendarFontWeight;

    @Column(name = "calendar_show_time", nullable = false)
    private boolean calendarShowTime;

    @Column(name = "calendar_compact_time_event", nullable = false)
    private boolean calendarCompactTimeEvent;

    @Column(name = "calendar_show_lunar", nullable = false)
    private boolean calendarShowLunar;

    @Column(name = "calendar_start_on_monday", nullable = false)
    private boolean calendarStartOnMonday;

    @Column(name = "calendar_scroll_direction", length = 16, nullable = false)
    private String calendarScrollDirection;

    @Column(name = "calendar_theme_color_name", length = 40, nullable = false)
    private String calendarThemeColorName;

    @Column(name = "calendar_has_seen_onboarding", nullable = false)
    private boolean calendarHasSeenOnboarding;

    @Column(name = "google_calendar_enabled", nullable = false)
    private boolean googleCalendarEnabled;

    @Column(name = "google_target_calendar_id", length = 128, nullable = false)
    private String googleTargetCalendarId;

    @Column(name = "naver_calendar_enabled", nullable = false)
    private boolean naverCalendarEnabled;

    @Column(name = "naver_target_calendar_id", length = 128, nullable = false)
    private String naverTargetCalendarId;

    @Column(name = "calendar_sync_interval", length = 20, nullable = false)
    private String calendarSyncInterval;

    @Column(name = "push_enabled", nullable = false)
    private boolean pushEnabled;

    @Column(name = "daily_briefing_time", length = 5, nullable = false, columnDefinition = "CHAR(5)")
    private String dailyBriefingTime;

    @Column(name = "sound_enabled", nullable = false)
    private boolean soundEnabled;

    @Column(name = "vibration_enabled", nullable = false)
    private boolean vibrationEnabled;

    @Column(name = "perm_notification", nullable = false)
    private boolean permNotification;

    @Column(name = "perm_photos", nullable = false)
    private boolean permPhotos;

    @Column(name = "perm_photos_limited", nullable = false)
    private boolean permPhotosLimited;

    @Column(name = "perm_camera", nullable = false)
    private boolean permCamera;

    @Column(name = "perm_calendar", nullable = false)
    private boolean permCalendar;

    @Column(name = "perm_settlement", nullable = false)
    private boolean permSettlement;
}

// 4. user_oauth_tokens
@Entity
@Table(name = "user_oauth_tokens")
@SQLRestriction("is_deleted = 0")
@Getter @NoArgsConstructor(access = AccessLevel.PROTECTED) @AllArgsConstructor @Builder
public class UserOAuthToken extends BaseEntity {
    @Id @GeneratedValue(strategy = GenerationType.IDENTITY)
    private Long id;

    @ManyToOne(fetch = FetchType.LAZY)
    @JoinColumn(name = "user_id", nullable = false)
    private User user;

    @Column(name = "provider", length = 30, nullable = false)
    private String provider;

    @Column(name = "access_token_encrypted", nullable = false, columnDefinition = "TEXT")
    private String accessTokenEncrypted;

    @Column(name = "refresh_token_encrypted", columnDefinition = "TEXT")
    private String refreshTokenEncrypted;

    @Column(name = "token_expires_at", columnDefinition = "DATETIME(3)")
    private LocalDateTime tokenExpiresAt;

    @Column(name = "scope", length = 500)
    private String scope;
}

// 5. friend_relationships (핵심 도메인 ②: FriendRelationship)
@Entity
@Table(name = "friend_relationships")
@SQLRestriction("is_deleted = 0")
@Getter @NoArgsConstructor(access = AccessLevel.PROTECTED) @AllArgsConstructor @Builder
public class FriendRelationship extends BaseEntity {
    @Id
    @Column(name = "id", length = 36, nullable = false)
    private String id;

    @ManyToOne(fetch = FetchType.LAZY)
    @JoinColumn(name = "user_id", nullable = false)
    private User user;

    @ManyToOne(fetch = FetchType.LAZY)
    @JoinColumn(name = "target_user_id", nullable = false)
    private User targetUser;

    @Enumerated(EnumType.STRING)
    @Column(name = "status", length = 20, nullable = false)
    private FriendStatus status;

    @Column(name = "alias", length = 40)
    private String alias;
}

// 6. category_partner_links
@Entity
@Table(name = "category_partner_links")
@SQLRestriction("is_deleted = 0")
@Getter @NoArgsConstructor(access = AccessLevel.PROTECTED) @AllArgsConstructor @Builder
public class CategoryPartnerLink extends BaseEntity {
    @Id
    @Column(name = "id", length = 36, nullable = false)
    private String id;

    @Column(name = "category_key", length = 30, nullable = false)
    private String categoryKey;

    @Column(name = "room_id", length = 100, nullable = false, unique = true)
    private String roomId;

    @ManyToOne(fetch = FetchType.LAZY)
    @JoinColumn(name = "user_a_id", nullable = false)
    private User userA;

    @ManyToOne(fetch = FetchType.LAZY)
    @JoinColumn(name = "user_b_id", nullable = false)
    private User userB;

    @JdbcTypeCode(SqlTypes.JSON)
    @Column(name = "shared_metadata", columnDefinition = "JSON")
    private Map<String, Object> sharedMetadata;

    @Column(name = "connected_at", nullable = false, columnDefinition = "DATETIME(3)")
    private LocalDateTime connectedAt;
}

// 7. categories
@Entity
@Table(name = "categories")
@SQLRestriction("is_deleted = 0")
@Getter @NoArgsConstructor(access = AccessLevel.PROTECTED) @AllArgsConstructor @Builder
public class Category extends BaseEntity {
    @Id
    @Column(name = "id", length = 36, nullable = false)
    private String id;

    @ManyToOne(fetch = FetchType.LAZY)
    @JoinColumn(name = "user_id", nullable = false)
    private User user;

    @Column(name = "category_key", length = 32, nullable = false)
    private String categoryKey;

    @Column(name = "name", length = 60, nullable = false)
    private String name;

    @Column(name = "icon", length = 128, nullable = false)
    private String icon;

    @Column(name = "sort_order", nullable = false)
    private int sortOrder;

    @Column(name = "is_initialized", nullable = false)
    private boolean initialized;

    @Column(name = "show_visual_card", nullable = false)
    private boolean showVisualCard;

    @Column(name = "fill_calendar_label_bg", nullable = false)
    private boolean fillCalendarLabelBg;

    @Column(name = "bg_type", length = 20, nullable = false)
    private String bgType;

    @JdbcTypeCode(SqlTypes.JSON)
    @Column(name = "bg_color_values_json", nullable = false, columnDefinition = "JSON")
    private List<String> bgColorValues;

    @Column(name = "bg_image_url", length = 1000)
    private String bgImageUrl;

    @JdbcTypeCode(SqlTypes.JSON)
    @Column(name = "bg_decorations_json", columnDefinition = "JSON")
    private List<Map<String, Object>> bgDecorations;

    @Column(name = "typo_font_family", length = 40, nullable = false)
    private String typoFontFamily;

    @Column(name = "typo_text_color", length = 16, nullable = false)
    private String typoTextColor;

    @Column(name = "typo_font_size", precision = 5, scale = 2, nullable = false)
    private BigDecimal typoFontSize;

    @Column(name = "typo_opacity", precision = 4, scale = 2, nullable = false)
    private BigDecimal typoOpacity;

    @Column(name = "typo_position", length = 20, nullable = false)
    private String typoPosition;

    @Column(name = "skin_theme_id", length = 50)
    private String skinThemeId;

    @JdbcTypeCode(SqlTypes.JSON)
    @Column(name = "skin_theme_json", columnDefinition = "JSON")
    private Map<String, Object> skinThemeJson;

    @Column(name = "is_dashboard_hidden", nullable = false)
    private boolean dashboardHidden;

    @Column(name = "hidden_at", columnDefinition = "DATETIME(3)")
    private LocalDateTime hiddenAt;
}

// 8. category_custom_tags
@Entity
@Table(name = "category_custom_tags")
@SQLRestriction("is_deleted = 0")
@Getter @NoArgsConstructor(access = AccessLevel.PROTECTED) @AllArgsConstructor @Builder
public class CategoryCustomTag extends BaseEntity {
    @Id @GeneratedValue(strategy = GenerationType.IDENTITY)
    private Long id;

    @ManyToOne(fetch = FetchType.LAZY)
    @JoinColumn(name = "user_id", nullable = false)
    private User user;

    @Column(name = "category_key", length = 32, nullable = false)
    private String categoryKey;

    @Column(name = "tag_name", length = 50, nullable = false)
    private String tagName;
}

// 9. unified_schedules (핵심 도메인 ④: UnifiedScheduleItem + PlanItem 통합)
@Entity
@Table(name = "unified_schedules")
@SQLRestriction("is_deleted = 0")
@Getter @NoArgsConstructor(access = AccessLevel.PROTECTED) @AllArgsConstructor @Builder
public class UnifiedSchedule extends BaseEntity {
    @Id
    @Column(name = "id", length = 36, nullable = false)
    private String id;

    @ManyToOne(fetch = FetchType.LAZY)
    @JoinColumn(name = "user_id", nullable = false)
    private User user;

    @ManyToOne(fetch = FetchType.LAZY)
    @JoinColumn(name = "category_id")
    private Category category;

    @Column(name = "category_key", length = 32, nullable = false)
    private String categoryKey;

    @ManyToOne(fetch = FetchType.LAZY)
    @JoinColumn(name = "group_id")
    private GroupRoom groupRoom;

    @Column(name = "title", length = 200, nullable = false)
    private String title;

    @Column(name = "start_date", nullable = false, columnDefinition = "DATETIME(3)")
    private LocalDateTime startDate;

    @Column(name = "end_date", nullable = false, columnDefinition = "DATETIME(3)")
    private LocalDateTime endDate;

    @Column(name = "is_all_day", nullable = false)
    private boolean allDay;

    @Column(name = "label_color_hex", length = 16, nullable = false)
    private String labelColorHex;

    @Column(name = "fill_label_background", nullable = false)
    private boolean fillLabelBackground;

    @Enumerated(EnumType.STRING)
    @Column(name = "dday_type", length = 20, nullable = false)
    private DdayType ddayType;

    @Column(name = "is_common_group_event", nullable = false)
    private boolean commonGroupEvent;

    @Enumerated(EnumType.STRING)
    @Column(name = "source", length = 20, nullable = false)
    private ScheduleSource source;

    @Column(name = "is_public", nullable = false)
    private boolean isPublic;

    @Enumerated(EnumType.STRING)
    @Column(name = "kanban_status", length = 20, nullable = false)
    private KanbanStatus kanbanStatus;

    @Enumerated(EnumType.STRING)
    @Column(name = "priority", length = 16, nullable = false)
    private PlanPriority priority;

    @Enumerated(EnumType.STRING)
    @Column(name = "reminder", length = 24, nullable = false)
    private EventReminder reminder;

    @Column(name = "sync_google", nullable = false)
    private boolean syncGoogle;

    @Column(name = "sync_naver", nullable = false)
    private boolean syncNaver;

    @Column(name = "sync_haruchip", nullable = false)
    private boolean syncHaruchip;

    @Column(name = "external_google_event_id", length = 255)
    private String externalGoogleEventId;

    @Column(name = "external_naver_event_id", length = 255)
    private String externalNaverEventId;

    @Column(name = "location", length = 255)
    private String location;

    @Column(name = "memo", columnDefinition = "TEXT")
    private String memo;

    @Column(name = "photo_url", length = 1000)
    private String photoUrl;

    @Column(name = "is_predicted", nullable = false)
    private boolean predicted;

    @JdbcTypeCode(SqlTypes.JSON)
    @Column(name = "participant_uids_json", columnDefinition = "JSON")
    private List<String> participantUids;

    @JdbcTypeCode(SqlTypes.JSON)
    @Column(name = "exam_timeline_json", columnDefinition = "JSON")
    private List<Map<String, Object>> examTimeline;

    @Column(name = "source_entity_type", length = 32)
    private String sourceEntityType;

    @Column(name = "source_entity_id", length = 36)
    private String sourceEntityId;

    @OneToOne(mappedBy = "schedule", cascade = CascadeType.ALL, orphanRemoval = true)
    private ScheduleRepeatRule repeatRule;
}

// 10. schedule_repeat_rules
@Entity
@Table(name = "schedule_repeat_rules")
@SQLRestriction("is_deleted = 0")
@Getter @NoArgsConstructor(access = AccessLevel.PROTECTED) @AllArgsConstructor @Builder
public class ScheduleRepeatRule extends BaseEntity {
    @Id @GeneratedValue(strategy = GenerationType.IDENTITY)
    private Long id;

    @OneToOne(fetch = FetchType.LAZY)
    @JoinColumn(name = "schedule_id", nullable = false, unique = true)
    private UnifiedSchedule schedule;

    @Enumerated(EnumType.STRING)
    @Column(name = "repeat_type", length = 16, nullable = false)
    private RepeatType repeatType;

    @JdbcTypeCode(SqlTypes.JSON)
    @Column(name = "weekdays_json", columnDefinition = "JSON")
    private List<Integer> weekdays;

    @JdbcTypeCode(SqlTypes.JSON)
    @Column(name = "days_of_month_json", columnDefinition = "JSON")
    private List<Integer> daysOfMonth;

    @JdbcTypeCode(SqlTypes.JSON)
    @Column(name = "days_of_year_json", columnDefinition = "JSON")
    private List<String> daysOfYear;

    @Column(name = "repeat_end_date")
    private LocalDate repeatEndDate;
}

// 11. trash_items (핵심 도메인 ⑤: TrashItem)
@Entity
@Table(name = "trash_items")
@SQLRestriction("is_deleted = 0")
@Getter @NoArgsConstructor(access = AccessLevel.PROTECTED) @AllArgsConstructor @Builder
public class TrashItem extends BaseEntity {
    @Id
    @Column(name = "id", length = 64, nullable = false)
    private String id;

    @ManyToOne(fetch = FetchType.LAZY)
    @JoinColumn(name = "user_id", nullable = false)
    private User user;

    @Enumerated(EnumType.STRING)
    @Column(name = "entity_type", length = 24, nullable = false)
    private TrashEntityType entityType;

    @Column(name = "original_entity_id", length = 64)
    private String originalEntityId;

    @Column(name = "original_title", length = 200, nullable = false)
    private String originalTitle;

    @Column(name = "category_key", length = 32)
    private String categoryKey;

    @Column(name = "room_id", length = 36)
    private String roomId;

    @Column(name = "author_name", length = 60)
    private String authorName;

    @JdbcTypeCode(SqlTypes.JSON)
    @Column(name = "original_data_json", nullable = false, columnDefinition = "JSON")
    private Map<String, Object> originalData;

    @Column(name = "expires_at", nullable = false, columnDefinition = "DATETIME(3)")
    private LocalDateTime expiresAt;
}

// 12. notifications
@Entity
@Table(name = "notifications")
@SQLRestriction("is_deleted = 0")
@Getter @NoArgsConstructor(access = AccessLevel.PROTECTED) @AllArgsConstructor @Builder
public class Notification extends BaseEntity {
    @Id
    @Column(name = "id", length = 64, nullable = false)
    private String id;

    @ManyToOne(fetch = FetchType.LAZY)
    @JoinColumn(name = "user_id", nullable = false)
    private User user;

    @ManyToOne(fetch = FetchType.LAZY)
    @JoinColumn(name = "schedule_id")
    private UnifiedSchedule schedule;

    @Column(name = "category_key", length = 32)
    private String categoryKey;

    @Column(name = "title", length = 200, nullable = false)
    private String title;

    @Column(name = "body", length = 500, nullable = false)
    private String body;

    @Column(name = "deep_link", length = 255)
    private String deepLink;

    @Column(name = "scheduled_at", nullable = false, columnDefinition = "DATETIME(3)")
    private LocalDateTime scheduledAt;

    @Column(name = "is_delivered", nullable = false)
    private boolean delivered;

    @Column(name = "is_read", nullable = false)
    private boolean read;

    @Column(name = "read_at", columnDefinition = "DATETIME(3)")
    private LocalDateTime readAt;
}
```

#### 4.2.2 모임 협업 엔티티 (15개 테이블)

```java
// 13. group_rooms (핵심 도메인 ③: GroupRoom + ScheduleRoom + GroupCategoryItem)
@Entity
@Table(name = "group_rooms")
@SQLRestriction("is_deleted = 0")
@Getter @NoArgsConstructor(access = AccessLevel.PROTECTED) @AllArgsConstructor @Builder
public class GroupRoom extends BaseEntity {
    @Id
    @Column(name = "id", length = 36, nullable = false)
    private String id;

    @Column(name = "title", length = 100, nullable = false)
    private String title;

    @Column(name = "description", length = 500)
    private String description;

    @Column(name = "category_tag", length = 30, nullable = false)
    private String categoryTag;

    @Column(name = "icon", length = 128, nullable = false)
    private String icon;

    @Column(name = "image_url", length = 1000)
    private String imageUrl;

    @Column(name = "group_common_color_hex", length = 16, nullable = false)
    private String groupCommonColorHex;

    @ManyToOne(fetch = FetchType.LAZY)
    @JoinColumn(name = "creator_id", nullable = false)
    private User creator;

    @Column(name = "active_invite_code", length = 20)
    private String activeInviteCode;

    @Column(name = "confirmed_date")
    private LocalDate confirmedDate;

    @Column(name = "foundation_date")
    private LocalDate foundationDate;

    @Column(name = "regular_schedule_info", length = 100)
    private String regularScheduleInfo;

    @Column(name = "settlement_confirmed_at", columnDefinition = "DATETIME(3)")
    private LocalDateTime settlementConfirmedAt;

    @OneToMany(mappedBy = "room", cascade = CascadeType.ALL)
    @Builder.Default
    private List<GroupMember> members = new ArrayList<>();
}

// 14. schedule_room_links
@Entity
@Table(name = "schedule_room_links")
@SQLRestriction("is_deleted = 0")
@Getter @NoArgsConstructor(access = AccessLevel.PROTECTED) @AllArgsConstructor @Builder
public class ScheduleRoomLink extends BaseEntity {
    @Id @GeneratedValue(strategy = GenerationType.IDENTITY)
    private Long id;

    @ManyToOne(fetch = FetchType.LAZY)
    @JoinColumn(name = "schedule_id", nullable = false)
    private UnifiedSchedule schedule;

    @ManyToOne(fetch = FetchType.LAZY)
    @JoinColumn(name = "room_id", nullable = false)
    private GroupRoom room;
}

// 15. group_members (핵심 도메인 ③: GroupMember)
@Entity
@Table(name = "group_members")
@SQLRestriction("is_deleted = 0")
@Getter @NoArgsConstructor(access = AccessLevel.PROTECTED) @AllArgsConstructor @Builder
public class GroupMember extends BaseEntity {
    @Id @GeneratedValue(strategy = GenerationType.IDENTITY)
    private Long id;

    @ManyToOne(fetch = FetchType.LAZY)
    @JoinColumn(name = "room_id", nullable = false)
    private GroupRoom room;

    @ManyToOne(fetch = FetchType.LAZY)
    @JoinColumn(name = "user_id", nullable = false)
    private User user;

    @Column(name = "nickname", length = 40, nullable = false)
    private String nickname;

    @Column(name = "profile_image_url", length = 1000)
    private String profileImageUrl;

    @Column(name = "icon", length = 64, nullable = false)
    private String icon;

    @Column(name = "member_color_hex", length = 16, nullable = false)
    private String memberColorHex;

    @Enumerated(EnumType.STRING)
    @Column(name = "role", length = 16, nullable = false)
    private GroupRole role;

    @Column(name = "uses_custom_profile", nullable = false)
    private boolean usesCustomProfile;

    @Column(name = "joined_with_code", length = 20)
    private String joinedWithCode;

    @Column(name = "payout_bank_name", length = 40)
    private String payoutBankName;

    @Column(name = "payout_account_encrypted", length = 512)
    private String payoutAccountEncrypted;

    @Column(name = "payout_toss_id", length = 100)
    private String payoutTossId;

    @Column(name = "payout_kakaopay_code", length = 255)
    private String payoutKakaopayCode;
}

// 16. group_invite_codes
@Entity
@Table(name = "group_invite_codes")
@SQLRestriction("is_deleted = 0")
@Getter @NoArgsConstructor(access = AccessLevel.PROTECTED) @AllArgsConstructor @Builder
public class GroupInviteCode extends BaseEntity {
    @Id
    @Column(name = "code", length = 20, nullable = false)
    private String code;

    @ManyToOne(fetch = FetchType.LAZY)
    @JoinColumn(name = "room_id", nullable = false)
    private GroupRoom room;

    @ManyToOne(fetch = FetchType.LAZY)
    @JoinColumn(name = "created_by", nullable = false)
    private User createdBy;

    @Column(name = "expires_at", nullable = false, columnDefinition = "DATETIME(3)")
    private LocalDateTime expiresAt;
}

// 17. group_invitations
@Entity
@Table(name = "group_invitations")
@SQLRestriction("is_deleted = 0")
@Getter @NoArgsConstructor(access = AccessLevel.PROTECTED) @AllArgsConstructor @Builder
public class GroupInvitation extends BaseEntity {
    @Id
    @Column(name = "id", length = 36, nullable = false)
    private String id;

    @ManyToOne(fetch = FetchType.LAZY)
    @JoinColumn(name = "room_id", nullable = false)
    private GroupRoom room;

    @ManyToOne(fetch = FetchType.LAZY)
    @JoinColumn(name = "inviter_user_id", nullable = false)
    private User inviter;

    @ManyToOne(fetch = FetchType.LAZY)
    @JoinColumn(name = "invitee_user_id", nullable = false)
    private User invitee;

    @Enumerated(EnumType.STRING)
    @Column(name = "status", length = 16, nullable = false)
    private InvitationStatus status;
}

// 18. group_availabilities
@Entity
@Table(name = "group_availabilities")
@SQLRestriction("is_deleted = 0")
@Getter @NoArgsConstructor(access = AccessLevel.PROTECTED) @AllArgsConstructor @Builder
public class GroupAvailability extends BaseEntity {
    @Id @GeneratedValue(strategy = GenerationType.IDENTITY)
    private Long id;

    @ManyToOne(fetch = FetchType.LAZY)
    @JoinColumn(name = "room_id", nullable = false)
    private GroupRoom room;

    @ManyToOne(fetch = FetchType.LAZY)
    @JoinColumn(name = "user_id", nullable = false)
    private User user;

    @Column(name = "available_date", nullable = false)
    private LocalDate availableDate;

    @JdbcTypeCode(SqlTypes.JSON)
    @Column(name = "time_slots_json", nullable = false, columnDefinition = "JSON")
    private List<Map<String, String>> timeSlots;
}

// 19. group_notices
@Entity
@Table(name = "group_notices")
@SQLRestriction("is_deleted = 0")
@Getter @NoArgsConstructor(access = AccessLevel.PROTECTED) @AllArgsConstructor @Builder
public class GroupNotice extends BaseEntity {
    @Id
    @Column(name = "id", length = 36, nullable = false)
    private String id;

    @ManyToOne(fetch = FetchType.LAZY)
    @JoinColumn(name = "room_id", nullable = false)
    private GroupRoom room;

    @ManyToOne(fetch = FetchType.LAZY)
    @JoinColumn(name = "author_user_id")
    private User author;

    @Column(name = "author_name", length = 40, nullable = false)
    private String authorName;

    @Column(name = "author_icon", length = 64, nullable = false)
    private String authorIcon;

    @Column(name = "content", nullable = false, columnDefinition = "TEXT")
    private String content;

    @Column(name = "is_pinned", nullable = false)
    private boolean pinned;

    @JdbcTypeCode(SqlTypes.JSON)
    @Column(name = "confirmed_member_uids_json", nullable = false, columnDefinition = "JSON")
    private List<String> confirmedMemberUids;

    @OneToMany(mappedBy = "notice", cascade = CascadeType.ALL)
    @Builder.Default
    private List<GroupNoticeComment> comments = new ArrayList<>();
}

// 20. group_notice_comments
@Entity
@Table(name = "group_notice_comments")
@SQLRestriction("is_deleted = 0")
@Getter @NoArgsConstructor(access = AccessLevel.PROTECTED) @AllArgsConstructor @Builder
public class GroupNoticeComment extends BaseEntity {
    @Id
    @Column(name = "id", length = 36, nullable = false)
    private String id;

    @ManyToOne(fetch = FetchType.LAZY)
    @JoinColumn(name = "room_id", nullable = false)
    private GroupRoom room;

    @ManyToOne(fetch = FetchType.LAZY)
    @JoinColumn(name = "notice_id")
    private GroupNotice notice;

    @ManyToOne(fetch = FetchType.LAZY)
    @JoinColumn(name = "author_user_id")
    private User author;

    @Column(name = "author_name", length = 40, nullable = false)
    private String authorName;

    @Column(name = "author_icon", length = 64, nullable = false)
    private String authorIcon;

    @Column(name = "content", nullable = false, columnDefinition = "TEXT")
    private String content;
}

// 21. group_votes
@Entity
@Table(name = "group_votes")
@SQLRestriction("is_deleted = 0")
@Getter @NoArgsConstructor(access = AccessLevel.PROTECTED) @AllArgsConstructor @Builder
public class GroupVote extends BaseEntity {
    @Id
    @Column(name = "id", length = 36, nullable = false)
    private String id;

    @ManyToOne(fetch = FetchType.LAZY)
    @JoinColumn(name = "room_id", nullable = false)
    private GroupRoom room;

    @ManyToOne(fetch = FetchType.LAZY)
    @JoinColumn(name = "author_user_id")
    private User author;

    @Column(name = "title", length = 200, nullable = false)
    private String title;

    @Column(name = "description", length = 500)
    private String description;

    @Column(name = "allow_multiple", nullable = false)
    private boolean allowMultiple;

    @Column(name = "is_anonymous", nullable = false)
    private boolean anonymous;

    @Column(name = "deadline", columnDefinition = "DATETIME(3)")
    private LocalDateTime deadline;

    @Column(name = "is_closed", nullable = false)
    private boolean closed;

    @OneToMany(mappedBy = "vote", cascade = CascadeType.ALL, orphanRemoval = true)
    @Builder.Default
    private List<GroupVoteOption> options = new ArrayList<>();
}

// 22. group_vote_options
@Entity
@Table(name = "group_vote_options")
@SQLRestriction("is_deleted = 0")
@Getter @NoArgsConstructor(access = AccessLevel.PROTECTED) @AllArgsConstructor @Builder
public class GroupVoteOption extends BaseEntity {
    @Id
    @Column(name = "id", length = 36, nullable = false)
    private String id;

    @ManyToOne(fetch = FetchType.LAZY)
    @JoinColumn(name = "vote_id", nullable = false)
    private GroupVote vote;

    @Column(name = "option_text", length = 200, nullable = false)
    private String optionText;

    @Column(name = "sort_order", nullable = false)
    private int sortOrder;
}

// 23. group_vote_ballots
@Entity
@Table(name = "group_vote_ballots")
@SQLRestriction("is_deleted = 0")
@Getter @NoArgsConstructor(access = AccessLevel.PROTECTED) @AllArgsConstructor @Builder
public class GroupVoteBallot extends BaseEntity {
    @Id @GeneratedValue(strategy = GenerationType.IDENTITY)
    private Long id;

    @ManyToOne(fetch = FetchType.LAZY)
    @JoinColumn(name = "vote_id", nullable = false)
    private GroupVote vote;

    @ManyToOne(fetch = FetchType.LAZY)
    @JoinColumn(name = "option_id", nullable = false)
    private GroupVoteOption option;

    @ManyToOne(fetch = FetchType.LAZY)
    @JoinColumn(name = "voter_user_id", nullable = false)
    private User voter;
}

// 24. group_settlement_records
@Entity
@Table(name = "group_settlement_records")
@SQLRestriction("is_deleted = 0")
@Getter @NoArgsConstructor(access = AccessLevel.PROTECTED) @AllArgsConstructor @Builder
public class GroupSettlementRecord extends BaseEntity {
    @Id
    @Column(name = "id", length = 36, nullable = false)
    private String id;

    @ManyToOne(fetch = FetchType.LAZY)
    @JoinColumn(name = "room_id", nullable = false)
    private GroupRoom room;

    @Column(name = "title", length = 200, nullable = false)
    private String title;

    @Column(name = "settlement_date", nullable = false, columnDefinition = "DATETIME(3)")
    private LocalDateTime settlementDate;

    @Column(name = "total_amount", nullable = false)
    private long totalAmount;

    @ManyToOne(fetch = FetchType.LAZY)
    @JoinColumn(name = "payer_user_id")
    private User payer;

    @JdbcTypeCode(SqlTypes.JSON)
    @Column(name = "attendee_uids_json", nullable = false, columnDefinition = "JSON")
    private List<String> attendeeUids;

    @Enumerated(EnumType.STRING)
    @Column(name = "status", length = 20, nullable = false)
    private SettlementStatus status;

    @Column(name = "confirmed_at", columnDefinition = "DATETIME(3)")
    private LocalDateTime confirmedAt;

    @OneToMany(mappedBy = "settlementRecord", cascade = CascadeType.ALL, orphanRemoval = true)
    @Builder.Default
    private List<GroupSettlementRound> rounds = new ArrayList<>();

    @OneToMany(mappedBy = "settlementRecord", cascade = CascadeType.ALL, orphanRemoval = true)
    @Builder.Default
    private List<GroupSettlementTransfer> transfers = new ArrayList<>();
}

// 25. group_settlement_rounds
@Entity
@Table(name = "group_settlement_rounds")
@SQLRestriction("is_deleted = 0")
@Getter @NoArgsConstructor(access = AccessLevel.PROTECTED) @AllArgsConstructor @Builder
public class GroupSettlementRound extends BaseEntity {
    @Id
    @Column(name = "id", length = 36, nullable = false)
    private String id;

    @ManyToOne(fetch = FetchType.LAZY)
    @JoinColumn(name = "settlement_record_id", nullable = false)
    private GroupSettlementRecord settlementRecord;

    @Column(name = "round_number", nullable = false)
    private int roundNumber;

    @Column(name = "title", length = 200, nullable = false)
    private String title;

    @Column(name = "total_amount", nullable = false)
    private long totalAmount;

    @ManyToOne(fetch = FetchType.LAZY)
    @JoinColumn(name = "payer_user_id")
    private User payer;

    @JdbcTypeCode(SqlTypes.JSON)
    @Column(name = "attendee_uids_json", nullable = false, columnDefinition = "JSON")
    private List<String> attendeeUids;

    @OneToMany(mappedBy = "settlementRound", cascade = CascadeType.ALL, orphanRemoval = true)
    @Builder.Default
    private List<GroupSettlementException> exceptions = new ArrayList<>();
}

// 26. group_settlement_exceptions
@Entity
@Table(name = "group_settlement_exceptions")
@SQLRestriction("is_deleted = 0")
@Getter @NoArgsConstructor(access = AccessLevel.PROTECTED) @AllArgsConstructor @Builder
public class GroupSettlementException extends BaseEntity {
    @Id
    @Column(name = "id", length = 36, nullable = false)
    private String id;

    @ManyToOne(fetch = FetchType.LAZY)
    @JoinColumn(name = "settlement_round_id", nullable = false)
    private GroupSettlementRound settlementRound;

    @Column(name = "title", length = 120, nullable = false)
    private String title;

    @Column(name = "amount", nullable = false)
    private long amount;

    @JdbcTypeCode(SqlTypes.JSON)
    @Column(name = "exempt_member_uids_json", nullable = false, columnDefinition = "JSON")
    private List<String> exemptMemberUids;
}

// 27. group_settlement_transfers
@Entity
@Table(name = "group_settlement_transfers")
@SQLRestriction("is_deleted = 0")
@Getter @NoArgsConstructor(access = AccessLevel.PROTECTED) @AllArgsConstructor @Builder
public class GroupSettlementTransfer extends BaseEntity {
    @Id @GeneratedValue(strategy = GenerationType.IDENTITY)
    private Long id;

    @ManyToOne(fetch = FetchType.LAZY)
    @JoinColumn(name = "settlement_record_id", nullable = false)
    private GroupSettlementRecord settlementRecord;

    @ManyToOne(fetch = FetchType.LAZY)
    @JoinColumn(name = "from_user_id", nullable = false)
    private User fromUser;

    @ManyToOne(fetch = FetchType.LAZY)
    @JoinColumn(name = "to_user_id", nullable = false)
    private User toUser;

    @Column(name = "amount", nullable = false)
    private long amount;

    @Column(name = "is_completed", nullable = false)
    private boolean completed;

    @Column(name = "completed_at", columnDefinition = "DATETIME(3)")
    private LocalDateTime completedAt;
}
```

#### 4.2.3 카테고리별 세부 도메인 엔티티 (38개 테이블)

```java
// 28. couple_relationships
@Entity
@Table(name = "couple_relationships")
@SQLRestriction("is_deleted = 0")
@Getter @NoArgsConstructor(access = AccessLevel.PROTECTED) @AllArgsConstructor @Builder
public class CoupleRelationship extends BaseEntity {
    @Id @Column(name = "id", length = 36, nullable = false)
    private String id;

    @ManyToOne(fetch = FetchType.LAZY) @JoinColumn(name = "user_id", nullable = false)
    private User user;

    @ManyToOne(fetch = FetchType.LAZY) @JoinColumn(name = "category_id")
    private Category category;

    @ManyToOne(fetch = FetchType.LAZY) @JoinColumn(name = "partner_user_id")
    private User partnerUser;

    @Column(name = "partner_name", length = 40, nullable = false)
    private String partnerName;

    @Column(name = "partner_icon", length = 64, nullable = false)
    private String partnerIcon;

    @Column(name = "start_date", nullable = false)
    private LocalDate startDate;

    @Column(name = "theme_color_hex", length = 16, nullable = false)
    private String themeColorHex;

    @OneToMany(mappedBy = "couple", cascade = CascadeType.ALL, orphanRemoval = true)
    @Builder.Default
    private List<CoupleReunionPeriod> reunionPeriods = new ArrayList<>();
}

// 29. couple_reunion_periods
@Entity
@Table(name = "couple_reunion_periods")
@SQLRestriction("is_deleted = 0")
@Getter @NoArgsConstructor(access = AccessLevel.PROTECTED) @AllArgsConstructor @Builder
public class CoupleReunionPeriod extends BaseEntity {
    @Id @GeneratedValue(strategy = GenerationType.IDENTITY)
    private Long id;

    @ManyToOne(fetch = FetchType.LAZY) @JoinColumn(name = "couple_id", nullable = false)
    private CoupleRelationship couple;

    @Column(name = "breakup_date", nullable = false)
    private LocalDate breakupDate;

    @Column(name = "reunite_date")
    private LocalDate reuniteDate;
}

// 30. diary_entries
@Entity
@Table(name = "diary_entries")
@SQLRestriction("is_deleted = 0")
@Getter @NoArgsConstructor(access = AccessLevel.PROTECTED) @AllArgsConstructor @Builder
public class DiaryEntry extends BaseEntity {
    @Id @Column(name = "id", length = 36, nullable = false)
    private String id;

    @ManyToOne(fetch = FetchType.LAZY) @JoinColumn(name = "user_id", nullable = false)
    private User user;

    @Column(name = "date_key", nullable = false)
    private LocalDate dateKey;

    @Column(name = "diary_text", nullable = false, columnDefinition = "TEXT")
    private String diaryText;

    @Column(name = "sound_enabled", nullable = false)
    private boolean soundEnabled;

    @OneToMany(mappedBy = "diaryEntry", cascade = CascadeType.ALL, orphanRemoval = true)
    @Builder.Default
    private List<DiaryTodo> todos = new ArrayList<>();

    @OneToMany(mappedBy = "diaryEntry", cascade = CascadeType.ALL, orphanRemoval = true)
    @Builder.Default
    private List<DiaryPlacedSticker> stickers = new ArrayList<>();
}

// 31. diary_todos
@Entity
@Table(name = "diary_todos")
@SQLRestriction("is_deleted = 0")
@Getter @NoArgsConstructor(access = AccessLevel.PROTECTED) @AllArgsConstructor @Builder
public class DiaryTodo extends BaseEntity {
    @Id @Column(name = "id", length = 36, nullable = false)
    private String id;

    @ManyToOne(fetch = FetchType.LAZY) @JoinColumn(name = "diary_entry_id", nullable = false)
    private DiaryEntry diaryEntry;

    @Column(name = "title", length = 200, nullable = false)
    private String title;

    @Column(name = "is_completed", nullable = false)
    private boolean completed;

    @Column(name = "sort_order", nullable = false)
    private int sortOrder;
}

// 32. diary_placed_stickers
@Entity
@Table(name = "diary_placed_stickers")
@SQLRestriction("is_deleted = 0")
@Getter @NoArgsConstructor(access = AccessLevel.PROTECTED) @AllArgsConstructor @Builder
public class DiaryPlacedSticker extends BaseEntity {
    @Id @Column(name = "id", length = 36, nullable = false)
    private String id;

    @ManyToOne(fetch = FetchType.LAZY) @JoinColumn(name = "diary_entry_id", nullable = false)
    private DiaryEntry diaryEntry;

    @Column(name = "sticker_id", length = 50, nullable = false)
    private String stickerId;

    @Column(name = "icon", length = 64, nullable = false)
    private String icon;

    @Column(name = "name", length = 60, nullable = false)
    private String name;

    @Column(name = "pos_x", precision = 6, scale = 4, nullable = false)
    private BigDecimal posX;

    @Column(name = "pos_y", precision = 6, scale = 4, nullable = false)
    private BigDecimal posY;

    @Column(name = "scale", precision = 5, scale = 3, nullable = false)
    private BigDecimal scale;

    @Column(name = "rotation", precision = 7, scale = 4, nullable = false)
    private BigDecimal rotation;

    @Column(name = "z_index", nullable = false)
    private int zIndex;

    @Column(name = "is_text_tape", nullable = false)
    private boolean textTape;

    @Column(name = "tape_text", length = 200)
    private String tapeText;

    @Column(name = "tape_color_hex", length = 16, nullable = false)
    private String tapeColorHex;
}

// 33. military_services
@Entity
@Table(name = "military_services")
@SQLRestriction("is_deleted = 0")
@Getter @NoArgsConstructor(access = AccessLevel.PROTECTED) @AllArgsConstructor @Builder
public class MilitaryService extends BaseEntity {
    @Id @Column(name = "id", length = 36, nullable = false)
    private String id;

    @ManyToOne(fetch = FetchType.LAZY) @JoinColumn(name = "user_id", nullable = false)
    private User user;

    @ManyToOne(fetch = FetchType.LAZY) @JoinColumn(name = "category_id")
    private Category category;

    @Column(name = "soldier_name", length = 40, nullable = false)
    private String soldierName;

    @Enumerated(EnumType.STRING)
    @Column(name = "branch", length = 20, nullable = false)
    private MilitaryBranch branch;

    @Column(name = "enlist_date", nullable = false)
    private LocalDate enlistDate;

    @Column(name = "discharge_date", nullable = false)
    private LocalDate dischargeDate;

    @Column(name = "shortened_days", nullable = false)
    private int shortenedDays;

    @Column(name = "next_leave_date")
    private LocalDate nextLeaveDate;

    @Column(name = "total_vacation_days", nullable = false)
    private int totalVacationDays;

    @Column(name = "used_vacation_days", nullable = false)
    private int usedVacationDays;

    @Column(name = "total_reward_vacation_days", nullable = false)
    private int totalRewardVacationDays;

    @Column(name = "share_code", length = 20, unique = true)
    private String shareCode;

    @Column(name = "connected_partner_code", length = 20)
    private String connectedPartnerCode;

    @Column(name = "custom_next_hobong_date")
    private LocalDate customNextHobongDate;

    @Column(name = "custom_next_rank_date")
    private LocalDate customNextRankDate;

    @JdbcTypeCode(SqlTypes.JSON)
    @Column(name = "section_order_json", nullable = false, columnDefinition = "JSON")
    private List<String> sectionOrder;

    @JdbcTypeCode(SqlTypes.JSON)
    @Column(name = "hidden_sections_json", nullable = false, columnDefinition = "JSON")
    private List<String> hiddenSections;

    @OneToMany(mappedBy = "militaryService", cascade = CascadeType.ALL, orphanRemoval = true)
    @Builder.Default
    private List<MilitaryLeaveRecord> leaves = new ArrayList<>();
}

// 34. military_leave_records
@Entity
@Table(name = "military_leave_records")
@SQLRestriction("is_deleted = 0")
@Getter @NoArgsConstructor(access = AccessLevel.PROTECTED) @AllArgsConstructor @Builder
public class MilitaryLeaveRecord extends BaseEntity {
    @Id @Column(name = "id", length = 36, nullable = false)
    private String id;

    @ManyToOne(fetch = FetchType.LAZY) @JoinColumn(name = "military_service_id", nullable = false)
    private MilitaryService militaryService;

    @Enumerated(EnumType.STRING)
    @Column(name = "leave_type", length = 20, nullable = false)
    private MilitaryLeaveType leaveType;

    @Column(name = "title", length = 100, nullable = false)
    private String title;

    @Column(name = "start_date", nullable = false)
    private LocalDate startDate;

    @Column(name = "end_date", nullable = false)
    private LocalDate endDate;

    @Column(name = "memo", length = 500)
    private String memo;
}

// 35. exam_profiles
@Entity
@Table(name = "exam_profiles")
@SQLRestriction("is_deleted = 0")
@Getter @NoArgsConstructor(access = AccessLevel.PROTECTED) @AllArgsConstructor @Builder
public class ExamProfile extends BaseEntity {
    @Id @Column(name = "id", length = 36, nullable = false)
    private String id;

    @ManyToOne(fetch = FetchType.LAZY) @JoinColumn(name = "user_id", nullable = false)
    private User user;

    @ManyToOne(fetch = FetchType.LAZY) @JoinColumn(name = "category_id", nullable = false)
    private Category category;

    @Column(name = "title", length = 150, nullable = false)
    private String title;

    @Enumerated(EnumType.STRING)
    @Column(name = "exam_type", length = 20, nullable = false)
    private ExamType examType;

    @Column(name = "category_name", length = 40, nullable = false)
    private String categoryName;

    @Column(name = "color_hex", length = 16, nullable = false)
    private String colorHex;

    @Column(name = "target_score", length = 60)
    private String targetScore;

    @Column(name = "show_in_main_calendar", nullable = false)
    private boolean showInMainCalendar;

    @Column(name = "is_hidden", nullable = false)
    private boolean hidden;

    @Column(name = "sort_order", nullable = false)
    private int sortOrder;

    @OneToMany(mappedBy = "examProfile", cascade = CascadeType.ALL, orphanRemoval = true)
    @Builder.Default
    private List<ExamStage> stages = new ArrayList<>();

    @OneToMany(mappedBy = "examProfile", cascade = CascadeType.ALL, orphanRemoval = true)
    @Builder.Default
    private List<ExamSubject> subjects = new ArrayList<>();
}

// 36. exam_stages
@Entity
@Table(name = "exam_stages")
@SQLRestriction("is_deleted = 0")
@Getter @NoArgsConstructor(access = AccessLevel.PROTECTED) @AllArgsConstructor @Builder
public class ExamStage extends BaseEntity {
    @Id @Column(name = "id", length = 36, nullable = false)
    private String id;

    @ManyToOne(fetch = FetchType.LAZY) @JoinColumn(name = "exam_profile_id", nullable = false)
    private ExamProfile examProfile;

    @Enumerated(EnumType.STRING)
    @Column(name = "stage_type", length = 24, nullable = false)
    private ExamStageType stageType;

    @Column(name = "name", length = 120, nullable = false)
    private String name;

    @Column(name = "start_date", nullable = false)
    private LocalDate startDate;

    @Column(name = "end_date")
    private LocalDate endDate;

    @Column(name = "is_completed", nullable = false)
    private boolean completed;

    @Column(name = "test_time", length = 100)
    private String testTime;

    @Column(name = "location", length = 200)
    private String location;

    @Column(name = "seat_number", length = 40)
    private String seatNumber;

    @Column(name = "registration_number", length = 60)
    private String registrationNumber;

    @JdbcTypeCode(SqlTypes.JSON)
    @Column(name = "checklist_json", columnDefinition = "JSON")
    private List<String> checklist;

    @Column(name = "memo", columnDefinition = "TEXT")
    private String memo;
}

// 37. exam_subjects
@Entity
@Table(name = "exam_subjects")
@SQLRestriction("is_deleted = 0")
@Getter @NoArgsConstructor(access = AccessLevel.PROTECTED) @AllArgsConstructor @Builder
public class ExamSubject extends BaseEntity {
    @Id @Column(name = "id", length = 36, nullable = false)
    private String id;

    @ManyToOne(fetch = FetchType.LAZY) @JoinColumn(name = "exam_profile_id", nullable = false)
    private ExamProfile examProfile;

    @Column(name = "subject_name", length = 100, nullable = false)
    private String subjectName;

    @Column(name = "exam_date", nullable = false)
    private LocalDate examDate;

    @Column(name = "period", nullable = false)
    private int period;

    @Column(name = "start_time", length = 5, columnDefinition = "CHAR(5)")
    private String startTime;

    @Column(name = "end_time", length = 5, columnDefinition = "CHAR(5)")
    private String endTime;

    @Column(name = "classroom", length = 100)
    private String classroom;

    @Column(name = "seat_number", length = 40)
    private String seatNumber;

    @JdbcTypeCode(SqlTypes.JSON)
    @Column(name = "checklist_json", columnDefinition = "JSON")
    private List<String> checklist;

    @Column(name = "memo", columnDefinition = "TEXT")
    private String memo;

    @Column(name = "is_completed", nullable = false)
    private boolean completed;
}

// 38. baby_profiles
@Entity
@Table(name = "baby_profiles")
@SQLRestriction("is_deleted = 0")
@Getter @NoArgsConstructor(access = AccessLevel.PROTECTED) @AllArgsConstructor @Builder
public class BabyProfile extends BaseEntity {
    @Id @Column(name = "id", length = 36, nullable = false)
    private String id;

    @ManyToOne(fetch = FetchType.LAZY) @JoinColumn(name = "user_id", nullable = false)
    private User user;

    @OneToOne(fetch = FetchType.LAZY) @JoinColumn(name = "category_id", nullable = false, unique = true)
    private Category category;

    @Column(name = "name", length = 50, nullable = false)
    private String name;

    @Column(name = "birth_date", nullable = false)
    private LocalDate birthDate;

    @Column(name = "birth_time", length = 5, columnDefinition = "CHAR(5)")
    private String birthTime;

    @Enumerated(EnumType.STRING)
    @Column(name = "gender", length = 10, nullable = false)
    private BabyGender gender;

    @Column(name = "blood_type", length = 10)
    private String bloodType;

    @Column(name = "photo_url", length = 1000)
    private String photoUrl;

    @Column(name = "feeding_interval_minutes", nullable = false)
    private int feedingIntervalMinutes;

    @JdbcTypeCode(SqlTypes.JSON)
    @Column(name = "section_order_json", columnDefinition = "JSON")
    private List<String> sectionOrder;

    @JdbcTypeCode(SqlTypes.JSON)
    @Column(name = "hidden_sections_json", columnDefinition = "JSON")
    private List<String> hiddenSections;

    @Column(name = "section_guide_shown", nullable = false)
    private boolean sectionGuideShown;
}

// 39. baby_care_logs
@Entity
@Table(name = "baby_care_logs")
@SQLRestriction("is_deleted = 0")
@Getter @NoArgsConstructor(access = AccessLevel.PROTECTED) @AllArgsConstructor @Builder
public class BabyCareLog extends BaseEntity {
    @Id @Column(name = "id", length = 36, nullable = false)
    private String id;

    @ManyToOne(fetch = FetchType.LAZY) @JoinColumn(name = "baby_profile_id", nullable = false)
    private BabyProfile babyProfile;

    @Enumerated(EnumType.STRING)
    @Column(name = "care_type", length = 20, nullable = false)
    private BabyCareLogType careType;

    @Column(name = "logged_at", nullable = false, columnDefinition = "DATETIME(3)")
    private LocalDateTime loggedAt;

    @Column(name = "amount", precision = 7, scale = 2)
    private BigDecimal amount;

    @Column(name = "sub_type", length = 40)
    private String subType;

    @Column(name = "duration_minutes")
    private Integer durationMinutes;

    @Column(name = "memo", length = 500)
    private String memo;
}

// 40. baby_vaccine_records
@Entity
@Table(name = "baby_vaccine_records")
@SQLRestriction("is_deleted = 0")
@Getter @NoArgsConstructor(access = AccessLevel.PROTECTED) @AllArgsConstructor @Builder
public class BabyVaccineRecord extends BaseEntity {
    @Id @GeneratedValue(strategy = GenerationType.IDENTITY)
    private Long id;

    @ManyToOne(fetch = FetchType.LAZY) @JoinColumn(name = "baby_profile_id", nullable = false)
    private BabyProfile babyProfile;

    @Column(name = "vaccine_code", length = 40, nullable = false)
    private String vaccineCode;

    @Column(name = "name", length = 100, nullable = false)
    private String name;

    @Column(name = "disease", length = 100, nullable = false)
    private String disease;

    @Column(name = "recommended_age_months", nullable = false)
    private int recommendedAgeMonths;

    @Column(name = "recommended_age_label", length = 60, nullable = false)
    private String recommendedAgeLabel;

    @Column(name = "is_completed", nullable = false)
    private boolean completed;

    @Column(name = "completed_date")
    private LocalDate completedDate;

    @Column(name = "memo", length = 500)
    private String memo;
}

// 41. baby_checkup_records
@Entity
@Table(name = "baby_checkup_records")
@SQLRestriction("is_deleted = 0")
@Getter @NoArgsConstructor(access = AccessLevel.PROTECTED) @AllArgsConstructor @Builder
public class BabyCheckupRecord extends BaseEntity {
    @Id @GeneratedValue(strategy = GenerationType.IDENTITY)
    private Long id;

    @ManyToOne(fetch = FetchType.LAZY) @JoinColumn(name = "baby_profile_id", nullable = false)
    private BabyProfile babyProfile;

    @Column(name = "stage", nullable = false)
    private int stage;

    @Column(name = "name", length = 100, nullable = false)
    private String name;

    @Column(name = "start_days", nullable = false)
    private int startDays;

    @Column(name = "end_days", nullable = false)
    private int endDays;

    @Column(name = "period_label", length = 60, nullable = false)
    private String periodLabel;

    @Column(name = "is_completed", nullable = false)
    private boolean completed;

    @Column(name = "completed_date")
    private LocalDate completedDate;

    @Column(name = "memo", length = 500)
    private String memo;
}

// 42. baby_growth_records
@Entity
@Table(name = "baby_growth_records")
@SQLRestriction("is_deleted = 0")
@Getter @NoArgsConstructor(access = AccessLevel.PROTECTED) @AllArgsConstructor @Builder
public class BabyGrowthRecord extends BaseEntity {
    @Id @Column(name = "id", length = 36, nullable = false)
    private String id;

    @ManyToOne(fetch = FetchType.LAZY) @JoinColumn(name = "baby_profile_id", nullable = false)
    private BabyProfile babyProfile;

    @Column(name = "measured_date", nullable = false)
    private LocalDate measuredDate;

    @Column(name = "height_cm", precision = 5, scale = 2)
    private BigDecimal heightCm;

    @Column(name = "weight_kg", precision = 5, scale = 2)
    private BigDecimal weightKg;

    @Column(name = "head_circumference_cm", precision = 5, scale = 2)
    private BigDecimal headCircumferenceCm;

    @Column(name = "memo", length = 500)
    private String memo;
}

// 43. pet_profiles
@Entity
@Table(name = "pet_profiles")
@SQLRestriction("is_deleted = 0")
@Getter @NoArgsConstructor(access = AccessLevel.PROTECTED) @AllArgsConstructor @Builder
public class PetProfile extends BaseEntity {
    @Id @Column(name = "id", length = 36, nullable = false)
    private String id;

    @ManyToOne(fetch = FetchType.LAZY) @JoinColumn(name = "user_id", nullable = false)
    private User user;

    @ManyToOne(fetch = FetchType.LAZY) @JoinColumn(name = "category_id", nullable = false)
    private Category category;

    @Column(name = "name", length = 50, nullable = false)
    private String name;

    @Column(name = "species", length = 60, nullable = false)
    private String species;

    @Column(name = "icon", length = 64, nullable = false)
    private String icon;

    @Column(name = "photo_url", length = 1000)
    private String photoUrl;

    @Column(name = "personality", length = 200, nullable = false)
    private String personality;

    @Column(name = "adoption_date", nullable = false)
    private LocalDate adoptionDate;

    @Column(name = "birth_date")
    private LocalDate birthDate;

    @Column(name = "is_birth_unknown", nullable = false)
    private boolean birthUnknown;

    @Column(name = "approx_age_text", length = 40, nullable = false)
    private String approxAgeText;

    @Column(name = "color_hex", length = 16)
    private String colorHex;
}

// 44. birthday_profiles
@Entity
@Table(name = "birthday_profiles")
@SQLRestriction("is_deleted = 0")
@Getter @NoArgsConstructor(access = AccessLevel.PROTECTED) @AllArgsConstructor @Builder
public class BirthdayProfile extends BaseEntity {
    @Id @Column(name = "id", length = 36, nullable = false)
    private String id;

    @ManyToOne(fetch = FetchType.LAZY) @JoinColumn(name = "user_id", nullable = false)
    private User user;

    @ManyToOne(fetch = FetchType.LAZY) @JoinColumn(name = "category_id", nullable = false)
    private Category category;

    @Column(name = "name", length = 60, nullable = false)
    private String name;

    @Column(name = "birth_date", nullable = false)
    private LocalDate birthDate;

    @Column(name = "has_year", nullable = false)
    private boolean hasYear;

    @Column(name = "is_lunar", nullable = false)
    private boolean lunar;

    @Enumerated(EnumType.STRING)
    @Column(name = "avatar_type", length = 20, nullable = false)
    private BirthdayAvatarType avatarType;

    @Column(name = "photo_url", length = 1000)
    private String photoUrl;

    @Column(name = "emoji", length = 32)
    private String emoji;

    @JdbcTypeCode(SqlTypes.JSON)
    @Column(name = "avatar_config_json", columnDefinition = "JSON")
    private Map<String, Object> avatarConfig;

    @Column(name = "memo", length = 500)
    private String memo;
}

// 45. fandom_profiles
@Entity
@Table(name = "fandom_profiles")
@SQLRestriction("is_deleted = 0")
@Getter @NoArgsConstructor(access = AccessLevel.PROTECTED) @AllArgsConstructor @Builder
public class FandomProfile extends BaseEntity {
    @Id @Column(name = "id", length = 36, nullable = false)
    private String id;

    @ManyToOne(fetch = FetchType.LAZY) @JoinColumn(name = "user_id", nullable = false)
    private User user;

    @OneToOne(fetch = FetchType.LAZY) @JoinColumn(name = "category_id", nullable = false, unique = true)
    private Category category;

    @Column(name = "star_name", length = 80, nullable = false)
    private String starName;

    @Column(name = "fandom_name", length = 80, nullable = false)
    private String fandomName;

    @Column(name = "debut_date")
    private LocalDate debutDate;

    @Column(name = "fandom_start_date")
    private LocalDate fandomStartDate;

    @JdbcTypeCode(SqlTypes.JSON)
    @Column(name = "topkku_json", columnDefinition = "JSON")
    private Map<String, Object> topkku;

    @JdbcTypeCode(SqlTypes.JSON)
    @Column(name = "album_photos_json", columnDefinition = "JSON")
    private List<String> albumPhotos;

    @OneToMany(mappedBy = "fandomProfile", cascade = CascadeType.ALL, orphanRemoval = true)
    @Builder.Default
    private List<FandomMember> members = new ArrayList<>();
}

// 46. fandom_members
@Entity
@Table(name = "fandom_members")
@SQLRestriction("is_deleted = 0")
@Getter @NoArgsConstructor(access = AccessLevel.PROTECTED) @AllArgsConstructor @Builder
public class FandomMember extends BaseEntity {
    @Id @Column(name = "id", length = 36, nullable = false)
    private String id;

    @ManyToOne(fetch = FetchType.LAZY) @JoinColumn(name = "fandom_profile_id", nullable = false)
    private FandomProfile fandomProfile;

    @Column(name = "name", length = 60, nullable = false)
    private String name;

    @Column(name = "birth_date", nullable = false)
    private LocalDate birthDate;

    @Column(name = "photo_url", length = 1000)
    private String photoUrl;

    @Column(name = "emoji", length = 32, nullable = false)
    private String emoji;

    @Column(name = "position", length = 80, nullable = false)
    private String position;

    @Column(name = "memo", length = 500, nullable = false)
    private String memo;

    @Enumerated(EnumType.STRING)
    @Column(name = "bias_rank", length = 16, nullable = false)
    private FandomBiasRank biasRank;
}

// 47. solo_profiles (레거시 백업 호환)
@Entity
@Table(name = "solo_profiles")
@SQLRestriction("is_deleted = 0")
@Getter @NoArgsConstructor(access = AccessLevel.PROTECTED) @AllArgsConstructor @Builder
public class SoloProfile extends BaseEntity {
    @Id @Column(name = "id", length = 36, nullable = false)
    private String id;

    @ManyToOne(fetch = FetchType.LAZY) @JoinColumn(name = "user_id", nullable = false)
    private User user;

    @OneToOne(fetch = FetchType.LAZY) @JoinColumn(name = "category_id", nullable = false, unique = true)
    private Category category;

    @Enumerated(EnumType.STRING)
    @Column(name = "mode", length = 20, nullable = false)
    private SoloMode mode;

    @Column(name = "self_care_start_date", nullable = false)
    private LocalDate selfCareStartDate;

    @Column(name = "crush_start_date", nullable = false)
    private LocalDate crushStartDate;

    @Column(name = "show_top_card", nullable = false)
    private boolean showTopCard;

    @JdbcTypeCode(SqlTypes.JSON)
    @Column(name = "tags_json", nullable = false, columnDefinition = "JSON")
    private List<String> tags;
}

// 48. travel_plans
@Entity
@Table(name = "travel_plans")
@SQLRestriction("is_deleted = 0")
@Getter @NoArgsConstructor(access = AccessLevel.PROTECTED) @AllArgsConstructor @Builder
public class TravelPlan extends BaseEntity {
    @Id @Column(name = "id", length = 36, nullable = false)
    private String id;

    @ManyToOne(fetch = FetchType.LAZY) @JoinColumn(name = "user_id", nullable = false)
    private User user;

    @ManyToOne(fetch = FetchType.LAZY) @JoinColumn(name = "category_id")
    private Category category;

    @Column(name = "destination", length = 150, nullable = false)
    private String destination;

    @Column(name = "emoji", length = 32, nullable = false)
    private String emoji;

    @Column(name = "start_date", nullable = false)
    private LocalDate startDate;

    @Column(name = "end_date", nullable = false)
    private LocalDate endDate;

    @Column(name = "theme_color_hex", length = 16, nullable = false)
    private String themeColorHex;

    @Column(name = "memo", columnDefinition = "TEXT")
    private String memo;

    @OneToMany(mappedBy = "travelPlan", cascade = CascadeType.ALL, orphanRemoval = true)
    @Builder.Default
    private List<TravelCompanion> companions = new ArrayList<>();

    @OneToMany(mappedBy = "travelPlan", cascade = CascadeType.ALL, orphanRemoval = true)
    @Builder.Default
    private List<TravelChecklist> checklists = new ArrayList<>();

    @OneToMany(mappedBy = "travelPlan", cascade = CascadeType.ALL, orphanRemoval = true)
    @Builder.Default
    private List<TravelDaySchedule> daySchedules = new ArrayList<>();

    @OneToMany(mappedBy = "travelPlan", cascade = CascadeType.ALL, orphanRemoval = true)
    @Builder.Default
    private List<TravelExpense> expenses = new ArrayList<>();
}

// 49. travel_companions
@Entity
@Table(name = "travel_companions")
@SQLRestriction("is_deleted = 0")
@Getter @NoArgsConstructor(access = AccessLevel.PROTECTED) @AllArgsConstructor @Builder
public class TravelCompanion extends BaseEntity {
    @Id @GeneratedValue(strategy = GenerationType.IDENTITY)
    private Long id;

    @ManyToOne(fetch = FetchType.LAZY) @JoinColumn(name = "travel_plan_id", nullable = false)
    private TravelPlan travelPlan;

    @ManyToOne(fetch = FetchType.LAZY) @JoinColumn(name = "companion_user_id")
    private User companionUser;

    @Column(name = "companion_name", length = 60, nullable = false)
    private String companionName;
}

// 50. travel_checklists
@Entity
@Table(name = "travel_checklists")
@SQLRestriction("is_deleted = 0")
@Getter @NoArgsConstructor(access = AccessLevel.PROTECTED) @AllArgsConstructor @Builder
public class TravelChecklist extends BaseEntity {
    @Id @Column(name = "id", length = 36, nullable = false)
    private String id;

    @ManyToOne(fetch = FetchType.LAZY) @JoinColumn(name = "travel_plan_id", nullable = false)
    private TravelPlan travelPlan;

    @Column(name = "title", length = 150, nullable = false)
    private String title;

    @Column(name = "category", length = 40, nullable = false)
    private String category;

    @Column(name = "is_checked", nullable = false)
    private boolean checked;

    @Column(name = "sort_order", nullable = false)
    private int sortOrder;
}

// 51. travel_day_schedules
@Entity
@Table(name = "travel_day_schedules")
@SQLRestriction("is_deleted = 0")
@Getter @NoArgsConstructor(access = AccessLevel.PROTECTED) @AllArgsConstructor @Builder
public class TravelDaySchedule extends BaseEntity {
    @Id @Column(name = "id", length = 36, nullable = false)
    private String id;

    @ManyToOne(fetch = FetchType.LAZY) @JoinColumn(name = "travel_plan_id", nullable = false)
    private TravelPlan travelPlan;

    @Column(name = "day_number", nullable = false)
    private int dayNumber;

    @Column(name = "schedule_date")
    private LocalDate scheduleDate;

    @Column(name = "schedule_time", length = 5, columnDefinition = "CHAR(5)")
    private String scheduleTime;

    @Column(name = "title", length = 200, nullable = false)
    private String title;

    @Column(name = "location", length = 200)
    private String location;

    @Column(name = "reservation_code", length = 80)
    private String reservationCode;

    @Column(name = "memo", columnDefinition = "TEXT")
    private String memo;

    @Enumerated(EnumType.STRING)
    @Column(name = "transport_type", length = 16, nullable = false)
    private ScheduleTransportType transportType;

    @Column(name = "flight_or_train_no", length = 40)
    private String flightOrTrainNo;

    @Column(name = "seat_number", length = 40)
    private String seatNumber;

    @Column(name = "apply_same_transport_to_all", nullable = false)
    private boolean applySameTransportToAll;

    @Column(name = "sort_order", nullable = false)
    private int sortOrder;

    @OneToMany(mappedBy = "daySchedule", cascade = CascadeType.ALL, orphanRemoval = true)
    @Builder.Default
    private List<TravelTransportTicket> transportTickets = new ArrayList<>();
}

// 52. travel_transport_tickets
@Entity
@Table(name = "travel_transport_tickets")
@SQLRestriction("is_deleted = 0")
@Getter @NoArgsConstructor(access = AccessLevel.PROTECTED) @AllArgsConstructor @Builder
public class TravelTransportTicket extends BaseEntity {
    @Id @GeneratedValue(strategy = GenerationType.IDENTITY)
    private Long id;

    @ManyToOne(fetch = FetchType.LAZY) @JoinColumn(name = "day_schedule_id", nullable = false)
    private TravelDaySchedule daySchedule;

    @Column(name = "traveler_name", length = 60, nullable = false)
    private String travelerName;

    @Column(name = "carrier_or_flight_no", length = 40, nullable = false)
    private String carrierOrFlightNo;

    @Column(name = "seat_number", length = 40, nullable = false)
    private String seatNumber;
}

// 53. travel_expenses
@Entity
@Table(name = "travel_expenses")
@SQLRestriction("is_deleted = 0")
@Getter @NoArgsConstructor(access = AccessLevel.PROTECTED) @AllArgsConstructor @Builder
public class TravelExpense extends BaseEntity {
    @Id @Column(name = "id", length = 36, nullable = false)
    private String id;

    @ManyToOne(fetch = FetchType.LAZY) @JoinColumn(name = "travel_plan_id", nullable = false)
    private TravelPlan travelPlan;

    @Column(name = "payer_name", length = 60, nullable = false)
    private String payerName;

    @Column(name = "amount", nullable = false)
    private long amount;

    @Column(name = "description", length = 200, nullable = false)
    private String description;

    @Column(name = "spent_at", nullable = false, columnDefinition = "DATETIME(3)")
    private LocalDateTime spentAt;
}

// 54. inter_trip_plans
@Entity
@Table(name = "inter_trip_plans")
@SQLRestriction("is_deleted = 0")
@Getter @NoArgsConstructor(access = AccessLevel.PROTECTED) @AllArgsConstructor @Builder
public class InterTripPlan extends BaseEntity {
    @Id @Column(name = "id", length = 36, nullable = false)
    private String id;

    @ManyToOne(fetch = FetchType.LAZY) @JoinColumn(name = "user_id", nullable = false)
    private User user;

    @Column(name = "title", length = 200, nullable = false)
    private String title;

    @Column(name = "plan_date", nullable = false)
    private LocalDate planDate;

    @Column(name = "plan_time", length = 5, columnDefinition = "CHAR(5)")
    private String planTime;

    @Column(name = "is_completed", nullable = false)
    private boolean completed;

    @ManyToOne(fetch = FetchType.LAZY) @JoinColumn(name = "before_trip_id")
    private TravelPlan beforeTrip;

    @ManyToOne(fetch = FetchType.LAZY) @JoinColumn(name = "after_trip_id")
    private TravelPlan afterTrip;

    @Column(name = "memo", columnDefinition = "TEXT")
    private String memo;
}

// 55. wedding_profiles
@Entity
@Table(name = "wedding_profiles")
@SQLRestriction("is_deleted = 0")
@Getter @NoArgsConstructor(access = AccessLevel.PROTECTED) @AllArgsConstructor @Builder
public class WeddingProfile extends BaseEntity {
    @Id @Column(name = "id", length = 36, nullable = false)
    private String id;

    @ManyToOne(fetch = FetchType.LAZY) @JoinColumn(name = "user_id", nullable = false)
    private User user;

    @ManyToOne(fetch = FetchType.LAZY) @JoinColumn(name = "category_id")
    private Category category;

    @Column(name = "wedding_date")
    private LocalDate weddingDate;

    @Column(name = "target_budget", nullable = false)
    private long targetBudget;

    @Column(name = "guaranteed_guests", nullable = false)
    private int guaranteedGuests;

    @Column(name = "extra_confirmed_guests", nullable = false)
    private int extraConfirmedGuests;

    @JdbcTypeCode(SqlTypes.JSON)
    @Column(name = "section_order_json", nullable = false, columnDefinition = "JSON")
    private List<String> sectionOrder;

    @JdbcTypeCode(SqlTypes.JSON)
    @Column(name = "hidden_sections_json", nullable = false, columnDefinition = "JSON")
    private List<String> hiddenSections;

    @OneToMany(mappedBy = "weddingProfile", cascade = CascadeType.ALL, orphanRemoval = true)
    @Builder.Default
    private List<WeddingChecklist> checklists = new ArrayList<>();

    @OneToMany(mappedBy = "weddingProfile", cascade = CascadeType.ALL, orphanRemoval = true)
    @Builder.Default
    private List<WeddingBudget> budgets = new ArrayList<>();

    @OneToMany(mappedBy = "weddingProfile", cascade = CascadeType.ALL, orphanRemoval = true)
    @Builder.Default
    private List<WeddingInvitationMeeting> invitationMeetings = new ArrayList<>();

    @OneToMany(mappedBy = "weddingProfile", cascade = CascadeType.ALL, orphanRemoval = true)
    @Builder.Default
    private List<WeddingAfterTask> afterTasks = new ArrayList<>();
}

// 56. wedding_checklists
@Entity
@Table(name = "wedding_checklists")
@SQLRestriction("is_deleted = 0")
@Getter @NoArgsConstructor(access = AccessLevel.PROTECTED) @AllArgsConstructor @Builder
public class WeddingChecklist extends BaseEntity {
    @Id @Column(name = "id", length = 36, nullable = false)
    private String id;

    @ManyToOne(fetch = FetchType.LAZY) @JoinColumn(name = "wedding_profile_id", nullable = false)
    private WeddingProfile weddingProfile;

    @Column(name = "template_code", length = 40)
    private String templateCode;

    @Column(name = "order_index", nullable = false)
    private int orderIndex;

    @Column(name = "title", length = 200, nullable = false)
    private String title;

    @Column(name = "standard_offset_days", nullable = false)
    private int standardOffsetDays;

    @Enumerated(EnumType.STRING)
    @Column(name = "stage", length = 32, nullable = false)
    private WeddingStage stage;

    @Column(name = "domain_group_override", length = 32)
    private String domainGroupOverride;

    @Column(name = "target_date")
    private LocalDate targetDate;

    @Column(name = "deadline_time", length = 5, columnDefinition = "CHAR(5)")
    private String deadlineTime;

    @Column(name = "is_completed", nullable = false)
    private boolean completed;

    @Column(name = "completed_at", columnDefinition = "DATETIME(3)")
    private LocalDateTime completedAt;

    @Column(name = "location", length = 200, nullable = false)
    private String location;

    @Column(name = "memo", nullable = false, columnDefinition = "TEXT")
    private String memo;

    @Column(name = "budget")
    private Long budget;

    @Column(name = "actual_cost")
    private Long actualCost;

    @Column(name = "is_weekday_preferred", nullable = false)
    private boolean weekdayPreferred;

    @Column(name = "weekday_notice", length = 255)
    private String weekdayNotice;

    @Enumerated(EnumType.STRING)
    @Column(name = "assignee", length = 16, nullable = false)
    private ExpensePayer assignee;

    @ManyToOne(fetch = FetchType.LAZY) @JoinColumn(name = "synced_schedule_id")
    private UnifiedSchedule syncedSchedule;
}

// 57. wedding_budgets
@Entity
@Table(name = "wedding_budgets")
@SQLRestriction("is_deleted = 0")
@Getter @NoArgsConstructor(access = AccessLevel.PROTECTED) @AllArgsConstructor @Builder
public class WeddingBudget extends BaseEntity {
    @Id @Column(name = "id", length = 36, nullable = false)
    private String id;

    @ManyToOne(fetch = FetchType.LAZY) @JoinColumn(name = "wedding_profile_id", nullable = false)
    private WeddingProfile weddingProfile;

    @Column(name = "title", length = 200, nullable = false)
    private String title;

    @Enumerated(EnumType.STRING)
    @Column(name = "budget_category", length = 32, nullable = false)
    private WeddingBudgetCategory budgetCategory;

    @Enumerated(EnumType.STRING)
    @Column(name = "expense_phase", length = 20, nullable = false)
    private WeddingExpensePhase expensePhase;

    @Column(name = "estimated_budget", nullable = false)
    private long estimatedBudget;

    @Column(name = "deposit", nullable = false)
    private long deposit;

    @Column(name = "balance", nullable = false)
    private long balance;

    @Enumerated(EnumType.STRING)
    @Column(name = "payer", length = 16, nullable = false)
    private ExpensePayer payer;

    @Enumerated(EnumType.STRING)
    @Column(name = "payment_status", length = 20, nullable = false)
    private BudgetPaymentStatus paymentStatus;

    @Column(name = "is_deposit_paid", nullable = false)
    private boolean depositPaid;

    @Column(name = "is_balance_paid", nullable = false)
    private boolean balancePaid;

    @Column(name = "balance_due_date")
    private LocalDate balanceDueDate;

    @ManyToOne(fetch = FetchType.LAZY) @JoinColumn(name = "synced_balance_schedule_id")
    private UnifiedSchedule syncedBalanceSchedule;

    @Enumerated(EnumType.STRING)
    @Column(name = "payment_method", length = 20, nullable = false)
    private WeddingPaymentMethod paymentMethod;

    @Column(name = "installment_months", nullable = false)
    private int installmentMonths;

    @Column(name = "cash_receipt_issued", nullable = false)
    private boolean cashReceiptIssued;

    @Column(name = "memo", nullable = false, columnDefinition = "TEXT")
    private String memo;
}

// 58. wedding_invitation_meetings
@Entity
@Table(name = "wedding_invitation_meetings")
@SQLRestriction("is_deleted = 0")
@Getter @NoArgsConstructor(access = AccessLevel.PROTECTED) @AllArgsConstructor @Builder
public class WeddingInvitationMeeting extends BaseEntity {
    @Id @Column(name = "id", length = 36, nullable = false)
    private String id;

    @ManyToOne(fetch = FetchType.LAZY) @JoinColumn(name = "wedding_profile_id", nullable = false)
    private WeddingProfile weddingProfile;

    @Column(name = "title", length = 150, nullable = false)
    private String title;

    @Column(name = "meeting_date")
    private LocalDate meetingDate;

    @Column(name = "location", length = 200, nullable = false)
    private String location;

    @Enumerated(EnumType.STRING)
    @Column(name = "affiliation", length = 16, nullable = false)
    private ExpensePayer affiliation;

    @Column(name = "attendee_count", nullable = false)
    private int attendeeCount;

    @Column(name = "meal_cost_per_person", nullable = false)
    private int mealCostPerPerson;

    @Column(name = "is_completed", nullable = false)
    private boolean completed;
}

// 59. wedding_after_tasks
@Entity
@Table(name = "wedding_after_tasks")
@SQLRestriction("is_deleted = 0")
@Getter @NoArgsConstructor(access = AccessLevel.PROTECTED) @AllArgsConstructor @Builder
public class WeddingAfterTask extends BaseEntity {
    @Id @Column(name = "id", length = 36, nullable = false)
    private String id;

    @ManyToOne(fetch = FetchType.LAZY) @JoinColumn(name = "wedding_profile_id", nullable = false)
    private WeddingProfile weddingProfile;

    @Column(name = "title", length = 200, nullable = false)
    private String title;

    @Column(name = "is_completed", nullable = false)
    private boolean completed;

    @Column(name = "cost_amount", nullable = false)
    private long costAmount;

    @Column(name = "memo", length = 500, nullable = false)
    private String memo;
}

// 60. hobbies
@Entity
@Table(name = "hobbies")
@SQLRestriction("is_deleted = 0")
@Getter @NoArgsConstructor(access = AccessLevel.PROTECTED) @AllArgsConstructor @Builder
public class Hobby extends BaseEntity {
    @Id @Column(name = "id", length = 36, nullable = false)
    private String id;

    @ManyToOne(fetch = FetchType.LAZY) @JoinColumn(name = "user_id", nullable = false)
    private User user;

    @ManyToOne(fetch = FetchType.LAZY) @JoinColumn(name = "category_id")
    private Category category;

    @Column(name = "name", length = 80, nullable = false)
    private String name;

    @Column(name = "icon", length = 64, nullable = false)
    private String icon;

    @Column(name = "image_url", length = 1000)
    private String imageUrl;

    @Column(name = "start_date", nullable = false)
    private LocalDate startDate;

    @Column(name = "color_hex", length = 16, nullable = false)
    private String colorHex;

    @Column(name = "memo", length = 500)
    private String memo;

    @OneToMany(mappedBy = "hobby", cascade = CascadeType.ALL, orphanRemoval = true)
    @Builder.Default
    private List<HobbySchedule> schedules = new ArrayList<>();
}

// 61. hobby_schedules
@Entity
@Table(name = "hobby_schedules")
@SQLRestriction("is_deleted = 0")
@Getter @NoArgsConstructor(access = AccessLevel.PROTECTED) @AllArgsConstructor @Builder
public class HobbySchedule extends BaseEntity {
    @Id @Column(name = "id", length = 36, nullable = false)
    private String id;

    @ManyToOne(fetch = FetchType.LAZY) @JoinColumn(name = "hobby_id", nullable = false)
    private Hobby hobby;

    @Column(name = "title", length = 200, nullable = false)
    private String title;

    @Column(name = "schedule_at", nullable = false, columnDefinition = "DATETIME(3)")
    private LocalDateTime scheduleAt;

    @Column(name = "has_time", nullable = false)
    private boolean hasTime;

    @Column(name = "location", length = 200)
    private String location;

    @Column(name = "memo", columnDefinition = "TEXT")
    private String memo;

    @Column(name = "is_completed", nullable = false)
    private boolean completed;
}

// 62. appointments
@Entity
@Table(name = "appointments")
@SQLRestriction("is_deleted = 0")
@Getter @NoArgsConstructor(access = AccessLevel.PROTECTED) @AllArgsConstructor @Builder
public class Appointment extends BaseEntity {
    @Id @Column(name = "id", length = 36, nullable = false)
    private String id;

    @ManyToOne(fetch = FetchType.LAZY) @JoinColumn(name = "user_id", nullable = false)
    private User user;

    @ManyToOne(fetch = FetchType.LAZY) @JoinColumn(name = "category_id", nullable = false)
    private Category category;

    @Column(name = "title", length = 200, nullable = false)
    private String title;

    @Column(name = "appointment_date", nullable = false)
    private LocalDate appointmentDate;

    @Column(name = "appointment_time", length = 5, columnDefinition = "CHAR(5)")
    private String appointmentTime;

    @Column(name = "is_all_day", nullable = false)
    private boolean allDay;

    @Column(name = "location", length = 200)
    private String location;

    @JdbcTypeCode(SqlTypes.JSON)
    @Column(name = "with_people_json", nullable = false, columnDefinition = "JSON")
    private List<String> withPeople;

    @Column(name = "memo", columnDefinition = "TEXT")
    private String memo;

    @Column(name = "is_archived", nullable = false)
    private boolean archived;

    @OneToMany(mappedBy = "appointment", cascade = CascadeType.ALL, orphanRemoval = true)
    @Builder.Default
    private List<AppointmentSubtask> subtasks = new ArrayList<>();
}

// 63. appointment_subtasks
@Entity
@Table(name = "appointment_subtasks")
@SQLRestriction("is_deleted = 0")
@Getter @NoArgsConstructor(access = AccessLevel.PROTECTED) @AllArgsConstructor @Builder
public class AppointmentSubtask extends BaseEntity {
    @Id @Column(name = "id", length = 36, nullable = false)
    private String id;

    @ManyToOne(fetch = FetchType.LAZY) @JoinColumn(name = "appointment_id", nullable = false)
    private Appointment appointment;

    @Column(name = "title", length = 200, nullable = false)
    private String title;

    @Column(name = "is_done", nullable = false)
    private boolean done;

    @Column(name = "sort_order", nullable = false)
    private int sortOrder;
}

// 64. goals
@Entity
@Table(name = "goals")
@SQLRestriction("is_deleted = 0")
@Getter @NoArgsConstructor(access = AccessLevel.PROTECTED) @AllArgsConstructor @Builder
public class Goal extends BaseEntity {
    @Id @Column(name = "id", length = 36, nullable = false)
    private String id;

    @ManyToOne(fetch = FetchType.LAZY) @JoinColumn(name = "user_id", nullable = false)
    private User user;

    @ManyToOne(fetch = FetchType.LAZY) @JoinColumn(name = "category_id", nullable = false)
    private Category category;

    @Column(name = "title", length = 200, nullable = false)
    private String title;

    @Enumerated(EnumType.STRING)
    @Column(name = "goal_type", length = 16, nullable = false)
    private GoalType goalType;

    @Column(name = "target_year")
    private Integer targetYear;

    @Column(name = "target_month")
    private Integer targetMonth;

    @Column(name = "deadline")
    private LocalDate deadline;

    @Enumerated(EnumType.STRING)
    @Column(name = "status", length = 20, nullable = false)
    private GoalStatus status;

    @Column(name = "is_completed", nullable = false)
    private boolean completed;

    @Column(name = "completed_at", columnDefinition = "DATETIME(3)")
    private LocalDateTime completedAt;

    @Enumerated(EnumType.STRING)
    @Column(name = "highlighter", length = 16, nullable = false)
    private HighlighterColor highlighter;

    @Column(name = "show_in_calendar", nullable = false)
    private boolean showInCalendar;

    @Column(name = "memo", columnDefinition = "TEXT")
    private String memo;
}

// 65. routines
@Entity
@Table(name = "routines")
@SQLRestriction("is_deleted = 0")
@Getter @NoArgsConstructor(access = AccessLevel.PROTECTED) @AllArgsConstructor @Builder
public class Routine extends BaseEntity {
    @Id @Column(name = "id", length = 36, nullable = false)
    private String id;

    @ManyToOne(fetch = FetchType.LAZY) @JoinColumn(name = "user_id", nullable = false)
    private User user;

    @ManyToOne(fetch = FetchType.LAZY) @JoinColumn(name = "category_id", nullable = false)
    private Category category;

    @Column(name = "title", length = 200, nullable = false)
    private String title;

    @JdbcTypeCode(SqlTypes.JSON)
    @Column(name = "days_of_week_json", nullable = false, columnDefinition = "JSON")
    private List<Integer> daysOfWeek;

    @Column(name = "start_time", length = 5, nullable = false, columnDefinition = "CHAR(5)")
    private String startTime;

    @Column(name = "end_time", length = 5, nullable = false, columnDefinition = "CHAR(5)")
    private String endTime;

    @Column(name = "color_hex", length = 16, nullable = false)
    private String colorHex;

    @Column(name = "location", length = 200)
    private String location;

    @Column(name = "memo", columnDefinition = "TEXT")
    private String memo;

    @Column(name = "is_archived", nullable = false)
    private boolean archived;
}
```

#### 4.2.4 프리셋 / 마스터 데이터 전용 엔티티 (26개 테이블)

```java
// 66. preset_category_types
@Entity @Table(name = "preset_category_types") @SQLRestriction("is_deleted = 0")
@Getter @NoArgsConstructor(access = AccessLevel.PROTECTED) @AllArgsConstructor @Builder
public class PresetCategoryType extends BaseEntity {
    @Id @Column(name = "category_key", length = 32, nullable = false) private String categoryKey;
    @Column(name = "label_ko", length = 40, nullable = false) private String labelKo;
    @Column(name = "category_group", length = 16, nullable = false) private String categoryGroup;
    @Column(name = "default_icon_key", length = 64, nullable = false) private String defaultIconKey;
    @Column(name = "default_color_hex", length = 16, nullable = false) private String defaultColorHex;
    @Column(name = "title_placeholder", length = 150, nullable = false) private String titlePlaceholder;
    @Column(name = "default_google_sync", nullable = false) private boolean defaultGoogleSync;
    @Column(name = "google_color_id", length = 4, nullable = false) private String googleColorId;
    @Column(name = "sort_order", nullable = false) private int sortOrder;
}

// 67. preset_icons
@Entity @Table(name = "preset_icons") @SQLRestriction("is_deleted = 0")
@Getter @NoArgsConstructor(access = AccessLevel.PROTECTED) @AllArgsConstructor @Builder
public class PresetIcon extends BaseEntity {
    @Id @Column(name = "icon_key", length = 64, nullable = false) private String iconKey;
    @Column(name = "slug", length = 40, nullable = false) private String slug;
    @Column(name = "label_ko", length = 40, nullable = false) private String labelKo;
    @Column(name = "icon_group", length = 30, nullable = false) private String iconGroup;
    @Column(name = "style", length = 16, nullable = false) private String style;
    @Column(name = "asset_path", length = 200, nullable = false) private String assetPath;
    @Column(name = "is_quick_preset", nullable = false) private boolean quickPreset;
    @Column(name = "is_profile_preset", nullable = false) private boolean profilePreset;
    @Column(name = "is_group_preset", nullable = false) private boolean groupPreset;
    @Column(name = "sort_order", nullable = false) private int sortOrder;
}

// 68. preset_color_palettes
@Entity @Table(name = "preset_color_palettes") @SQLRestriction("is_deleted = 0")
@Getter @NoArgsConstructor(access = AccessLevel.PROTECTED) @AllArgsConstructor @Builder
public class PresetColorPalette extends BaseEntity {
    @Id @GeneratedValue(strategy = GenerationType.IDENTITY) private Long id;
    @Column(name = "palette_type", length = 32, nullable = false) private String paletteType;
    @Column(name = "group_name", length = 40, nullable = false) private String groupName;
    @Column(name = "color_name", length = 40) private String colorName;
    @Column(name = "hex_code", length = 16, nullable = false) private String hexCode;
    @Column(name = "sort_order", nullable = false) private int sortOrder;
}

// 69. preset_skin_themes
@Entity @Table(name = "preset_skin_themes") @SQLRestriction("is_deleted = 0")
@Getter @NoArgsConstructor(access = AccessLevel.PROTECTED) @AllArgsConstructor @Builder
public class PresetSkinTheme extends BaseEntity {
    @Id @Column(name = "id", length = 50, nullable = false) private String id;
    @Column(name = "name", length = 60, nullable = false) private String name;
    @Column(name = "background_color", length = 16, nullable = false) private String backgroundColor;
    @Column(name = "pattern_type", length = 24, nullable = false) private String patternType;
    @Column(name = "pattern_color", length = 16, nullable = false) private String patternColor;
    @Column(name = "pattern_opacity", precision = 4, scale = 2, nullable = false) private BigDecimal patternOpacity;
    @Column(name = "border_style", length = 24, nullable = false) private String borderStyle;
    @Column(name = "border_color", length = 16, nullable = false) private String borderColor;
    @Column(name = "border_width", precision = 4, scale = 1, nullable = false) private BigDecimal borderWidth;
    @Column(name = "border_radius", precision = 5, scale = 1, nullable = false) private BigDecimal borderRadius;
    @Column(name = "accent_emoji", length = 16, nullable = false) private String accentEmoji;
    @Column(name = "text_color", length = 16, nullable = false) private String textColor;
    @Column(name = "sort_order", nullable = false) private int sortOrder;
}

// 70. preset_calendar_themes
@Entity @Table(name = "preset_calendar_themes") @SQLRestriction("is_deleted = 0")
@Getter @NoArgsConstructor(access = AccessLevel.PROTECTED) @AllArgsConstructor @Builder
public class PresetCalendarTheme extends BaseEntity {
    @Id @GeneratedValue(strategy = GenerationType.IDENTITY) private Long id;
    @Column(name = "name", length = 40, nullable = false, unique = true) private String name;
    @Column(name = "accent_color_hex", length = 16, nullable = false) private String accentColorHex;
    @Column(name = "selected_bg_color_hex", length = 16, nullable = false) private String selectedBgColorHex;
    @Column(name = "selected_border_hex", length = 16, nullable = false) private String selectedBorderHex;
    @Column(name = "sort_order", nullable = false) private int sortOrder;
}

// 71. preset_official_exams
@Entity @Table(name = "preset_official_exams") @SQLRestriction("is_deleted = 0")
@Getter @NoArgsConstructor(access = AccessLevel.PROTECTED) @AllArgsConstructor @Builder
public class PresetOfficialExam extends BaseEntity {
    @Id @Column(name = "id", length = 40, nullable = false) private String id;
    @Column(name = "group_category", length = 40, nullable = false) private String groupCategory;
    @Column(name = "title", length = 150, nullable = false) private String title;
    @Column(name = "description", length = 300, nullable = false) private String description;
    @Column(name = "color_hex", length = 16, nullable = false) private String colorHex;
    @Enumerated(EnumType.STRING) @Column(name = "exam_type", length = 20, nullable = false) private ExamType examType;
    @JdbcTypeCode(SqlTypes.JSON) @Column(name = "default_checklist_json", nullable = false, columnDefinition = "JSON") private List<String> defaultChecklist;
    @Column(name = "sort_order", nullable = false) private int sortOrder;
    @OneToMany(mappedBy = "examPreset", cascade = CascadeType.ALL) @Builder.Default private List<PresetOfficialExamRound> rounds = new ArrayList<>();
}

// 72. preset_official_exam_rounds
@Entity @Table(name = "preset_official_exam_rounds") @SQLRestriction("is_deleted = 0")
@Getter @NoArgsConstructor(access = AccessLevel.PROTECTED) @AllArgsConstructor @Builder
public class PresetOfficialExamRound extends BaseEntity {
    @Id @GeneratedValue(strategy = GenerationType.IDENTITY) private Long id;
    @ManyToOne(fetch = FetchType.LAZY) @JoinColumn(name = "exam_preset_id", nullable = false) private PresetOfficialExam examPreset;
    @Column(name = "round_name", length = 120, nullable = false) private String roundName;
    @Column(name = "exam_year", nullable = false) private int examYear;
    @Column(name = "registration_start_date") private LocalDate registrationStartDate;
    @Column(name = "registration_end_date") private LocalDate registrationEndDate;
    @Column(name = "exam_date", nullable = false) private LocalDate examDate;
    @Column(name = "result_date") private LocalDate resultDate;
    @Column(name = "sort_order", nullable = false) private int sortOrder;
    @OneToMany(mappedBy = "round", cascade = CascadeType.ALL) @Builder.Default private List<PresetOfficialExamStage> stages = new ArrayList<>();
}

// 73. preset_official_exam_stages
@Entity @Table(name = "preset_official_exam_stages") @SQLRestriction("is_deleted = 0")
@Getter @NoArgsConstructor(access = AccessLevel.PROTECTED) @AllArgsConstructor @Builder
public class PresetOfficialExamStage extends BaseEntity {
    @Id @Column(name = "id", length = 40, nullable = false) private String id;
    @ManyToOne(fetch = FetchType.LAZY) @JoinColumn(name = "round_id", nullable = false) private PresetOfficialExamRound round;
    @Enumerated(EnumType.STRING) @Column(name = "stage_type", length = 24, nullable = false) private ExamStageType stageType;
    @Column(name = "name", length = 120, nullable = false) private String name;
    @Column(name = "start_date", nullable = false) private LocalDate startDate;
    @Column(name = "end_date") private LocalDate endDate;
    @Column(name = "test_time", length = 100) private String testTime;
    @Column(name = "location", length = 150) private String location;
    @JdbcTypeCode(SqlTypes.JSON) @Column(name = "checklist_json", columnDefinition = "JSON") private List<String> checklist;
    @Column(name = "sort_order", nullable = false) private int sortOrder;
}

// 74. preset_pet_species
@Entity @Table(name = "preset_pet_species") @SQLRestriction("is_deleted = 0")
@Getter @NoArgsConstructor(access = AccessLevel.PROTECTED) @AllArgsConstructor @Builder
public class PresetPetSpecies extends BaseEntity {
    @Id @Column(name = "species_key", length = 32, nullable = false) private String speciesKey;
    @Column(name = "label_ko", length = 40, nullable = false) private String labelKo;
    @Column(name = "emoji", length = 16, nullable = false) private String emoji;
    @Column(name = "sort_order", nullable = false) private int sortOrder;
    @OneToMany(mappedBy = "species", cascade = CascadeType.ALL) @Builder.Default private List<PresetPetBreed> breeds = new ArrayList<>();
}

// 75. preset_pet_breeds
@Entity @Table(name = "preset_pet_breeds") @SQLRestriction("is_deleted = 0")
@Getter @NoArgsConstructor(access = AccessLevel.PROTECTED) @AllArgsConstructor @Builder
public class PresetPetBreed extends BaseEntity {
    @Id @GeneratedValue(strategy = GenerationType.IDENTITY) private Long id;
    @ManyToOne(fetch = FetchType.LAZY) @JoinColumn(name = "species_key", nullable = false) private PresetPetSpecies species;
    @Column(name = "breed_name", length = 60, nullable = false) private String breedName;
    @Column(name = "sort_order", nullable = false) private int sortOrder;
}

// 76. preset_baby_vaccines
@Entity @Table(name = "preset_baby_vaccines") @SQLRestriction("is_deleted = 0")
@Getter @NoArgsConstructor(access = AccessLevel.PROTECTED) @AllArgsConstructor @Builder
public class PresetBabyVaccine extends BaseEntity {
    @Id @Column(name = "vaccine_code", length = 40, nullable = false) private String vaccineCode;
    @Column(name = "name", length = 80, nullable = false) private String name;
    @Column(name = "disease", length = 100, nullable = false) private String disease;
    @Column(name = "recommended_age_months", nullable = false) private int recommendedAgeMonths;
    @Column(name = "recommended_age_label", length = 60, nullable = false) private String recommendedAgeLabel;
    @Column(name = "memo", length = 300, nullable = false) private String memo;
    @Column(name = "sort_order", nullable = false) private int sortOrder;
}

// 77. preset_baby_checkups
@Entity @Table(name = "preset_baby_checkups") @SQLRestriction("is_deleted = 0")
@Getter @NoArgsConstructor(access = AccessLevel.PROTECTED) @AllArgsConstructor @Builder
public class PresetBabyCheckup extends BaseEntity {
    @Id @Column(name = "stage", nullable = false) private Integer stage;
    @Column(name = "name", length = 100, nullable = false) private String name;
    @Column(name = "start_days", nullable = false) private int startDays;
    @Column(name = "end_days", nullable = false) private int endDays;
    @Column(name = "period_label", length = 60, nullable = false) private String periodLabel;
    @Column(name = "memo", length = 300, nullable = false) private String memo;
}

// 78. preset_baby_milestones
@Entity @Table(name = "preset_baby_milestones") @SQLRestriction("is_deleted = 0")
@Getter @NoArgsConstructor(access = AccessLevel.PROTECTED) @AllArgsConstructor @Builder
public class PresetBabyMilestone extends BaseEntity {
    @Id @GeneratedValue(strategy = GenerationType.IDENTITY) private Long id;
    @Column(name = "milestone_days", nullable = false, unique = true) private int milestoneDays;
    @Column(name = "label", length = 40, nullable = false) private String label;
    @Column(name = "description", length = 255, nullable = false) private String description;
    @JdbcTypeCode(SqlTypes.JSON) @Column(name = "checklist_json", columnDefinition = "JSON") private List<String> checklist;
}

// 79. preset_kpop_artists
@Entity @Table(name = "preset_kpop_artists") @SQLRestriction("is_deleted = 0")
@Getter @NoArgsConstructor(access = AccessLevel.PROTECTED) @AllArgsConstructor @Builder
public class PresetKpopArtist extends BaseEntity {
    @Id @Column(name = "id", length = 40, nullable = false) private String id;
    @Column(name = "group_name", length = 80, nullable = false) private String groupName;
    @Column(name = "fandom_name", length = 80, nullable = false) private String fandomName;
    @Column(name = "debut_date", nullable = false) private LocalDate debutDate;
    @Column(name = "official_color_hex", length = 16, nullable = false) private String officialColorHex;
    @Column(name = "emoji", length = 16, nullable = false) private String emoji;
    @Column(name = "sort_order", nullable = false) private int sortOrder;
    @OneToMany(mappedBy = "artist", cascade = CascadeType.ALL) @Builder.Default private List<PresetKpopMember> members = new ArrayList<>();
}

// 80. preset_kpop_members
@Entity @Table(name = "preset_kpop_members") @SQLRestriction("is_deleted = 0")
@Getter @NoArgsConstructor(access = AccessLevel.PROTECTED) @AllArgsConstructor @Builder
public class PresetKpopMember extends BaseEntity {
    @Id @GeneratedValue(strategy = GenerationType.IDENTITY) private Long id;
    @ManyToOne(fetch = FetchType.LAZY) @JoinColumn(name = "artist_id", nullable = false) private PresetKpopArtist artist;
    @Column(name = "name", length = 60, nullable = false) private String name;
    @Column(name = "birth_date", nullable = false) private LocalDate birthDate;
    @Column(name = "position", length = 80, nullable = false) private String position;
    @Column(name = "emoji", length = 16, nullable = false) private String emoji;
    @Column(name = "sort_order", nullable = false) private int sortOrder;
}

// 81. preset_hobby_icons
@Entity @Table(name = "preset_hobby_icons") @SQLRestriction("is_deleted = 0")
@Getter @NoArgsConstructor(access = AccessLevel.PROTECTED) @AllArgsConstructor @Builder
public class PresetHobbyIcon extends BaseEntity {
    @Id @GeneratedValue(strategy = GenerationType.IDENTITY) private Long id;
    @Column(name = "icon", length = 16, nullable = false) private String icon;
    @Column(name = "label", length = 40, nullable = false) private String label;
    @Column(name = "icon_group", length = 30, nullable = false) private String iconGroup;
    @Column(name = "sort_order", nullable = false) private int sortOrder;
}

// 82. preset_travel_packing_items
@Entity @Table(name = "preset_travel_packing_items") @SQLRestriction("is_deleted = 0")
@Getter @NoArgsConstructor(access = AccessLevel.PROTECTED) @AllArgsConstructor @Builder
public class PresetTravelPackingItem extends BaseEntity {
    @Id @Column(name = "id", length = 32, nullable = false) private String id;
    @Column(name = "title", length = 100, nullable = false) private String title;
    @Column(name = "category", length = 40, nullable = false) private String category;
    @Column(name = "sort_order", nullable = false) private int sortOrder;
}

// 83. preset_wedding_checklists
@Entity @Table(name = "preset_wedding_checklists") @SQLRestriction("is_deleted = 0")
@Getter @NoArgsConstructor(access = AccessLevel.PROTECTED) @AllArgsConstructor @Builder
public class PresetWeddingChecklist extends BaseEntity {
    @Id @Column(name = "id", length = 32, nullable = false) private String id;
    @Column(name = "order_index", nullable = false) private int orderIndex;
    @Column(name = "title", length = 150, nullable = false) private String title;
    @Column(name = "standard_offset_days", nullable = false) private int standardOffsetDays;
    @Enumerated(EnumType.STRING) @Column(name = "stage", length = 32, nullable = false) private WeddingStage stage;
    @Column(name = "is_weekday_preferred", nullable = false) private boolean weekdayPreferred;
    @Column(name = "weekday_notice", length = 255) private String weekdayNotice;
    @Column(name = "is_starter_item", nullable = false) private boolean starterItem;
}

// 84. preset_wedding_budget_templates
@Entity @Table(name = "preset_wedding_budget_templates") @SQLRestriction("is_deleted = 0")
@Getter @NoArgsConstructor(access = AccessLevel.PROTECTED) @AllArgsConstructor @Builder
public class PresetWeddingBudgetTemplate extends BaseEntity {
    @Id @Column(name = "id", length = 20, nullable = false) private String id;
    @Column(name = "order_index", nullable = false) private int orderIndex;
    @Enumerated(EnumType.STRING) @Column(name = "budget_category", length = 32, nullable = false) private WeddingBudgetCategory budgetCategory;
    @Column(name = "title", length = 150, nullable = false) private String title;
    @Column(name = "default_estimated_budget", nullable = false) private long defaultEstimatedBudget;
    @Column(name = "default_deposit", nullable = false) private long defaultDeposit;
    @Column(name = "default_balance", nullable = false) private long defaultBalance;
    @Enumerated(EnumType.STRING) @Column(name = "default_payer", length = 16, nullable = false) private ExpensePayer defaultPayer;
    @Column(name = "tip", length = 300, nullable = false) private String tip;
}

// 85. preset_wedding_after_tasks
@Entity @Table(name = "preset_wedding_after_tasks") @SQLRestriction("is_deleted = 0")
@Getter @NoArgsConstructor(access = AccessLevel.PROTECTED) @AllArgsConstructor @Builder
public class PresetWeddingAfterTask extends BaseEntity {
    @Id @Column(name = "id", length = 20, nullable = false) private String id;
    @Column(name = "title", length = 150, nullable = false) private String title;
    @Column(name = "sort_order", nullable = false) private int sortOrder;
}

// 86. preset_y2k_stickers
@Entity @Table(name = "preset_y2k_stickers") @SQLRestriction("is_deleted = 0")
@Getter @NoArgsConstructor(access = AccessLevel.PROTECTED) @AllArgsConstructor @Builder
public class PresetY2kSticker extends BaseEntity {
    @Id @Column(name = "id", length = 32, nullable = false) private String id;
    @Column(name = "pack_category", length = 24, nullable = false) private String packCategory;
    @Column(name = "name", length = 60, nullable = false) private String name;
    @Column(name = "icon", length = 16, nullable = false) private String icon;
    @Column(name = "is_pro", nullable = false) private boolean pro;
    @Column(name = "is_tape", nullable = false) private boolean tape;
    @Column(name = "default_tape_color", length = 16, nullable = false) private String defaultTapeColor;
    @Column(name = "sort_order", nullable = false) private int sortOrder;
}

// 87. preset_military_branches
@Entity @Table(name = "preset_military_branches") @SQLRestriction("is_deleted = 0")
@Getter @NoArgsConstructor(access = AccessLevel.PROTECTED) @AllArgsConstructor @Builder
public class PresetMilitaryBranch extends BaseEntity {
    @Id @Column(name = "branch_code", length = 20, nullable = false) private String branchCode;
    @Column(name = "label_ko", length = 30, nullable = false) private String labelKo;
    @Column(name = "total_service_months", nullable = false) private int totalServiceMonths;
    @Column(name = "months_to_pfc", nullable = false) private int monthsToPfc;
    @Column(name = "months_to_corporal", nullable = false) private int monthsToCorporal;
    @Column(name = "months_to_sergeant", nullable = false) private int monthsToSergeant;
}

// 88. preset_korean_holidays
@Entity @Table(name = "preset_korean_holidays") @SQLRestriction("is_deleted = 0")
@Getter @NoArgsConstructor(access = AccessLevel.PROTECTED) @AllArgsConstructor @Builder
public class PresetKoreanHoliday extends BaseEntity {
    @Id @Column(name = "month_day", length = 5, nullable = false, columnDefinition = "CHAR(5)") private String monthDay;
    @Column(name = "holiday_name", length = 40, nullable = false) private String holidayName;
    @Column(name = "is_solar", nullable = false) private boolean solar;
}

// 89. preset_forbidden_nicknames
@Entity @Table(name = "preset_forbidden_nicknames") @SQLRestriction("is_deleted = 0")
@Getter @NoArgsConstructor(access = AccessLevel.PROTECTED) @AllArgsConstructor @Builder
public class PresetForbiddenNickname extends BaseEntity {
    @Id @GeneratedValue(strategy = GenerationType.IDENTITY) private Long id;
    @Column(name = "token", length = 40, nullable = false, unique = true) private String token;
    @Column(name = "reason", length = 40, nullable = false) private String reason;
}

// 90. preset_legal_documents (복합키 IdClass)
@Embeddable
@Getter @NoArgsConstructor @AllArgsConstructor @EqualsAndHashCode
public class PresetLegalDocumentId implements Serializable {
    @Column(name = "doc_type", length = 32, nullable = false) private String docType;
    @Column(name = "version", length = 20, nullable = false) private String version;
}

@Entity @Table(name = "preset_legal_documents") @SQLRestriction("is_deleted = 0")
@Getter @NoArgsConstructor(access = AccessLevel.PROTECTED) @AllArgsConstructor @Builder
public class PresetLegalDocument extends BaseEntity {
    @EmbeddedId private PresetLegalDocumentId id;
    @Column(name = "title", length = 120, nullable = false) private String title;
    @Column(name = "body", nullable = false, columnDefinition = "LONGTEXT") private String body;
    @Column(name = "is_required", nullable = false) private boolean required;
}

// 91. preset_quick_suggestions
@Entity @Table(name = "preset_quick_suggestions") @SQLRestriction("is_deleted = 0")
@Getter @NoArgsConstructor(access = AccessLevel.PROTECTED) @AllArgsConstructor @Builder
public class PresetQuickSuggestion extends BaseEntity {
    @Id @GeneratedValue(strategy = GenerationType.IDENTITY) private Long id;
    @Column(name = "suggestion_type", length = 40, nullable = false) private String suggestionType;
    @Column(name = "value_key", length = 80, nullable = false) private String valueKey;
    @Column(name = "label", length = 150, nullable = false) private String label;
    @Column(name = "extra_meta", length = 150) private String extraMeta;
    @Column(name = "sort_order", nullable = false) private int sortOrder;
}
```

---

### 4.3 REST API 엔드포인트 통합 명세 및 Request / Response DTO JSON

#### 4.3.1 공통 응답 래퍼 (`ApiResponse<T>`) 및 에러 규약

모든 API 응답은 일관된 Envelope 구조를 반환합니다.

```json
// 성공 응답 (HTTP 200 / 201)
{
  "success": true,
  "data": { },
  "meta": {
    "serverTime": "2026-12-01T09:00:00.000+09:00",
    "requestId": "req_9f4b2c1a8e70"
  },
  "error": null
}

// 실패 응답 (HTTP 400 / 401 / 403 / 404 / 409 / 422 / 500)
{
  "success": false,
  "data": null,
  "meta": {
    "serverTime": "2026-12-01T09:00:00.000+09:00",
    "requestId": "req_9f4b2c1a8e71"
  },
  "error": {
    "code": "HANDLE_ALREADY_EXISTS",
    "message": "이미 사용 중인 닉네임#태그 조합입니다.",
    "fieldErrors": [
      { "field": "nickname", "reason": "금칙어가 포함되어 있거나 중복되었습니다." }
    ]
  }
}
```

#### 4.3.2 전 도메인 REST API 엔드포인트 명세표 (`/api/v1`)

| 도메인 | Method | Endpoint URL | 인증 | 핵심 기능 설명 |
|---|---|---|---|---|
| **인증/세션** | `POST` | `/api/v1/auth/oauth/{provider}` | Public | Google/Apple/Kakao ID Token 검증 → JWT 발급 및 최초 `users`/`user_settings` 생성 |
| **인증/세션** | `POST` | `/api/v1/auth/refresh` | Refresh | Refresh Token Rotation으로 신규 Access/Refresh JWT 발급 |
| **인증/세션** | `POST` | `/api/v1/auth/logout` | Bearer | 서버 측 Refresh Token 폐기 및 FCM 토큰 해제 |
| **인증/세션** | `DELETE` | `/api/v1/users/me` | Bearer | 회원 탈퇴 (전체 사용자 데이터 Soft Delete + 30일 후 배치 물리 파기) |
| **프로필/약관** | `GET` | `/api/v1/users/me` | Bearer | 내 프로필(`AppUser`), 설정(`UserSetting`), 법적 약관 동의 현황 조회 |
| **프로필/약관** | `PATCH` | `/api/v1/users/me` | Bearer | 닉네임(금칙어·유니크 검증), 아바타 아이콘, 프로필 이미지 URL 수정 |
| **프로필/약관** | `PUT` | `/api/v1/users/me/settings` | Bearer | 대시보드 뷰 모드, 폰트, 캘린더 표시/외부연동, 알림/권한 설정 전체 저장 |
| **프로필/약관** | `PUT` | `/api/v1/users/me/legal-consent` | Bearer | 필수 약관(v1.0) 및 마케팅 수신 동의 시각(정보통신망법 제50조) 기록 |
| **프리셋 마스터** | `GET` | `/api/v1/presets/bootstrap` | Public | 앱 기동 시 카테고리/아이콘/컬러/스킨/테마/공휴일/금칙어/약관/빠른추천 일괄 내려받기 (`ETag` 캐시) |
| **프리셋 마스터** | `GET` | `/api/v1/presets/exams?includeExpired=false` | Public | 공식 시험·자격증 공시 일정(만료 자동 필터링) 및 회차·단계 조회 |
| **프리셋 마스터** | `GET` | `/api/v1/presets/pets` | Public | 반려동물 대분류 28종 + 품종 142종 계층 목록 조회 |
| **프리셋 마스터** | `GET` | `/api/v1/presets/baby` | Public | 아기 국가 필수 예방접종 35차수 · 영유아 검진 8차수 · 성장 마일스톤 7종 조회 |
| **프리셋 마스터** | `GET` | `/api/v1/presets/kpop` | Public | K-POP 아티스트 16그룹 및 멤버 107명 생일·포지션 프리셋 조회 |
| **프리셋 마스터** | `GET` | `/api/v1/presets/wedding` | Public | 웨딩 표준 체크리스트 57항목 · 60대 예산 마스터 · 사후 정산 6항목 조회 |
| **프리셋 마스터** | `GET` | `/api/v1/presets/extras` | Public | 취미 아이콘 30종 · 여행 짐싸기 5종 · Y2K 스티커 28종 · 군종 규정 5종 조회 |
| **친구/파트너** | `GET` | `/api/v1/friends?status=accepted` | Bearer | 친구 목록(`accepted`/`pending`/`incoming`/`blocked`) 조회 |
| **친구/파트너** | `GET` | `/api/v1/users/search?handle={nickname#tag}` | Bearer | 배틀태그(`소영#7F2K`) 정확 일치 유저 검색 |
| **친구/파트너** | `POST` | `/api/v1/friends/requests` | Bearer | 친구 요청 전송 (양방향 `pending`/`incoming` 생성) |
| **친구/파트너** | `PATCH` | `/api/v1/friends/{relationshipId}` | Bearer | 친구 수락(`accepted`), 차단(`blocked`), 별명(`alias`) 수정 |
| **친구/파트너** | `DELETE` | `/api/v1/friends/{relationshipId}` | Bearer | 친구 삭제/요청 취소 (`travel_companions.companion_name`은 유지) |
| **친구/파트너** | `POST` | `/api/v1/partner-links` | Bearer | 커플/군대/웨딩 1:1 실시간 파트너 동기화 룸 생성 및 연결 |
| **친구/파트너** | `PATCH` | `/api/v1/partner-links/{roomId}/metadata` | Bearer | 파트너 공유 메타데이터 동기화 갱신 |
| **카테고리** | `GET` | `/api/v1/categories?includeHidden=true` | Bearer | 사용자의 모든 카테고리 인스턴스 및 커스텀 태그 조회 |
| **카테고리** | `POST` | `/api/v1/categories` | Bearer | 신규 카테고리 생성 (동일 `category_key` 다중 생성 허용) |
| **카테고리** | `PATCH` | `/api/v1/categories/{categoryId}` | Bearer | 이름, 아이콘, 배경, 타이포, 스킨, 대시보드 숨김(`isDashboardHidden`) 수정 |
| **카테고리** | `PUT` | `/api/v1/categories/reorder` | Bearer | 대시보드 드래그앤드롭 정렬 순서(`sort_order`) 일괄 저장 |
| **카테고리** | `DELETE` | `/api/v1/categories/{categoryId}` | Bearer | 카테고리 Soft Delete + `trash_items` 스냅샷 생성 (30일 보관) |
| **커스텀 태그** | `POST` | `/api/v1/categories/{categoryKey}/tags` | Bearer | 카테고리별 사용자 정의 커스텀 태그 추가 |
| **커스텀 태그** | `DELETE` | `/api/v1/categories/{categoryKey}/tags/{tagId}` | Bearer | 커스텀 태그 삭제 |
| **통합 일정** | `GET` | `/api/v1/schedules?from=2026-12-01&to=2026-12-31` | Bearer | 기간/카테고리/모임 필터링 통합 캘린더·D-Day·플랜 일정 조회 |
| **통합 일정** | `POST` | `/api/v1/schedules` | Bearer | 일정 생성 (반복 규칙 `repeatRule`, 모임 연동 `roomLinks`, 외부 캘린더 동기화 플래그 포함) |
| **통합 일정** | `PATCH` | `/api/v1/schedules/{scheduleId}` | Bearer | 일정 수정 / 칸반 상태(`kanbanStatus`) 변경 |
| **통합 일정** | `DELETE` | `/api/v1/schedules/{scheduleId}` | Bearer | 일정 Soft Delete + `trash_items` 스냅샷 저장 |
| **모임 방** | `GET` | `/api/v1/groups` | Bearer | 내가 속한 모임 방 목록 및 받은 초대(`group_invitations`) 조회 |
| **모임 방** | `POST` | `/api/v1/groups` | Bearer | 모임 방 생성 (방장 `HOST` 자동 등록 + 7일 다회용 초대코드 발급) |
| **모임 방** | `GET` | `/api/v1/groups/{roomId}` | Bearer | 모임 상세(멤버, 가용시간, 확정일정, 공지, 투표, 정산) 전체 조회 |
| **모임 방** | `POST` | `/api/v1/groups/join-by-code` | Bearer | 초대코드(`HC-XXXXXX`) 검증 후 멤버 참여 (1인 1색 자동 배정) |
| **모임 방** | `POST` | `/api/v1/groups/{roomId}/invitations` | Bearer | 친구 UID 기반 원터치 모임 초대 발송 |
| **모임 방** | `PATCH` | `/api/v1/groups/{roomId}/members/{userId}` | Bearer | 모임 내 닉네임·컬러·송금계좌(암호화) 수정 또는 권한(`HOST`/`SUB_HOST`) 위임 |
| **모임 조율** | `PUT` | `/api/v1/groups/{roomId}/availabilities` | Bearer | 내 가능 날짜·시간대 일괄 저장 및 서버 최적 일정 집계 반환 |
| **모임 조율** | `POST` | `/api/v1/groups/{roomId}/confirm-date` | Bearer | 모임 확정일 지정 + 참여자 공통 일정(`unified_schedules`) 자동 등록 |
| **모임 공지/투표** | `POST` | `/api/v1/groups/{roomId}/notices` | Bearer | 공지 작성 / 핀 고정(`PATCH .../pin`) / 읽음 확인(`POST .../confirm`) / 댓글(`POST .../comments`) |
| **모임 공지/투표** | `POST` | `/api/v1/groups/{roomId}/votes` | Bearer | 투표 생성 / 투표 행사(`POST .../votes/{voteId}/ballots`) / 마감(`POST .../close`) |
| **모임 정산** | `POST` | `/api/v1/groups/{roomId}/settlements` | Bearer | 다차수 정산 등록 (서버가 예외 공제 및 최소 송금 그래프 재계산 후 반환) |
| **모임 정산** | `POST` | `/api/v1/groups/{roomId}/settlements/{recordId}/confirm` | Bearer | 송금 시작 시점 확정(`CONFIRMED`) 및 송금 완료 토글(`PATCH .../transfers/{txId}`) |
| **커플/다이어리** | `GET/PUT` | `/api/v1/couple` | Bearer | 커플 프로필 조회·수정, 이별 유예 30일 시작(`POST /api/v1/couple/breakup`), 재회(`POST /api/v1/couple/reunite`) |
| **커플/다이어리** | `GET/PUT` | `/api/v1/diary/{dateKey}` | Bearer | 일자별(`YYYY-MM-DD`) Y2K 다이어리 본문·투두·캔버스 스티커 조회 및 저장 |
| **군대(곰신)** | `GET/PUT` | `/api/v1/military` | Bearer | 복무 정보·진급/호봉 계산·공유코드 조회·수정 및 출타 CRUD(`/api/v1/military/leaves`) |
| **시험/자격증** | `GET/POST` | `/api/v1/exams` | Bearer | 사용자 시험 프로필 조회·생성(공식 프리셋 1-Click 복사 포함), 단계·과목 CRUD |
| **아기 육아** | `GET/PUT` | `/api/v1/babies/{babyId}` | Bearer | 아기 프로필·섹션순서 조회·수정, 4대 케어 로그(`/care-logs`), 예방접종(`/vaccines`), 검진(`/checkups`), 성장(`/growth`) |
| **반려동물** | `GET/POST` | `/api/v1/pets` | Bearer | 반려동물 패밀리 프로필 CRUD (`PATCH/DELETE /api/v1/pets/{petId}`) |
| **생일/덕질** | `GET/POST` | `/api/v1/birthdays`, `/api/v1/fandoms` | Bearer | 생일 친구(음력/아바타) CRUD 및 덕질 아티스트·탑꾸·멤버 최애순위 CRUD |
| **여행** | `GET/POST` | `/api/v1/travels` | Bearer | 여행 마스터, 동행자 스냅샷, 짐싸기, Day별 일정·교통 좌석, 독립 가계부, 사이계획(`/inter-plans`) CRUD |
| **웨딩** | `GET/PUT` | `/api/v1/weddings/{profileId}` | Bearer | 웨딩 프로필·체크리스트(57항목 일괄 불러오기)·60대 예산표·청첩장 모임·본식 후 정산 CRUD |
| **취미/실용** | `GET/POST` | `/api/v1/hobbies`, `/appointments`, `/goals`, `/routines` | Bearer | 취미·세부일정, 육하원칙 약속·서브태스크, 목표/버킷리스트, 주간 루틴 CRUD |
| **휴지통** | `GET` | `/api/v1/trash` | Bearer | 30일 보관 중인 휴지통 목록 조회 (만료 D-Day 포함) |
| **휴지통** | `POST` | `/api/v1/trash/{trashId}/restore` | Bearer | 원본 테이블 `is_deleted = 0` 복구 및 연관 미러 일정 원복 |
| **휴지통** | `DELETE` | `/api/v1/trash/{trashId}` | Bearer | 영구 삭제 (`DELETE /api/v1/trash` = 휴지통 전체 비우기) |
| **알림 센터** | `GET` | `/api/v1/notifications` | Bearer | 알림 목록 조회, 단건 읽음(`PATCH /{id}/read`), 전체 읽음(`PATCH /read-all`) |
| **백업/복원** | `GET/POST` | `/api/v1/backup/export`, `/api/v1/backup/restore` | Bearer | 전체 사용자 데이터 JSON 스냅샷 내보내기 및 검증 후 일괄 복원 |

---

#### 4.3.3 핵심 API Request / Response DTO JSON 상세 예시

##### ① 소셜 로그인 및 유저 부트스트랩 (`POST /api/v1/auth/oauth/google`)

```json
// Request Body
{
  "idToken": "eyJhbGciOiJSUzI1NiIsImtpZCI6IjE2...",
  "deviceInfo": {
    "platform": "ios",
    "appVersion": "1.0.0+1",
    "fcmToken": "dK8zP2xR9kL..."
  }
}

// Response Body (200 OK)
{
  "success": true,
  "data": {
    "accessToken": "eyJhbGciOiJIUzI1NiJ9.eyJzdWIiOiJ1c3JfMDFK...",
    "refreshToken": "rt_9a82bc41e0344b6d8819e22f7c1093ab",
    "expiresInSeconds": 3600,
    "isNewUser": false,
    "user": {
      "id": "usr_01J9X4K2M8N7P5Q3R1S0T2V4W6",
      "email": "soyoung@example.com",
      "provider": "google",
      "nickname": "소영",
      "tag": "7F2K",
      "fullHandle": "소영#7F2K",
      "profileImageUrl": "https://cdn.haruchip.app/avatars/soyoung.webp",
      "avatarIcon": "simple_chick",
      "userUniqueCode": "HARU-8921-X9",
      "marketingAgreedAt": "2026-11-15T10:20:00.000+09:00",
      "createdAt": "2026-11-15T10:20:00.000+09:00"
    }
  },
  "meta": {
    "serverTime": "2026-12-01T09:00:00.000+09:00",
    "requestId": "req_auth_001"
  },
  "error": null
}
```

##### ② 프리셋 부트스트랩 일괄 조회 (`GET /api/v1/presets/bootstrap`)

```json
// Response Header: ETag: "presets-v2026.12.01-1"
// Response Body (200 OK)
{
  "success": true,
  "data": {
    "presetVersion": "2026.12.01-1",
    "categoryTypes": [
      {
        "categoryKey": "couple",
        "labelKo": "커플",
        "categoryGroup": "emotional",
        "defaultIconKey": "simple_heart",
        "defaultColorHex": "#FFF0F5",
        "titlePlaceholder": "예: 100일 기념일, 제주도 여행",
        "defaultGoogleSync": false,
        "googleColorId": "4",
        "sortOrder": 1
      }
    ],
    "icons": [
      {
        "iconKey": "simple_heart",
        "slug": "heart",
        "labelKo": "하트",
        "iconGroup": "하트/기호",
        "style": "simple",
        "assetPath": "assets/icons/simple/heart.svg",
        "isQuickPreset": true,
        "isProfilePreset": false,
        "isGroupPreset": false,
        "sortOrder": 1
      }
    ],
    "colorPalettes": {
      "free7": ["#FFE699", "#FFD6E0", "#C8E6C9", "#BBDEFB", "#E1BEE7", "#FFCCBC", "#E0E0E0"],
      "roomPastel50": ["#FFD6E0", "#FFE5D9", "#FFF3B0", "#D8F3DC", "#CAF0F8"],
      "y2kTape": ["#FFE4E6", "#FEF3C7", "#DCFCE7", "#E0F2FE", "#F3E8FF", "#FFEDD5"]
    },
    "skinThemes": [
      {
        "id": "y2k_cherry_gingham",
        "name": "체리 깅엄",
        "backgroundColor": "#FFF0F5",
        "patternType": "gingham",
        "patternColor": "#FFB6C1",
        "patternOpacity": 0.25,
        "borderStyle": "dashed",
        "borderColor": "#FF69B4",
        "borderWidth": 1.5,
        "borderRadius": 18.0,
        "accentEmoji": "🍒",
        "textColor": "#881337"
      }
    ],
    "calendarThemes": [
      {
        "name": "포테이토 칩",
        "accentColorHex": "#F59E0B",
        "selectedBgColorHex": "#FFF8E1",
        "selectedBorderHex": "#F59E0B"
      }
    ],
    "koreanHolidays": [
      { "monthDay": "01-01", "holidayName": "신정", "isSolar": true },
      { "monthDay": "12-25", "holidayName": "크리스마스", "isSolar": true }
    ],
    "forbiddenNicknames": ["admin", "administrator", "관리자", "운영자", "하루칩", "haruchip"],
    "legalDocuments": [
      { "docType": "SERVICE_TERMS", "version": "1.0", "title": "하루칩 서비스 이용약관", "isRequired": true },
      { "docType": "PRIVACY_POLICY", "version": "1.0", "title": "개인정보 수집 및 이용 동의", "isRequired": true },
      { "docType": "MARKETING_CONSENT", "version": "1.0", "title": "마케팅 정보 수신 동의(선택)", "isRequired": false }
    ]
  },
  "meta": {
    "serverTime": "2026-12-01T09:00:01.000+09:00",
    "requestId": "req_preset_001"
  },
  "error": null
}
```

##### ③ 카테고리 생성 및 대시보드 순서 변경 (`POST /api/v1/categories`, `PUT /api/v1/categories/reorder`)

```json
// POST /api/v1/categories Request Body
{
  "categoryKey": "wedding",
  "name": "우리 결혼 준비",
  "icon": "simple_ring",
  "fillCalendarLabelBg": true,
  "bgType": "singleColor",
  "bgColorValues": ["#FFF5F7"],
  "bgImageUrl": null,
  "bgDecorations": [],
  "typoFontFamily": "Pretendard",
  "typoTextColor": "#111111",
  "typoFontSize": 14.0,
  "typoOpacity": 1.0,
  "typoPosition": "center",
  "skinThemeId": "y2k_cherry_gingham",
  "skinThemeJson": null
}

// POST /api/v1/categories Response Body (201 Created)
{
  "success": true,
  "data": {
    "id": "cat_01J9X5A0B1C2D3E4F5G6H7J8K9",
    "userId": "usr_01J9X4K2M8N7P5Q3R1S0T2V4W6",
    "categoryKey": "wedding",
    "name": "우리 결혼 준비",
    "icon": "simple_ring",
    "sortOrder": 4,
    "isInitialized": true,
    "showVisualCard": true,
    "fillCalendarLabelBg": true,
    "bgType": "singleColor",
    "bgColorValues": ["#FFF5F7"],
    "bgImageUrl": null,
    "bgDecorations": [],
    "typoFontFamily": "Pretendard",
    "typoTextColor": "#111111",
    "typoFontSize": 14.0,
    "typoOpacity": 1.0,
    "typoPosition": "center",
    "skinThemeId": "y2k_cherry_gingham",
    "skinThemeJson": null,
    "isDashboardHidden": false,
    "hiddenAt": null,
    "createdAt": "2026-12-01T09:05:00.000+09:00",
    "updatedAt": "2026-12-01T09:05:00.000+09:00"
  },
  "meta": { "serverTime": "2026-12-01T09:05:00.000+09:00", "requestId": "req_cat_001" },
  "error": null
}

// PUT /api/v1/categories/reorder Request Body
{
  "orderedCategoryIds": [
    "cat_01J9X5A0B1C2D3E4F5G6H7J8K9",
    "cat_01J9X4Z9Y8X7W6V5U4T3S2R1Q0"
  ]
}
```

##### ④ 통합 일정 생성 (`POST /api/v1/schedules`)

```json
// Request Body
{
  "categoryId": "cat_01J9X5A0B1C2D3E4F5G6H7J8K9",
  "categoryKey": "wedding",
  "groupId": null,
  "title": "웨딩홀 투어 & 시식",
  "startDate": "2026-12-12T14:00:00.000+09:00",
  "endDate": "2026-12-12T16:30:00.000+09:00",
  "isAllDay": false,
  "labelColorHex": "#FFD6E0",
  "fillLabelBackground": true,
  "ddayType": "countdown",
  "isCommonGroupEvent": false,
  "source": "personal",
  "isPublic": false,
  "kanbanStatus": "todo",
  "priority": "high",
  "reminder": "before1d9am",
  "syncGoogle": true,
  "syncNaver": false,
  "syncHaruchip": true,
  "location": "강남 라움 아트센터",
  "memo": "주차 2시간 무료, 보증인원 250명 확인 필수",
  "photoUrl": null,
  "roomLinks": [],
  "repeatRule": {
    "repeatType": "none",
    "weekdays": [],
    "daysOfMonth": [],
    "daysOfYear": [],
    "repeatEndDate": null
  }
}

// Response Body (201 Created)
{
  "success": true,
  "data": {
    "id": "sch_01J9X6M1N2P3Q4R5S6T7U8V9W0",
    "userId": "usr_01J9X4K2M8N7P5Q3R1S0T2V4W6",
    "categoryId": "cat_01J9X5A0B1C2D3E4F5G6H7J8K9",
    "categoryKey": "wedding",
    "groupId": null,
    "title": "웨딩홀 투어 & 시식",
    "startDate": "2026-12-12T14:00:00.000+09:00",
    "endDate": "2026-12-12T16:30:00.000+09:00",
    "isAllDay": false,
    "labelColorHex": "#FFD6E0",
    "fillLabelBackground": true,
    "ddayType": "countdown",
    "isCommonGroupEvent": false,
    "source": "personal",
    "isPublic": false,
    "kanbanStatus": "todo",
    "priority": "high",
    "reminder": "before1d9am",
    "syncGoogle": true,
    "syncNaver": false,
    "syncHaruchip": true,
    "externalGoogleEventId": "gcal_evt_881293ab",
    "externalNaverEventId": null,
    "location": "강남 라움 아트센터",
    "memo": "주차 2시간 무료, 보증인원 250명 확인 필수",
    "photoUrl": null,
    "isPredicted": false,
    "participantUids": [],
    "repeatRule": {
      "repeatType": "none",
      "weekdays": [],
      "daysOfMonth": [],
      "daysOfYear": [],
      "repeatEndDate": null
    },
    "createdAt": "2026-12-01T09:10:00.000+09:00",
    "updatedAt": "2026-12-01T09:10:00.000+09:00"
  },
  "meta": { "serverTime": "2026-12-01T09:10:00.000+09:00", "requestId": "req_sch_001" },
  "error": null
}
```

##### ⑤ 모임 다차수 정산 생성 및 최소 송금 계산 (`POST /api/v1/groups/{roomId}/settlements`)

```json
// Request Body (클라이언트는 원본 영수증과 예외 공제만 전송, 금액 배분/송금 그래프는 서버 계산)
{
  "title": "연말 동창회 강남 1~2차 정산",
  "settlementDate": "2026-12-05T22:00:00.000+09:00",
  "rounds": [
    {
      "roundNumber": 1,
      "title": "1차 삼겹살집",
      "totalAmount": 160000,
      "payerUserId": "usr_A",
      "attendeeUids": ["usr_A", "usr_B", "usr_C", "usr_D"],
      "exceptions": [
        {
          "title": "소주/맥주 (비음주자 제외)",
          "amount": 40000,
          "exemptMemberUids": ["usr_D"]
        }
      ]
    },
    {
      "roundNumber": 2,
      "title": "2차 카페",
      "totalAmount": 32000,
      "payerUserId": "usr_B",
      "attendeeUids": ["usr_A", "usr_B", "usr_C", "usr_D"],
      "exceptions": []
    }
  ]
}

// Response Body (201 Created — 서버가 그리디 최소 송금 알고리즘으로 산출한 확정 송금표 반환)
{
  "success": true,
  "data": {
    "id": "stl_01J9X7A1B2C3D4E5F6G7H8J9K0",
    "roomId": "grp_82a19d3f4c5e",
    "title": "연말 동창회 강남 1~2차 정산",
    "settlementDate": "2026-12-05T22:00:00.000+09:00",
    "totalAmount": 192000,
    "status": "DRAFT",
    "confirmedAt": null,
    "perMemberBreakdown": {
      "usr_A": { "paid": 160000, "share": 51334, "net": 108666 },
      "usr_B": { "paid": 32000,  "share": 51333, "net": -19333 },
      "usr_C": { "paid": 0,      "share": 51333, "net": -51333 },
      "usr_D": { "paid": 0,      "share": 38000, "net": -38000 }
    },
    "transfers": [
      { "id": 101, "fromUserId": "usr_C", "toUserId": "usr_A", "amount": 51333, "isCompleted": false },
      { "id": 102, "fromUserId": "usr_D", "toUserId": "usr_A", "amount": 38000, "isCompleted": false },
      { "id": 103, "fromUserId": "usr_B", "toUserId": "usr_A", "amount": 19333, "isCompleted": false }
    ]
  },
  "meta": { "serverTime": "2026-12-05T22:05:00.000+09:00", "requestId": "req_stl_001" },
  "error": null
}
```

##### ⑥ 휴지통 30일 보관 항목 복구 (`POST /api/v1/trash/{trashId}/restore`)

```json
// Response Body (200 OK)
{
  "success": true,
  "data": {
    "trashId": "trsh_01J9X8B2C3D4",
    "entityType": "plan",
    "restoredEntityId": "sch_01J9X6M1N2P3Q4R5S6T7U8V9W0",
    "originalTitle": "웨딩홀 투어 & 시식",
    "restoredAt": "2026-12-02T11:30:00.000+09:00"
  },
  "meta": { "serverTime": "2026-12-02T11:30:00.000+09:00", "requestId": "req_trsh_001" },
  "error": null
}
```

---

## 5. Flutter 프론트엔드 통신 교체 가이드 (Repository 패턴 전환)

> **소영(프론트엔드)을 위한 핵심 원칙**:
> - **화면(UI 위젯) 코드 수정 0줄**: 모든 `ConsumerWidget` / `ConsumerStatefulWidget`은 기존처럼 `ref.watch(categoryListProvider)`, `ref.watch(planListProvider)`만 구독합니다.
> - **Repository 추상화 계층 도입**: `Notifier`가 직접 `LocalStore`나 `FirebaseFirestore`를 호출하지 않고, 추상 인터페이스(`CategoryRepository`, `ScheduleRepository`, `GroupRoomRepository`, `PresetRepository` 등)에만 의존하게 만듭니다.
> - **단 1곳(`main.dart`)에서 스위치 전환**: 서버 주소가 준비되면 `ProviderContainer(overrides: [...])`에서 `Local*Repository`를 `Remote*Repository(dio)`로 갈아끼우는 것만으로 전체 앱이 Spring Boot + MariaDB로 전환됩니다.

---

### 5.1 UI 무변경 Repository 교체 아키텍처

```mermaid
flowchart LR
  UI["UI Widgets (ConsumerWidget)\n변경 없음 (0줄 수정)"] --> NOTIFIER["Riverpod Notifier\nCategoryListNotifier / PlanListNotifier"]
  NOTIFIER --> REPO["Abstract Repository\nCategoryRepository / ScheduleRepository"]
  REPO -. "개발/오프라인 모드\n(USE_REMOTE_API=false)" .-> LOCAL["LocalRepository\nSharedPrefsLocalStore"]
  REPO == "운영/서버 연동 모드\n(USE_REMOTE_API=true)" ==> REMOTE["RemoteRepository\nDioClient + AuthInterceptor"]
  REMOTE --> SPRING["Spring Boot 3 REST API\n/api/v1/**"]
  SPRING --> DB[("MariaDB 10.x/11.x\nutf8mb4")]
```

---

### 5.2 필수 패키지 추가 및 공용 `DioClient` · `AuthInterceptor` 구현

> 현재 `pubspec.yaml`에는 `dio`와 `flutter_secure_storage`가 포함되어 있지 않으므로, 실제 서버 연동 작업 시작 시 아래 두 패키지를 추가합니다.

```yaml
# Haruchip-main/pubspec.yaml (서버 연동 착수 시 dependencies에 추가)
dependencies:
  dio: ^5.7.0
  flutter_secure_storage: ^9.2.2
```

#### 5.2.1 토큰 보안 저장소 및 공통 응답/예외 모델 (`lib/core/network/api_response.dart`)

```dart
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

class TokenStorage {
  TokenStorage([FlutterSecureStorage? storage])
      : _storage = storage ??
            const FlutterSecureStorage(
              aOptions: AndroidOptions(encryptedSharedPreferences: true),
              iOptions: IOSOptions(
                accessibility: KeychainAccessibility.first_unlock_this_device,
              ),
            );

  static const String _accessTokenKey = 'haruchip.jwt.access_token';
  static const String _refreshTokenKey = 'haruchip.jwt.refresh_token';

  final FlutterSecureStorage _storage;

  Future<String?> readAccessToken() => _storage.read(key: _accessTokenKey);
  Future<String?> readRefreshToken() => _storage.read(key: _refreshTokenKey);

  Future<void> saveTokens({
    required String accessToken,
    required String refreshToken,
  }) async {
    await _storage.write(key: _accessTokenKey, value: accessToken);
    await _storage.write(key: _refreshTokenKey, value: refreshToken);
  }

  Future<void> clearTokens() async {
    await _storage.delete(key: _accessTokenKey);
    await _storage.delete(key: _refreshTokenKey);
  }
}

class ApiException implements Exception {
  const ApiException({
    required this.code,
    required this.message,
    this.statusCode,
  });

  final String code;
  final String message;
  final int? statusCode;

  @override
  String toString() => 'ApiException($statusCode, $code): $message';
}

class ApiResponse<T> {
  const ApiResponse({
    required this.success,
    required this.data,
    required this.errorCode,
    required this.errorMessage,
  });

  final bool success;
  final T? data;
  final String? errorCode;
  final String? errorMessage;

  factory ApiResponse.fromJson(
    Map<String, dynamic> json,
    T Function(Object? raw) fromData,
  ) {
    final success = json['success'] == true;
    final error = json['error'] as Map<String, dynamic>?;
    return ApiResponse<T>(
      success: success,
      data: success ? fromData(json['data']) : null,
      errorCode: error?['code'] as String?,
      errorMessage: error?['message'] as String?,
    );
  }

  T requireData() {
    if (!success || data == null) {
      throw ApiException(
        code: errorCode ?? 'UNKNOWN_ERROR',
        message: errorMessage ?? '서버 요청 처리 중 오류가 발생했습니다.',
      );
    }
    return data as T;
  }
}
```

#### 5.2.2 `DioClient` 및 401 자동 토큰 재발급 `AuthInterceptor` (`lib/core/network/dio_client.dart`)

```dart
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'api_response.dart';

/// 빌드 시 `--dart-define=API_BASE_URL=https://api.haruchip.app` 으로 주입
const String kApiBaseUrl = String.fromEnvironment(
  'API_BASE_URL',
  defaultValue: 'http://10.0.2.2:8080',
);

const bool kUseRemoteApi = bool.fromEnvironment(
  'USE_REMOTE_API',
  defaultValue: false,
);

class AuthInterceptor extends QueuedInterceptor {
  AuthInterceptor({
    required this.tokenStorage,
    required this.refreshDio,
    required this.onSessionExpired,
  });

  final TokenStorage tokenStorage;
  final Dio refreshDio;
  final void Function() onSessionExpired;

  @override
  Future<void> onRequest(
    RequestOptions options,
    RequestInterceptorHandler handler,
  ) async {
    final isPublic = options.extra['public'] == true;
    if (!isPublic) {
      final accessToken = await tokenStorage.readAccessToken();
      if (accessToken != null && accessToken.isNotEmpty) {
        options.headers['Authorization'] = 'Bearer $accessToken';
      }
    }
    handler.next(options);
  }

  @override
  Future<void> onError(
    DioException err,
    ErrorInterceptorHandler handler,
  ) async {
    final isUnauthorized = err.response?.statusCode == 401;
    final alreadyRetried = err.requestOptions.extra['_retried'] == true;
    final isPublic = err.requestOptions.extra['public'] == true;

    if (!isUnauthorized || alreadyRetried || isPublic) {
      handler.next(err);
      return;
    }

    final refreshToken = await tokenStorage.readRefreshToken();
    if (refreshToken == null || refreshToken.isEmpty) {
      await tokenStorage.clearTokens();
      onSessionExpired();
      handler.next(err);
      return;
    }

    try {
      final refreshResponse = await refreshDio.post<Map<String, dynamic>>(
        '/api/v1/auth/refresh',
        data: <String, dynamic>{'refreshToken': refreshToken},
      );
      final body = refreshResponse.data;
      final data = body?['data'] as Map<String, dynamic>?;
      final newAccess = data?['accessToken'] as String?;
      final newRefresh = data?['refreshToken'] as String?;

      if (newAccess == null || newRefresh == null) {
        throw const ApiException(
          code: 'REFRESH_FAILED',
          message: '토큰 갱신 응답이 올바르지 않습니다.',
          statusCode: 401,
        );
      }

      await tokenStorage.saveTokens(
        accessToken: newAccess,
        refreshToken: newRefresh,
      );

      final retryOptions = err.requestOptions;
      retryOptions.headers['Authorization'] = 'Bearer $newAccess';
      retryOptions.extra['_retried'] = true;

      final retryResponse = await refreshDio.fetch<dynamic>(retryOptions);
      handler.resolve(retryResponse);
    } catch (_) {
      await tokenStorage.clearTokens();
      onSessionExpired();
      handler.next(err);
    }
  }
}

final tokenStorageProvider = Provider<TokenStorage>((ref) => TokenStorage());

final dioProvider = Provider<Dio>((ref) {
  final tokenStorage = ref.watch(tokenStorageProvider);
  final baseOptions = BaseOptions(
    baseUrl: kApiBaseUrl,
    connectTimeout: const Duration(seconds: 10),
    receiveTimeout: const Duration(seconds: 15),
    sendTimeout: const Duration(seconds: 15),
    headers: const <String, dynamic>{
      'Content-Type': 'application/json; charset=utf-8',
      'Accept': 'application/json',
    },
  );

  final dio = Dio(baseOptions);
  final refreshDio = Dio(baseOptions);

  dio.interceptors.add(
    AuthInterceptor(
      tokenStorage: tokenStorage,
      refreshDio: refreshDio,
      onSessionExpired: () {
        // 세션 만료 시 로그인 화면으로 이동하는 전역 세션 상태 초기화 호출
      },
    ),
  );
  return dio;
});
```

---

### 5.3 Before (LocalStore) vs After (Remote Dio) 1:1 완전 비교 예시

#### 예시 ①: 카테고리 도메인 (`CategoryRepository`)

##### [BEFORE] 현재 로컬 저장소 직접 결합 코드 (`lib/features/categories/providers/category_provider.dart`)

```dart
class CategoryListNotifier extends Notifier<List<Category>> {
  @override
  List<Category> build() {
    final store = ref.watch(localStoreProvider);
    listenSelf((_, next) {
      writeJsonList(store, LocalStoreKeys.categories, next, (c) => c.toJson());
    });
    final restored =
        readJsonList(store, LocalStoreKeys.categories, Category.fromJson) ??
            const <Category>[];
    return restored
        .where((c) => !kRemovedDdayCategoryKeys.contains(c.categoryKey))
        .toList();
  }

  void upsertCategory(Category category) {
    if (state.any((c) => c.id == category.id)) {
      state = [
        for (final c in state)
          if (c.id == category.id) category else c,
      ];
    } else {
      state = [...state, category];
    }
  }
}
```

##### [AFTER] Repository 추상화 + Local/Remote 구현체 + Notifier 전환 (`lib/features/categories/data/category_repository.dart`)

```dart
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/api_response.dart';
import '../../../core/network/dio_client.dart';
import '../../../services/storage/local_store.dart';
import '../models/category.dart';

/// 1. 추상 Repository 인터페이스 (UI와 Notifier는 오직 이 계약에만 의존)
abstract class CategoryRepository {
  Future<List<Category>> fetchAll();
  Future<Category> create(Category draft);
  Future<Category> update(Category category);
  Future<void> reorder(List<String> orderedIds);
  Future<void> softDelete(String categoryId);
}

/// 2-A. 기존 로컬 저장소 구현체 (오프라인 개발/테스트용)
class LocalCategoryRepository implements CategoryRepository {
  LocalCategoryRepository(this._store);

  final LocalStore _store;

  List<Category> _readAllSync() {
    return readJsonList(_store, LocalStoreKeys.categories, Category.fromJson) ??
        const <Category>[];
  }

  Future<void> _writeAll(List<Category> items) async {
    writeJsonList(_store, LocalStoreKeys.categories, items, (c) => c.toJson());
  }

  @override
  Future<List<Category>> fetchAll() async => _readAllSync();

  @override
  Future<Category> create(Category draft) async {
    final next = [..._readAllSync(), draft];
    await _writeAll(next);
    return draft;
  }

  @override
  Future<Category> update(Category category) async {
    final next = [
      for (final item in _readAllSync())
        if (item.id == category.id) category else item,
    ];
    await _writeAll(next);
    return category;
  }

  @override
  Future<void> reorder(List<String> orderedIds) async {
    final map = {for (final c in _readAllSync()) c.id: c};
    final next = [
      for (final id in orderedIds)
        if (map.containsKey(id)) map[id]!,
    ];
    await _writeAll(next);
  }

  @override
  Future<void> softDelete(String categoryId) async {
    final next = _readAllSync().where((c) => c.id != categoryId).toList();
    await _writeAll(next);
  }
}

/// 2-B. Spring Boot + MariaDB Remote Dio 구현체 (운영용)
class RemoteCategoryRepository implements CategoryRepository {
  RemoteCategoryRepository(this._dio);

  final Dio _dio;

  @override
  Future<List<Category>> fetchAll() async {
    final res = await _dio.get<Map<String, dynamic>>(
      '/api/v1/categories',
      queryParameters: const <String, dynamic>{'includeHidden': true},
    );
    final envelope = ApiResponse<List<Category>>.fromJson(
      res.data!,
      (raw) => (raw as List<dynamic>)
          .map((e) => Category.fromJson(Map<String, dynamic>.from(e as Map)))
          .toList(),
    );
    return envelope.requireData();
  }

  @override
  Future<Category> create(Category draft) async {
    final res = await _dio.post<Map<String, dynamic>>(
      '/api/v1/categories',
      data: draft.toJson(),
    );
    final envelope = ApiResponse<Category>.fromJson(
      res.data!,
      (raw) => Category.fromJson(Map<String, dynamic>.from(raw as Map)),
    );
    return envelope.requireData();
  }

  @override
  Future<Category> update(Category category) async {
    final res = await _dio.patch<Map<String, dynamic>>(
      '/api/v1/categories/${category.id}',
      data: category.toJson(),
    );
    final envelope = ApiResponse<Category>.fromJson(
      res.data!,
      (raw) => Category.fromJson(Map<String, dynamic>.from(raw as Map)),
    );
    return envelope.requireData();
  }

  @override
  Future<void> reorder(List<String> orderedIds) async {
    await _dio.put<Map<String, dynamic>>(
      '/api/v1/categories/reorder',
      data: <String, dynamic>{'orderedCategoryIds': orderedIds},
    );
  }

  @override
  Future<void> softDelete(String categoryId) async {
    await _dio.delete<Map<String, dynamic>>('/api/v1/categories/$categoryId');
  }
}

/// 3. DI Provider (main.dart의 USE_REMOTE_API 플래그 하나로 전환)
final categoryRepositoryProvider = Provider<CategoryRepository>((ref) {
  if (kUseRemoteApi) {
    return RemoteCategoryRepository(ref.watch(dioProvider));
  }
  return LocalCategoryRepository(ref.watch(localStoreProvider));
});

/// 4. Notifier (기존 UI의 ref.watch(categoryListProvider) 인터페이스 100% 유지)
class CategoryListNotifier extends Notifier<List<Category>> {
  @override
  List<Category> build() {
    // 첫 렌더는 빈 목록(또는 캐시)으로 즉시 응답하고, 백그라운드에서 서버 동기화
    Future.microtask(_hydrateFromRepository);
    return const <Category>[];
  }

  Future<void> _hydrateFromRepository() async {
    final repo = ref.read(categoryRepositoryProvider);
    final loaded = await repo.fetchAll();
    state = loaded;
  }

  Future<void> upsertCategory(Category category) async {
    final repo = ref.read(categoryRepositoryProvider);
    final previous = state;
    final exists = state.any((c) => c.id == category.id);

    // Optimistic UI 업데이트 (사용자에게 즉각 반응)
    state = exists
        ? [for (final c in state) if (c.id == category.id) category else c]
        : [...state, category];

    try {
      final saved = exists
          ? await repo.update(category)
          : await repo.create(category);
      state = [
        for (final c in state)
          if (c.id == category.id) saved else c,
      ];
    } catch (_) {
      // 서버 오류 시 이전 상태로 안전 롤백
      state = previous;
      rethrow;
    }
  }

  Future<void> reorderCategories(List<String> orderedIds) async {
    final repo = ref.read(categoryRepositoryProvider);
    final previous = state;
    final map = {for (final c in state) c.id: c};
    state = [
      for (final id in orderedIds)
        if (map.containsKey(id)) map[id]!,
    ];
    try {
      await repo.reorder(orderedIds);
    } catch (_) {
      state = previous;
      rethrow;
    }
  }
}
```

---

#### 예시 ②: 통합 일정 도메인 (`ScheduleRepository` — `PlanListNotifier` 전환)

##### [BEFORE] 현재 로컬 저장소 + 목업 fallback 코드 (`lib/features/plan/providers/plan_provider.dart`)

```dart
class PlanListNotifier extends Notifier<List<PlanItem>> {
  @override
  List<PlanItem> build() {
    final store = ref.watch(localStoreProvider);
    listenSelf((_, next) {
      writeJsonList(store, LocalStoreKeys.plans, next, (p) => p.toJson());
    });
    final saved = readJsonList(store, LocalStoreKeys.plans, PlanItem.fromJson);
    return _sortedByDate(saved ?? mockPlanItems); // 하드코딩 목업 주입
  }
}
```

##### [AFTER] Remote Dio 구현체 (`lib/features/plan/data/schedule_repository.dart`)

```dart
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/api_response.dart';
import '../../../core/network/dio_client.dart';
import '../../../services/storage/local_store.dart';
import '../models/plan_item.dart';

abstract class ScheduleRepository {
  Future<List<PlanItem>> fetchRange({DateTime? from, DateTime? to});
  Future<PlanItem> create(PlanItem item);
  Future<PlanItem> update(PlanItem item);
  Future<void> updateKanbanStatus(String id, KanbanStatus status);
  Future<void> softDelete(String id);
}

class RemoteScheduleRepository implements ScheduleRepository {
  RemoteScheduleRepository(this._dio);

  final Dio _dio;

  @override
  Future<List<PlanItem>> fetchRange({DateTime? from, DateTime? to}) async {
    final res = await _dio.get<Map<String, dynamic>>(
      '/api/v1/schedules',
      queryParameters: <String, dynamic>{
        if (from != null) 'from': from.toIso8601String(),
        if (to != null) 'to': to.toIso8601String(),
      },
    );
    final envelope = ApiResponse<List<PlanItem>>.fromJson(
      res.data!,
      (raw) => (raw as List<dynamic>)
          .map((e) => PlanItem.fromJson(Map<String, dynamic>.from(e as Map)))
          .toList(),
    );
    return envelope.requireData();
  }

  @override
  Future<PlanItem> create(PlanItem item) async {
    final res = await _dio.post<Map<String, dynamic>>(
      '/api/v1/schedules',
      data: item.toJson(),
    );
    return ApiResponse<PlanItem>.fromJson(
      res.data!,
      (raw) => PlanItem.fromJson(Map<String, dynamic>.from(raw as Map)),
    ).requireData();
  }

  @override
  Future<PlanItem> update(PlanItem item) async {
    final res = await _dio.patch<Map<String, dynamic>>(
      '/api/v1/schedules/${item.id}',
      data: item.toJson(),
    );
    return ApiResponse<PlanItem>.fromJson(
      res.data!,
      (raw) => PlanItem.fromJson(Map<String, dynamic>.from(raw as Map)),
    ).requireData();
  }

  @override
  Future<void> updateKanbanStatus(String id, KanbanStatus status) async {
    await _dio.patch<Map<String, dynamic>>(
      '/api/v1/schedules/$id',
      data: <String, dynamic>{'kanbanStatus': status.name},
    );
  }

  @override
  Future<void> softDelete(String id) async {
    await _dio.delete<Map<String, dynamic>>('/api/v1/schedules/$id');
  }
}

final scheduleRepositoryProvider = Provider<ScheduleRepository>((ref) {
  return RemoteScheduleRepository(ref.watch(dioProvider));
});
```

---

#### 예시 ③: 클라이언트 하드코딩 프리셋 제거 → `PresetRepository` + `ETag` 부트스트랩 캐시

##### [BEFORE] 앱 내부에 하드코딩된 상수 직접 참조

```dart
// 기존 코드: 클라이언트 번들 내 상수를 직접 import하여 참조
import '../data/official_exam_database.dart';
final exams = kOfficialExamPresets; // 앱 재배포 없이는 2027년 시험 일정 갱신 불가
```

##### [AFTER] 서버 마스터 DB 조회 + `If-None-Match` (`ETag`) 로컬 캐시 (`lib/core/presets/preset_repository.dart`)

```dart
import 'dart:convert';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../network/dio_client.dart';
import '../../services/storage/local_store.dart';

class PresetRepository {
  PresetRepository(this._dio, this._store);

  static const String _etagKey = 'haruchip.presets.bootstrap.etag';
  static const String _cacheKey = 'haruchip.presets.bootstrap.json';

  final Dio _dio;
  final LocalStore _store;

  /// 앱 스플래시 단계에서 호출: 변경 없으면 304 Not Modified로 트래픽 0 소비
  Future<Map<String, dynamic>> loadBootstrap() async {
    final savedEtag = _store.readString(_etagKey);
    final res = await _dio.get<Map<String, dynamic>>(
      '/api/v1/presets/bootstrap',
      options: Options(
        extra: const <String, dynamic>{'public': true},
        headers: <String, dynamic>{
          if (savedEtag != null) 'If-None-Match': savedEtag,
        },
        validateStatus: (status) => status == 200 || status == 304,
      ),
    );

    if (res.statusCode == 304) {
      final cached = _store.readString(_cacheKey);
      if (cached != null) {
        return Map<String, dynamic>.from(jsonDecode(cached) as Map);
      }
    }

    final data = Map<String, dynamic>.from(res.data!['data'] as Map);
    final newEtag = res.headers.value('etag');
    if (newEtag != null) {
      await _store.writeString(_etagKey, newEtag);
    }
    await _store.writeString(_cacheKey, jsonEncode(data));
    return data;
  }

  /// 도메인 진입 시 지연 로드(Lazy Load) + 세션 메모리 캐시
  Future<List<Map<String, dynamic>>> fetchOfficialExams({
    bool includeExpired = false,
  }) async {
    final res = await _dio.get<Map<String, dynamic>>(
      '/api/v1/presets/exams',
      queryParameters: <String, dynamic>{'includeExpired': includeExpired},
      options: Options(extra: const <String, dynamic>{'public': true}),
    );
    final list = res.data!['data'] as List<dynamic>;
    return list.map((e) => Map<String, dynamic>.from(e as Map)).toList();
  }
}

final presetRepositoryProvider = Provider<PresetRepository>(
  (ref) => PresetRepository(
    ref.watch(dioProvider),
    ref.watch(localStoreProvider),
  ),
);

final bootstrapPresetsProvider = FutureProvider<Map<String, dynamic>>(
  (ref) => ref.watch(presetRepositoryProvider).loadBootstrap(),
);
```

---

#### 예시 ④: `main.dart` 단 1곳에서 Local/Firestore → Spring Boot API 일괄 전환

##### [BEFORE] 현재 `lib/main.dart`

```dart
final container = ProviderContainer(
  overrides: [
    baseLocalStoreProvider.overrideWithValue(SharedPrefsLocalStore(prefs)),
    userDataRemoteProvider.overrideWithValue(
      FirestoreUserDataRemote(FirebaseFirestore.instance),
    ),
    localStoreProvider.overrideWith(
      (ref) => UserScopedLocalStore(
        base: ref.watch(baseLocalStoreProvider),
        uid: ref.watch(userSessionProvider.select((s) => s.uid)),
        remote: ref.watch(userDataRemoteProvider),
      ),
    ),
    roomRemoteProvider.overrideWithValue(
      FirestoreRoomRemote(FirebaseFirestore.instance, authChanges: firebaseRoomUserChanges()),
    ),
  ],
);
```

##### [AFTER] Spring Boot 연동 전환 후 `lib/main.dart`

```dart
// 실행 커맨드:
//   로컬 모드: flutter run --dart-define=USE_REMOTE_API=false
//   서버 연동: flutter run --dart-define=USE_REMOTE_API=true --dart-define=API_BASE_URL=https://api.haruchip.app
final container = ProviderContainer(
  overrides: [
    baseLocalStoreProvider.overrideWithValue(SharedPrefsLocalStore(prefs)),
    if (kUseRemoteApi) ...[
      categoryRepositoryProvider.overrideWith(
        (ref) => RemoteCategoryRepository(ref.watch(dioProvider)),
      ),
      scheduleRepositoryProvider.overrideWith(
        (ref) => RemoteScheduleRepository(ref.watch(dioProvider)),
      ),
      // 모임방도 기존 RoomRemote 인터페이스를 구현한 DioRoomRemote로 교체
      // roomRemoteProvider.overrideWith((ref) => DioRoomRemote(ref.watch(dioProvider))),
    ],
  ],
);
```

---

### 5.4 클라이언트 잔존 하드코딩 · 목업 데이터 제거 체크리스트 (클라이언트 0% 달성)

서버 API 연동이 완료된 시점에 아래 파일들의 하드코딩 데이터를 `PresetRepository` / 각 도메인 `RemoteRepository` 호출로 교체하고 정적 상수/목업을 제거합니다.

| 구분 | 제거/교체 대상 파일 (`Haruchip-main/lib/...`) | 대체 API 엔드포인트 |
|---|---|---|
| **목업 제거** | `features/plan/data/plan_mock_data.dart` (`mockPlanItems`) | `GET /api/v1/schedules` |
| **목업 제거** | `features/travel/data/travel_mock_data.dart` (`mockTravelList`) | `GET /api/v1/travels` |
| **목업 제거** | `features/hobby/providers/hobby_provider.dart` (초기 샘플 취미) | `GET /api/v1/hobbies` |
| **목업 제거** | `features/group/providers/group_category_provider.dart` (초기 샘플 모임) | `GET /api/v1/groups` |
| **목업 제거** | `features/calendar/providers/schedule_room_provider.dart` (데모 모임방) | `GET /api/v1/groups` |
| **목업 제거** | `features/notifications/providers/notification_provider.dart` (샘플 알림) | `GET /api/v1/notifications` |
| **목업 제거** | `features/friends/providers/friends_provider.dart` (샘플 친구 3명) | `GET /api/v1/friends` |
| **프리셋 전환** | `features/categories/data/category_types.dart` | `GET /api/v1/presets/bootstrap` |
| **프리셋 전환** | `core/icons/haruchip_icon_registry.dart` (메타 목록, SVG 에셋 번들은 유지) | `GET /api/v1/presets/bootstrap` |
| **프리셋 전환** | `features/categories/models/category_skin_theme.dart` (스킨 6종) | `GET /api/v1/presets/bootstrap` |
| **프리셋 전환** | `features/calendar/models/calendar_display_settings.dart` (테마 5종/공휴일 8종) | `GET /api/v1/presets/bootstrap` |
| **프리셋 전환** | `features/auth/data/legal_documents.dart` (약관 3종 전문) | `GET /api/v1/presets/bootstrap` |
| **프리셋 전환** | `features/exam/data/official_exam_database.dart` (16개 시험·35회차·122단계) | `GET /api/v1/presets/exams` |
| **프리셋 전환** | `features/pet/data/pet_species_presets.dart` (28종·142품종) | `GET /api/v1/presets/pets` |
| **프리셋 전환** | `features/baby/data/baby_health_presets.dart` (35예방접종·8검진·7마일스톤) | `GET /api/v1/presets/baby` |
| **프리셋 전환** | `features/fandom/data/kpop_artist_presets.dart` (16그룹·107멤버) | `GET /api/v1/presets/kpop` |
| **프리셋 전환** | `features/wedding/data/wedding_presets.dart`, `wedding_budget_presets.dart`, `wedding_extras_models.dart` | `GET /api/v1/presets/wedding` |
| **프리셋 전환** | `features/hobby/data/hobby_presets.dart`, `features/travel/data/packing_presets.dart`, `features/couple/data/y2k_sticker_catalog.dart` | `GET /api/v1/presets/extras` |

---

### 5.5 백엔드(언니) · 프론트엔드(소영) 병렬 협업 실행 로드맵

| Phase | 언니 (Spring Boot 3 + MariaDB) | 소영 (Flutter + Riverpod + Dio) | 완료 검증 기준 |
|---|---|---|---|
| **Phase 1: 기반 & 프리셋** | 1) 섹션 2 DDL을 Flyway `V1__init_schema.sql`로 반영<br>2) 섹션 3 `INSERT INTO`를 `V2__seed_presets.sql`로 적재<br>3) `/api/v1/presets/**` 및 `/api/v1/auth/**` 구현 | 1) `dio`, `flutter_secure_storage` 추가<br>2) `DioClient`, `AuthInterceptor`, `TokenStorage` 구축<br>3) `PresetRepository` + `ETag` 부트스트랩 연동 | 앱 첫 기동 시 하드코딩 상수 없이 서버에서 전체 프리셋 로드 및 소셜 로그인 JWT 발급 확인 |
| **Phase 2: 핵심 5대 도메인** | 1) `users`, `user_settings`, `user_legal_consents`<br>2) `friend_relationships`, `category_partner_links`<br>3) `categories`, `unified_schedules`, `trash_items`, `notifications` API 구현 | 1) `CategoryRepository`, `ScheduleRepository`, `TrashRepository`, `FriendsRepository` 추상화<br>2) `main.dart` `USE_REMOTE_API` 스위치 연결<br>3) 목업 데이터 7종 제거 | 대시보드·캘린더·휴지통·친구 CRUD가 2개 기기(계정) 간 100% 실시간 동기화 확인 |
| **Phase 3: 모임 협업** | 1) `group_rooms`, `group_members`, `group_invite_codes`, `group_invitations`<br>2) 가용시간 집계, 공지/댓글, 투표, 다차수 정산(서버 최소 송금 검증) 구현<br>3) 계좌번호 AES-256-GCM 암호화 적용 | 1) `FirestoreRoomRemote`를 `DioRoomRemote`로 교체<br>2) 공지/투표/정산 로컬 전용 상태를 서버 API 연동으로 전환 | 초대코드 참여, 1인 1색 배정, 다차수 정산 확정 및 송금 체크가 서버 재계산값과 일치 확인 |
| **Phase 4: 세부 카테고리 12종** | 커플/다이어리, 군대, 시험, 아기, 반려동물, 생일, 덕질, 여행, 웨딩, 취미, 실용 3종(약속/목표/루틴) CRUD + 30일 만료 배치 스케줄러(`@Scheduled`) | 각 피처 Notifier의 저장소 레이어를 `Remote*Repository`로 교체 및 `backup/export`·`backup/restore` 연동 | 클라이언트 내 하드코딩/로컬전용 데이터 0건, 30일 경과 휴지통·이별 커플 자동 파기 배치 검증 완료 |
