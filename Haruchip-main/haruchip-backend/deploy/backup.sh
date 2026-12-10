#!/bin/bash
set -euo pipefail
set -C
umask 077
cd "$(dirname "$0")"
mkdir -p ../backups
stamp=$(date -u +%Y%m%dT%H%M%SZ)
compose=(docker compose --env-file "${HARUCHIP_DEPLOY_ENV_FILE:-.env.prod}")
# 토큰·DB 데이터는 출력하지 않고 권한 제한 파일에 기록한다.
"${compose[@]}" exec -T db sh -c 'MYSQL_PWD="$MARIADB_ROOT_PASSWORD" mariadb-dump -uroot --single-transaction --quick --routines --events haruchip' | gzip > "../backups/db-$stamp.sql.gz.tmp"
"${compose[@]}" exec -T backend tar -C /app/uploads -czf - . > "../backups/uploads-$stamp.tar.gz.tmp"
gzip -t "../backups/db-$stamp.sql.gz.tmp"
tar -tzf "../backups/uploads-$stamp.tar.gz.tmp" >/dev/null
mv -n "../backups/db-$stamp.sql.gz.tmp" "../backups/db-$stamp.sql.gz"
mv -n "../backups/uploads-$stamp.tar.gz.tmp" "../backups/uploads-$stamp.tar.gz"
# 성공한 새 백업 이후에만 7일 초과의 기존 DB+업로드 백업 쌍을 정리한다.
backup_dir=$(cd ../backups && pwd -P)
while IFS= read -r -d '' old_db; do
  name=$(basename -- "$old_db")
  [[ "$name" =~ ^db-([0-9]{8}T[0-9]{6}Z)\.sql\.gz$ ]] || continue
  old_upload="$backup_dir/uploads-${BASH_REMATCH[1]}.tar.gz"
  [[ "$(dirname -- "$old_db")" == "$backup_dir" && -f "$old_upload" && ! -L "$old_db" && ! -L "$old_upload" ]] || continue
  # 두 백업 모두 7일이 지난 경우만 삭제한다.
  if find "$old_upload" -maxdepth 0 -type f -mmin +10080 -print -quit | grep -q .; then
    rm -- "$old_db" "$old_upload"
  fi
done < <(find "$backup_dir" -maxdepth 1 -type f -name 'db-*.sql.gz' -mmin +10080 -print0)
echo "DB와 업로드 백업 파일을 backups 폴더에 저장했습니다."
