#!/usr/bin/env bash
set -euo pipefail
umask 077
[[ $EUID -eq 0 ]] || { echo 'Run via sudo on the approved new Ubuntu server.' >&2; exit 1; }
script_dir=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
config_dir=/etc/haruchip
env_file="$config_dir/haruchip.env"
backup_file="$config_dir/backup.cnf"
[[ ! -e "$env_file" && ! -e "$backup_file" ]] || { echo 'Existing settings; not overwritten.' >&2; exit 1; }

# V2 migration uses RANDOM_BYTES (MariaDB 10.10+). Fail before creating anything.
if ! mariadb --protocol=socket --batch --skip-column-names -e 'SELECT LENGTH(RANDOM_BYTES(1))' >/dev/null 2>&1; then
    echo 'MariaDB 10.11+ recommended; verify server version and local root socket access.' >&2
    exit 1
fi

# 기존 데이터베이스/계정에 덮어쓰기 금지. Ubuntu MariaDB의 로컬 root 소켓 사용.
found=$(mariadb --protocol=socket --batch --skip-column-names <<'SQL'
SELECT
 (SELECT COUNT(*) FROM information_schema.SCHEMATA WHERE SCHEMA_NAME='haruchipdb') +
 (SELECT COUNT(*) FROM mysql.user WHERE User IN ('haruchip_app','haruchip_migrate','haruchip_backup'));
SQL
)
[[ "$found" == "0" ]] || { echo 'Existing database or accounts found; stopped without changes.' >&2; exit 1; }

# 랜덤 hex 비밀번호는 SQL/환경 파일에 안전하게 입력할 수 있다. 출력하지 않는다.
app_password=$(openssl rand -hex 32)
migrate_password=$(openssl rand -hex 32)
backup_password=$(openssl rand -hex 32)
jwt_secret=$(openssl rand -base64 48)
apple_crypto_key=$(openssl rand -base64 32)

mariadb --protocol=socket <<SQL
CREATE DATABASE haruchipdb CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;
CREATE USER 'haruchip_app'@'127.0.0.1' IDENTIFIED BY '${app_password}';
CREATE USER 'haruchip_migrate'@'127.0.0.1' IDENTIFIED BY '${migrate_password}';
CREATE USER 'haruchip_backup'@'127.0.0.1' IDENTIFIED BY '${backup_password}';
GRANT SELECT, INSERT, UPDATE, DELETE ON haruchipdb.* TO 'haruchip_app'@'127.0.0.1';
GRANT SELECT, INSERT, UPDATE, DELETE, CREATE, ALTER, INDEX, REFERENCES ON haruchipdb.* TO 'haruchip_migrate'@'127.0.0.1';
GRANT SELECT, SHOW VIEW, TRIGGER ON haruchipdb.* TO 'haruchip_backup'@'127.0.0.1';
FLUSH PRIVILEGES;
SQL
install -d -m 0750 -o root -g root "$config_dir"
# 템플릿의 값 중 생성한 서버 비밀만 치환. 프로그램 로그에는 표시하지 않는다.
while IFS= read -r line || [[ -n "$line" ]]; do
    case "$line" in
      DB_PASSWORD=*) printf 'DB_PASSWORD=%s\n' "$app_password" ;;
      FLYWAY_PASSWORD=*) printf 'FLYWAY_PASSWORD=%s\n' "$migrate_password" ;;
      JWT_SECRET=*) printf 'JWT_SECRET=%s\n' "$jwt_secret" ;;
      APPLE_TOKEN_ENCRYPTION_KEY=*) printf 'APPLE_TOKEN_ENCRYPTION_KEY=%s\n' "$apple_crypto_key" ;;
      *) printf '%s\n' "$line" ;;
    esac
done < "$script_dir/haruchip.env.example" > "$env_file"
cat > "$backup_file" <<EOF
[client]
protocol=tcp
host=127.0.0.1
port=3306
user=haruchip_backup
password=$backup_password
EOF
chmod 0600 "$env_file" "$backup_file"
unset app_password migrate_password backup_password jwt_secret apple_crypto_key
echo 'Created new DB and restricted accounts. Fill provider IDs and HTTPS URL in /etc/haruchip/haruchip.env.'
