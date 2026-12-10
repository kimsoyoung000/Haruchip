#!/usr/bin/env bash
# Native Ubuntu: DB + 업로드 스냅샷, 무결성 검사 후 성공분만 보관. 7일 이전 생성분만 회전.
set -euo pipefail
umask 077

backup_dir=${HARUCHIP_BACKUP_DIR:-/var/backups/haruchip}
upload_dir=${HARUCHIP_UPLOAD_DIR:-/var/lib/haruchip/uploads}
cnf=${HARUCHIP_BACKUP_CNF:-/etc/haruchip/backup.cnf}
db_name=${HARUCHIP_DB_NAME:-haruchipdb}
[[ "$db_name" =~ ^[a-zA-Z0-9_]+$ ]] || { echo 'Invalid DB name' >&2; exit 1; }
[[ -f "$cnf" && -d "$upload_dir" ]] || { echo 'Missing DB settings or upload directory' >&2; exit 1; }
mkdir -p -- "$backup_dir"
backup_dir=$(cd -- "$backup_dir" && pwd -P)
[[ "$backup_dir" != / ]] || { echo 'Unsafe backup directory' >&2; exit 1; }
lock="$backup_dir/.backup-lock"
mkdir -- "$lock" 2>/dev/null || { echo 'Another backup may be running; check lock' >&2; exit 1; }
temp=''
cleanup() {
  if [[ -n "$temp" && "$temp" == "$backup_dir"/.haruchip_tmp_* && -d "$temp" ]]; then
    rm -rf -- "$temp"
  fi
  rmdir -- "$lock"
}
trap cleanup EXIT
# KST(UTC+9, DST 없음). 테스트 환경에 IANA tzdata가 없어도 동일한 시간.
stamp=$(TZ=KST-9 date +%Y%m%d_%H%M%S)
final="$backup_dir/haruchip_$stamp"
[[ ! -e "$final" ]] || { echo 'Snapshot already exists; retry later' >&2; exit 1; }
temp=$(mktemp -d "$backup_dir/.haruchip_tmp_XXXXXXXX")

# 파이프라인 중 한쪽만 실패해도 실패로 처리. 비밀번호는 argv가 아니라 0600 옵션 파일에서 읽는다.
mariadb-dump --defaults-extra-file="$cnf" --single-transaction --quick --skip-lock-tables \
  --default-character-set=utf8mb4 "$db_name" | gzip -c > "$temp/haruchip.sql.gz"
tar -C "$upload_dir" -czf "$temp/uploads.tar.gz" .
gzip -t "$temp/haruchip.sql.gz"
tar -tzf "$temp/uploads.tar.gz" >/dev/null
(
  cd -- "$temp"
  sha256sum haruchip.sql.gz uploads.tar.gz > SHA256SUMS
  sha256sum -c SHA256SUMS >/dev/null
)
mv -T -- "$temp" "$final"
temp=''

# 새로운 백업이 성공한 경우에만 7일 초과의 이 스크립트 생성 스냅샷을 삭제한다.
# 관리 디렉터리 밖/심볼릭 링크/다른 이름의 파일은 건드리지 않는다.
while IFS= read -r -d '' old; do
  [[ "$(dirname -- "$old")" == "$backup_dir" && ! -L "$old" && -d "$old" ]] || continue
  [[ "$(basename -- "$old")" =~ ^haruchip_[0-9]{8}_[0-9]{6}$ ]] || continue
  rm -rf -- "$old"
done < <(find "$backup_dir" -mindepth 1 -maxdepth 1 -type d -name 'haruchip_*' -mmin +10080 -print0)
echo "Backup completed: $(basename -- "$final")"
