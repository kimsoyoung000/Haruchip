# 하루칩 Oracle OCI / Ubuntu 네이티브 배포

상태: 서버 승인 전까지는 파일 준비와 테스트만 진행한다. VM·고정 IP·유료 자원·도메인은 아직 생성/구매하지 않는다. Docker 방식(../README.md)과 **둘 중 하나만** 선택하고 같은 DB/포트에서 혼용하지 않는다.

## 1. OCI 인프라 (승인 후)

- **Ubuntu 24.04 LTS 권장** (최소 22.04 LTS), Java 21, 최소 2 vCPU / 4 GB RAM. OCI Shape의 OCPU와 vCPU 표기는 다를 수 있으므로 실제 메모리·CPU 및 무료 대상/예상 비용 확인 후 생성한다.
- OCI에서는 Elastic IP라는 AWS 명칭 대신 **Reserved Public IP**를 인스턴스 VNIC의 private IP에 연결한다. VCN public subnet, Internet Gateway, 적절한 route와 public IP가 필요하다.
- 관리자마다 자기 SSH 공개키를 등록한다. 개인키는 서버/채팅/Git에 전송하지 않는다. 공개키로 정상 접속을 확인한 이후 비밀번호 SSH 및 root SSH를 제한한다.

### 인바운드 허용 목록

| 포트 | 프로토콜 | 출발지 | 용도 |
|---|---|---|---|
| 22 | TCP | 내 집 공인 IPv4 /32, 언니 집 공인 IPv4 /32 각각 | SSH 관리 |
| 80 | TCP | 0.0.0.0/0 | 인증서 발급 및 HTTPS 리다이렉트 |
| 443 | TCP | 0.0.0.0/0 | 앱 HTTPS API |
| 3306 / 8080 | — | 규칙 없음 | 외부에서 접속 금지 |

OCI NSG와 서브넷 Security List 중 **어느 쪽의 규칙 하나라도 허용하면 접근할 수 있으므로** 양쪽 모두 확인한다. 기존 기본 0.0.0.0/0 → 22 및 3306/8080 허용 규칙이 없는지 확인하고 다른 팀 자원에 영향을 주는 공용 Security List를 무단으로 변경하지 않는다. IPv6는 별도로 승인·설정하기 전에는 공개하지 않는다. 소셜 토큰 검증과 인증서 갱신에 필요한 outbound HTTPS/DNS와 OS 업데이트 통신은 유지한다.

Ubuntu 방화벽도 동일하게 설정한다. **현재 SSH 접속의 실제 공인 IP와 두 번째 SSH 연결을 확인하기 전에는 기존 규칙을 지우거나 UFW를 켜지 않는다.** 아래 값은 실제 IP로 교체한다.

```sh
sudo ufw allow from MY_HOME_IPV4/32 to any port 22 proto tcp
sudo ufw allow from SISTER_HOME_IPV4/32 to any port 22 proto tcp
sudo ufw allow from 0.0.0.0/0 to any port 80 proto tcp
sudo ufw allow from 0.0.0.0/0 to any port 443 proto tcp
sudo ufw default deny incoming
sudo ufw default allow outgoing
# 기존 22/3306/8080 광범위 허용 규칙이 있으면 정확한 대상 확인 후 제거.
sudo ufw status numbered
# 두 번째 SSH 연결이 정상임을 확인한 뒤에만:
sudo ufw enable
```

## 2. MariaDB 및 Java 설치 (새 Ubuntu 서버)

**MariaDB 10.11 이상 또는 11.4 LTS를 사용한다.** Ubuntu 22.04 기본 저장소의 MariaDB 10.6은 Flyway V2에서 쓰는 RANDOM_BYTES가 없어 그대로는 마이그레이션이 실패한다. Ubuntu 24.04 기본 MariaDB 10.11은 이 요건을 충족한다. 22.04를 선택했다면 설치 전 [MariaDB 공식 APT 저장소 안내](https://mariadb.com/docs/server/server-management/install-and-upgrade-mariadb/installing-mariadb/binary-packages/installing-mariadb-deb-files)를 따라 지원 버전 저장소를 구성한다.

```sh
sudo apt update
sudo apt install -y openjdk-21-jre-headless mariadb-server nginx certbot python3-certbot-nginx openssl cron
java -version
mariadb --version
sudo mariadb-secure-installation
sudo install -m 0644 haruchip-mariadb.cnf /etc/mysql/mariadb.conf.d/60-haruchip.cnf
sudo systemctl restart mariadb
sudo ss -lntp | grep ':3306'
```

3306은 127.0.0.1에서만 LISTEN이어야 한다. mariadb-secure-installation에서 익명 사용자·테스트 DB 제거와 root 원격 인증 차단을 확인하고 root의 로컬 Unix socket 인증은 유지한다. 이미 다른 서비스가 DB를 사용한다면 설정 파일 변경 전에 팀 관리자와 충돌 여부를 확인한다.

### 새 DB 및 서비스 계정

```sh
sudo bash provision-db.sh
```

이 스크립트는 **기존 DB 또는 해당 계정이 있으면 중단**한다. 새로운 haruchipdb(utf8mb4_unicode_ci), 앱 전용 CRUD 계정, Flyway 전용 마이그레이션 계정, 읽기 전용 백업 계정을 생성하고 각기 다른 비밀번호와 JWT/AES 키를 생성한다. 비밀은 root 전용 /etc/haruchip/haruchip.env, backup.cnf에만 저장한다. 앱에게 ALL PRIVILEGES를 주지 않는다. 기존 로컬 DB haruchip은 건드리지 않는다.

## 3. Spring Boot 배포

개발 프로젝트의 실제 사용 백엔드(앱 폴더의 형제 haruchip-backend)에서 ./gradlew test bootJar를 실행한다. 빌드한 JAR과 이 네이티브 배포 파일을 승인된 SSH 연결로 Ubuntu에 전달한다. 실제 환경변수/개인 키 파일을 Git이나 일반 업로드에 포함하지 않는다.

```sh
sudo useradd --system --user-group --home-dir /var/lib/haruchip --shell /usr/sbin/nologin haruchip
sudo install -d -m 0755 /opt/haruchip
sudo install -d -m 0750 -o haruchip -g haruchip /var/lib/haruchip/uploads
sudo install -m 0644 haruchip.jar /opt/haruchip/haruchip.jar
sudo install -m 0644 haruchip.service /etc/systemd/system/haruchip.service
sudoedit /etc/haruchip/haruchip.env
```

입력할 제공자 검증값: GOOGLE_CLIENT_IDS(웹+iOS), KAKAO_APP_ID, NAVER_CLIENT_ID. 앱의 비공개 소셜 원본 파일에서 필요한 ID만 확인해 이 서버의 비공개 설정에 입력한다. 네이버 네이티브 secret이나 다른 PC의 DB 비밀번호를 복사하지 않는다. Apple 발급 후에는 APPLE_TEAM_ID, APPLE_KEY_ID, 서버 밖으로 공개되지 않는 .p8 경로를 설정한다. .p8는 예를 들어 /etc/haruchip/apple/ 아래 root:haruchip / 0640 권한 파일로 보관하고 상위 디렉터리도 해당 그룹이 탐색 가능하게 제한한다. 동일 DB를 사용하는 서버는 동일한 Apple 토큰 암호화 키를 보안 백업하여 유지한다.

Apple 키를 배치할 때만 /etc/haruchip의 그룹을 haruchip으로 변경(0750)하고 apple 하위 디렉터리를 root:haruchip 0750으로 만든다. haruchip.env와 backup.cnf는 계속 root 전용 0600으로 유지한다.

푸시 알림: 키 압축의 `firebase-service-account.json`을 서버의 /etc/haruchip/firebase.json으로 옮겨
root:haruchip 0640으로 두고(상위 /etc/haruchip은 haruchip 그룹 0750), haruchip.env에
`FIREBASE_CREDENTIALS_FILE=/etc/haruchip/firebase.json`을 넣는다. 기동 로그에 `Push enabled`가 나와야 한다.

도메인이 아직 없으면 `서버IP를-로-바꾼-값.sslip.io`(예: 1-2-3-4.sslip.io)로 무료 HTTPS 인증서를 받아 시험할 수 있다.
스토어 출시용으로는 소유한 도메인을 권장한다.

```sh
sudo systemctl daemon-reload
sudo systemctl enable --now haruchip
curl --fail http://127.0.0.1:8080/api/health
sudo ss -lntp | grep ':8080'
```

Spring은 prod 프로필에서 Flyway 마이그레이션(현재 V1~V8) 적용 후 Hibernate validate를 수행하며, 8080은 127.0.0.1에만 바인딩된다. 이미 데이터가 있는 DB는 자동 baseline 또는 초기화하지 않는다.

## 4. 도메인 + Nginx + HTTPS

구매·결제가 필요한 도메인은 팀 승인 후 실제 소유 도메인을 사용한다. DNS에 API 서브도메인의 A 레코드를 OCI Reserved Public IP로 설정한다. nginx-haruchip.conf와 nginx-haruchip-https.conf의 예시 도메인 api.haruchip.example을 실제 도메인으로 교체한다. 인증서 발급 전에는 HTTP가 백엔드에 연결되지 않도록 한다.

```sh
sudo install -m 0644 nginx-haruchip.conf /etc/nginx/sites-available/haruchip
sudo ln -s /etc/nginx/sites-available/haruchip /etc/nginx/sites-enabled/haruchip
sudo nginx -t
sudo systemctl reload nginx
sudo certbot certonly --nginx -d ACTUAL_API_DOMAIN
sudo install -m 0644 nginx-haruchip-https.conf /etc/nginx/sites-available/haruchip
sudo nginx -t
sudo systemctl reload nginx
sudo install -m 0755 -o root -g root reload-nginx.sh /etc/letsencrypt/renewal-hooks/deploy/haruchip-reload-nginx
sudo certbot renew --dry-run
curl --fail https://ACTUAL_API_DOMAIN/api/health
```

기존 기본 Nginx 사이트가 별도로 있다면 충돌 여부를 확인 후에만 비활성화한다. Certbot이 인증서를 발급/갱신하고 HTTPS 설정 파일은 HTTP→HTTPS 리다이렉트를 강제하며 443만 백엔드로 전달한다. 인증서 자동 갱신 타이머와 갱신 후 Nginx reload hook을 확인한다. Nginx는 사용자 제공 X-Forwarded-For를 누적하지 않고 실제 원격 IP로 덮어쓴다. 도메인이 확정되면 동일한 HTTPS 주소를 서버의 HARUCHIP_PUBLIC_BASE_URL과 Flutter의 HARUCHIP_API_BASE_URL에 넣는다. 웹 앱이 별도 도메인을 쓰면 CORS_ALLOWED_ORIGINS에 정확한 HTTPS 웹 원본을 넣는다.

## 5. 매일 04:00 KST 백업 / 7일 보관

```sh
sudo timedatectl set-timezone Asia/Seoul
sudo install -d -m 0700 -o root -g root /var/backups/haruchip
sudo install -m 0750 -o root -g root backup.sh /usr/local/sbin/haruchip-backup
sudo /usr/local/sbin/haruchip-backup
sudo install -m 0644 -o root -g root haruchip-backup.cron /etc/cron.d/haruchip-backup
sudo systemctl enable --now cron
sudo systemctl is-active cron
```

한 번의 백업이 끝나면 SQL gzip, 업로드 tar.gz, SHA256 체크섬이 있는 /var/backups/haruchip/haruchip_YYYYMMDD_HHMMSS/가 생긴다. 백업·무결성 검사·파일 이동이 모두 성공해야만 7일을 초과한 **이 스크립트의 스냅샷**을 자동 삭제한다. 실패 시 기존 백업을 보존한다. 비밀번호는 명령행에 노출하지 않고 root 전용 MariaDB 옵션 파일에서 읽는다.

백업은 DB의 transactional snapshot과 업로드 파일 아카이브로 구성된다. 둘 사이에 파일 변경이 있을 수 있으므로 완전한 동시성 일관성이 필요한 복구 시점은 승인된 유지보수 시간에 별도 검증한다. VM 장애에도 대비하려면 암호화된 별도 저장소에 복제하고, 새 빈 복구 DB/디렉터리에서 체크섬과 복구 시험을 한다. 운영 DB에 복구 덤프를 무단 주입하지 않는다.

## 6. DBeaver 접속 및 최종 검증

- DB Host: 127.0.0.1, Port: 3306, DB: haruchipdb; 승인된 읽기 전용 또는 필요한 작업 범위의 계정만 사용한다.
- SSH Tunnel: OCI Reserved Public IP / 22 / 개인별 SSH 키. DB 3306이나 API 8080을 공개하지 않는다.
- /api/health UP, 인증·JWT 갱신·일정 데이터 API 확인. 실제 소셜 로그인은 개발자 콘솔 등록 및 기기 실계정 테스트, 회원 탈퇴는 전용 테스트 계정만 사용한다.
- HTTPS만 앱에서 접근되는지, 백업 생성·복구 및 실패 알림을 확인한다.

### 2026-12-09 로컬 검증 결과

- 백엔드 전체 테스트 81/81, bootJar 빌드 성공.
- 실제 데이터와 분리한 MariaDB 13.1 인스턴스에서 운영 프로필로 기동하여 제한 계정으로 Flyway V1/V2/V3 적용 확인 (모두 성공), health UP.
- 실제 HTTP: 테스트 회원가입, v1 사용자 조회, 일정 저장, 토큰 갱신, 로그아웃 성공.
- 읽기 전용 백업 계정으로 SQL gzip/업로드 아카이브/체크섬 생성, 잘못된 비밀번호로 백업 실패 시 이전 백업 보존, 성공 후 7일 초과 테스트 백업만 삭제 확인.
- 새 임시 복구 DB에 덤프 복원하여 테스트 사용자와 일정 각 1개 확인. 테스트 프로세스와 임시 파일만 제거, 기존 DB·8080 서버는 변경하지 않음.
- 실제 Ubuntu systemd/cron·OCI NSG·DNS·Nginx/Certbot은 아직 서버가 없어 미검증.

공식 참고: [OCI 인스턴스 생성](https://docs.oracle.com/en-us/iaas/Content/Compute/Tasks/launchinginstance.htm), [OCI Reserved Public IP](https://docs.oracle.com/en/learn/reserved-pub-ip/index.html), [OCI 보안 규칙](https://docs.oracle.com/en-us/iaas/Content/Network/Concepts/securityrules.htm), [MariaDB dump](https://mariadb.com/docs/server/clients-and-utilities/backup-restore-and-import-clients/mariadb-dump), [Certbot](https://certbot.eff.org/), [Ubuntu Java 21](https://packages.ubuntu.com/en/openjdk-21-jre-headless).
