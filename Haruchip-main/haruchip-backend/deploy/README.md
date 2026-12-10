# 하루칩 운영 DB / 배포

Oracle Ubuntu에서 Docker 없이 MariaDB+systemd+Nginx+cron으로 운영하려면 [네이티브 배포 가이드](native/README.md)를 사용한다. 두 방식은 같은 서버 DB/포트에서 동시에 사용하지 않는다. 백업은 7일 초과 성공분을 회전한다.

현재 실제 클라우드 서버나 유료 자원은 만들지 않는다. 기존 Mac MySQL(3306), MariaDB(3307), `haruchip` 데이터는 보존한다.

## 구성

MariaDB 11.4와 Java 21 백엔드. DB 포트를 호스트에 공개하지 않는다. 백엔드는 호스트 127.0.0.1:8080에만 열고 HTTPS 프록시 뒤에 둔다. DB와 업로드는 별도 영구 볼륨이다. `docker compose down -v`는 데이터를 지우므로 실행하지 않는다.

Flyway는 prod에서만 켠다. local의 기존 Hibernate update는 유지한다. H2 테스트는 Flyway를 끈다. 운영 Hibernate는 validate이고 자동 스키마 갱신이 없다. V1은 기존 16개 테이블, V2는 공개 UUID 추가 및 기존 행 채우기다. 이미 적용한 마이그레이션 파일은 수정하지 않고 다음 버전을 추가한다. 기존 데이터 DB에 baseline을 자동 적용하지 않는다.

앱 계정 `haruchip_app`에는 SELECT/INSERT/UPDATE/DELETE만, `haruchip_migrate`에는 해당 DB의 마이그레이션 권한만 준다. root 계정은 앱에 전달하지 않는다. initdb 스크립트는 빈 볼륨의 첫 초기화 때만 실행된다. 기존 볼륨에서 환경변수만 바꿔도 DB 비밀번호가 바뀌지는 않는다.

## 새 서버에서 실행

1. `.env.prod.example`의 키를 비공개 `.env.prod`에 직접 채우고 `chmod 600 .env.prod` 한다. 비밀번호는 계정별로 다르게 만들고 JWT_SECRET은 Base64 32바이트 이상으로 생성한다. 실제 파일은 git에 넣지 않는다.
2. `docker compose --env-file .env.prod config --quiet`로 검사한다. `config` 전체 출력은 비밀값을 노출하므로 쓰지 않는다.
3. `docker compose --env-file .env.prod up -d --build` 실행. 최초 prod 기동에서 Flyway → Hibernate validate 순서로 동작한다.
4. HTTPS 프록시를 설치하고 신뢰 프록시에서 전달 헤더를 덮어쓴다. CORS_ALLOWED_ORIGINS는 실제 앱 웹 도메인, HARUCHIP_PUBLIC_BASE_URL은 공개 HTTPS 주소로 설정한다. API_BASE_URL도 Flutter 릴리스 빌드에 HTTPS 주소로 주입한다.
5. health 응답과 로그인·친구·방·사진 권한 검사를 확인한다. 실제 소셜 로그인은 사용자 키 발급과 기기 테스트가 필요하다.

### Apple 인증을 운영 서버에서 켤 때

Apple Team ID, Key ID, Client ID, token encryption key를 비공개 `.env.prod`에 입력한다.
`APPLE_KEY_FILE`은 서버의 Git 저장소 밖에 보관한 .p8 파일의 실제 절대 경로이며,
컨테이너의 비특권 실행 계정이 읽을 수 있도록 최소 권한만 설정한다. .p8는 빌드 이미지에 복사하지 않는다.
동일 DB를 사용하는 서버들은 반드시 동일한 token encryption key를 사용하고 보안 백업한다.

```sh
docker compose -f docker-compose.yml -f compose.apple.yml --env-file .env.prod config --quiet
docker compose -f docker-compose.yml -f compose.apple.yml --env-file .env.prod up -d --build
```

키 발급 전에는 기본 compose만 사용한다. Apple 인증은 비활성 상태이며 다른 소셜 로그인과 DB는 기존대로 동작한다.

## 백업 / 복원

`bash backup.sh`는 DB 일관성 덤프와 업로드를 권한 제한된 `../backups/`에 저장한다. 다른 장소에도 암호화해 복제한다. 파일을 채팅·git에 올리지 않는다.

복원은 운영 DB를 덮어쓰지 말고 **새 빈 DB·볼륨**에 먼저 검증한다. 복원 대상과 데이터 파기 여부는 실행 전에 소은 확인을 받는다. 새 DB에 `gunzip -c 백업.sql.gz | mariadb ... 대상DB`로 주입하고 업로드는 새 업로드 볼륨에 `tar -xzf`로 복원한다. 비밀번호는 명령줄 인자에 쓰지 않는다. 앱 기동 후 Flyway 이력·validate·권한·사진·시뮬레이션을 확인한 뒤에만 전환한다.

## 근거

- [Spring Boot 3.5 DB 초기화 / 별도 Flyway 연결](https://docs.spring.io/spring-boot/3.5/how-to/data-initialization.html)
- [MariaDB 공식 이미지 계정 권한](https://mariadb.com/docs/server/server-management/automated-mariadb-deployment-and-administration/docker-and-mariadb/mariadb-server-docker-official-image-environment-variables)

## 이 Mac의 리허설 (2026-12-01)

소은 승인으로 `haruchip_prod_test`와 전용 앱/마이그레이션 계정을 생성했다. 비밀값은 git 제외 `.env.prod-test`(600)에만 저장했다. `scripts/prepare_prod_rehearsal.py`는 기존 파일/DB/계정이 있으면 중단하고 덮어쓰지 않는다.

백엔드 폴더에서 `set -a; source .env.prod-test; set +a; ./gradlew bootRun`으로 재실행한다. 별도 터미널에서도 같은 환경변수를 불러온 뒤 `python3 -I scripts/simulate_auth.py`를 실행하고, 끝나면 실행한 백엔드만 종료한다. DB와 생성한 테스트 데이터는 보존한다. 운영 DB를 기존 로컬 `haruchip`으로 바꿔 지정하지 않는다.

MariaDB는 JSON을 LONGTEXT + JSON_VALID 검사로 구현하고 JDBC가 LONGVARCHAR로 보고한다. 운영 전용 dialect는 이 타입의 동등성만 인정하고 다른 타입과 누락 컬럼 검사는 유지한다. V1의 JSON 유효성 제약도 유지된다. [MariaDB JSON 문서](https://mariadb.com/docs/server/reference/data-types/string-data-types/json)를 참고한다.

Docker Desktop을 실행해 실제 이미지 빌드·기동도 검증했다. MariaDB 11.4.14, UTF-8/utf8mb4_unicode_ci, Flyway V1/V2, Hibernate validate, 백엔드 UID 999를 확인했고 API 97/97 및 실제 백업/압축 검사를 통과했다. DB 초기화 스크립트는 macOS bind mount의 실행 권한 문제를 피하도록 `Dockerfile.db`에서 공식 MariaDB 이미지 안에 644로 복사한다. 스크립트의 엄격한 셸 옵션은 subshell로 한정하고 공식 SQL 함수에 명시적 DB 인자를 준다.

실제 검증 프로젝트는 `haruchip-deploy-verified`, 비밀파일은 `deploy/.env.prod-rehearsal`(600, git 제외)이다. 컨테이너는 검증 후 종료했고 볼륨은 남겼다. 초기화 실패를 발견했던 별도 프로젝트 `haruchip-deploy-check`, `haruchip-deploy-final`도 컨테이너만 종료하고 볼륨을 보존했다. 다시 실행할 때 이 이름을 새 운영 환경과 혼동하지 않는다. 볼륨 삭제는 별도 데이터 삭제 승인 후에만 한다.

이 리허설을 다시 켜려면 deploy 폴더에서 `docker compose -p haruchip-deploy-verified --env-file .env.prod-rehearsal up -d --build`를 사용한다. 백업은 `HARUCHIP_DEPLOY_ENV_FILE=.env.prod-rehearsal COMPOSE_PROJECT_NAME=haruchip-deploy-verified bash backup.sh`, 종료는 같은 compose 옵션의 `down`이다. `-v`는 붙이지 않는다.
