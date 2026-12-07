#!/bin/bash
set -euo pipefail
set -C
umask 077
cd "$(dirname "$0")"
mkdir -p ../backups
stamp=$(date -u +%Y%m%dT%H%M%SZ)
compose=(docker compose --env-file "${HARUCHIP_DEPLOY_ENV_FILE:-.env.prod}")
# 토큰·DB 데이터는 출력하지 않고 권한 제한 파일에 기록한다.
"${compose[@]}" exec -T db sh -c 'MYSQL_PWD="$MARIADB_ROOT_PASSWORD" mariadb-dump -uroot --single-transaction --routines --events haruchip' | gzip > "../backups/db-$stamp.sql.gz.tmp"
mv -n "../backups/db-$stamp.sql.gz.tmp" "../backups/db-$stamp.sql.gz"
"${compose[@]}" exec -T backend tar -C /app/uploads -czf - . > "../backups/uploads-$stamp.tar.gz.tmp"
mv -n "../backups/uploads-$stamp.tar.gz.tmp" "../backups/uploads-$stamp.tar.gz"
echo "DB와 업로드 백업 파일을 backups 폴더에 저장했습니다."
