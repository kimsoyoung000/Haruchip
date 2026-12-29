#!/bin/sh
# 내 PC 에서 서버 + DB + 푸시를 한 번에 실행한다. 먼저 키 압축의 apply.sh 를 실행해 둘 것.
# .env.prod 가 없으면 임의의 비밀번호로 만든다(git 에 올라가지 않음).
set -eu
cd "$(dirname "$0")"

if [ ! -f .env.prod ]; then
  [ -f .env.social ] || { echo ".env.social 이 없어요. 키 압축의 apply.sh 를 먼저 실행하세요."; exit 1; }
  umask 077
  {
    for key in MARIADB_ROOT_PASSWORD DB_PASSWORD FLYWAY_PASSWORD; do echo "$key=$(openssl rand -hex 24)"; done
    echo "JWT_SECRET=$(openssl rand -hex 48)"
    cat .env.social
    echo
    echo "CORS_ALLOWED_ORIGINS=http://localhost:8080"
    echo "HARUCHIP_PUBLIC_BASE_URL=http://localhost:8080"
  } > .env.prod
fi

set -- -f docker-compose.yml
if [ -f ../config/firebase-service-account.json ]; then
  export FIREBASE_KEY_FILE="$(cd ../config && pwd)/firebase-service-account.json"
  set -- "$@" -f compose.push.yml
fi
docker compose -p "${HARUCHIP_PROJECT:-haruchip-local}" --env-file .env.prod "$@" up -d --build
