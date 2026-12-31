# 하루칩 DB 관리 (데이터가 쌓였을 때)

비밀번호·IP·접속 정보는 이 문서에 쓰지 않는다. 실제 값은 서버 `.env` / 로컬 스크립트에만 둔다.

## 1. 로컬 DB (이 Mac 전용, 포트 3399)
위치 `~/haruchip-local-db/` — 데이터는 `data/`, 백업은 `backups/`.

| 하고 싶은 일 | 명령 |
|---|---|
| DB 켜기 / 끄기 / 상태 | `~/haruchip-local-db/db.sh start` / `stop` / `status` |
| 백엔드 실행(첫 실행 때 V1~V10 자동 적용) | `~/haruchip-local-db/run-backend.sh` |
| SQL 콘솔 | `~/haruchip-local-db/db.sh shell` |
| 백업 / 복원 | `db.sh backup` / `db.sh restore <파일.sql.gz>` |

기존 brew MariaDB(포트 3307)는 건드리지 않았다.

## 2. 스키마(테이블) 관리
- 스키마 변경은 **새 마이그레이션 파일만** 추가한다: `src/main/resources/db/migration/V11__….sql`. 기존 V1~V10 은 수정 금지(Flyway 가 체크섬 불일치로 기동 실패).
- 운영 `prod` 프로필은 기동 때 Flyway 가 자동 적용 + `ddl-auto: validate`. Flyway 계정에 `CREATE/ALTER` 권한 필요.
- 컬럼 추가는 `ADD COLUMN IF NOT EXISTS` 로 써서 재실행에 안전하게 한다.
- 배포 순서: 백업 → 새 버전 기동(마이그레이션 자동) → 헬스체크 → 이상하면 백업으로 복원.

## 3. 백업
- 배포·마이그레이션 직전에는 항상 수동 백업. 평소엔 `deploy/backup.sh`(또는 native/ 의 cron)로 매일.
- 최소 7일치 일간 + 4주치 주간 보관, **다른 장소(다른 서버/클라우드)에도 사본**. 백업 파일에는 개인정보가 있으므로 권한 600, 저장소 커밋 금지.
- 분기마다 한 번 **복원 리허설**(임시 DB 에 복원해 서버 기동까지 확인). 복원해 본 적 없는 백업은 백업이 아니다.

## 4. 데이터가 쌓이면 보는 것
- 커지는 테이블: `login_histories`, `refresh_tokens`, `device_tokens`, `uploaded_files`(+디스크), `room_comments`, `schedule_items`, `user_app_data`.
- 자동 정리: 만료 refresh 토큰(매일 04시), 탈퇴 계정·로그인 기록·휴지통은 `retention` 배치(보관 기간 설정값). **영구 삭제는 실행 전 사람 확인**(CLAUDE.md ⑤).
- 점검 주기(월 1회): 테이블 크기(`information_schema.tables`), 디스크 사용량(`uploads/`·DB·백업), 느린 쿼리, 커넥션 풀(10) 포화 여부.
- 인덱스: 느린 쿼리가 확인될 때만 V11+ 로 추가. 미리 만들지 않는다.
- 업로드 이미지는 DB 가 아니라 디스크에 있다 → DB 백업과 `uploads/` 백업을 같이 해야 복원이 맞는다.

## 5. 개인정보·보안
- 탈퇴는 즉시 파기(계정·개인 데이터·토큰). 신규 탈퇴는 15일 보관 대상 아님. 백업에 남은 탈퇴자 데이터는 백업 만료 때 사라지게 보관 기간을 짧게 유지.
- DB 계정은 용도별 분리(앱: 읽기/쓰기, Flyway: 스키마 변경, 백업: 읽기 전용). 외부에서 3306 직접 접속 금지(방화벽/SSH 터널).
- 운영 비밀번호 교체 시: 서버 `.env` 수정 → 재기동. 저장소·채팅에 값 남기지 않는다.
