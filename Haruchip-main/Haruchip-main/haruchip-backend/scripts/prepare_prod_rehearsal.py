#!/usr/bin/env python3
"""명시적으로 승인된 별도 DB만 생성. 기존 DB/계정/비밀파일 덮어쓰기 및 삭제 없음."""
import base64
import os
from pathlib import Path
import secrets
import subprocess

ROOT = Path(__file__).resolve().parents[1]
ENV = ROOT / '.env.prod-test'
DB = 'haruchip_prod_test'
APP = 'haruchip_pt_app'
MIGRATE = 'haruchip_pt_migrate'

def sql(statement):
    result = subprocess.run(['mariadb', '--socket=/tmp/mariadb.sock', '-N'],
                            input=statement, text=True, capture_output=True)
    if result.returncode:
        raise SystemExit('DB 준비 요청 실패. SQL과 비밀값은 출력하지 않습니다. 관리자 권한 및 기존 계정을 확인하세요.')
    return result.stdout.strip()

if ENV.exists():
    raise SystemExit('리허설 비밀파일이 이미 있어 보존했습니다. 재생성하지 않습니다.')
if sql("SELECT COUNT(*) FROM information_schema.schemata WHERE schema_name='haruchip_prod_test';") != '0':
    raise SystemExit('리허설 DB가 이미 있어 보존했습니다. 새 DB 이름을 먼저 결정하세요.')
if sql("SELECT COUNT(*) FROM mysql.user WHERE User IN ('haruchip_pt_app','haruchip_pt_migrate');") != '0':
    raise SystemExit('리허설 계정이 이미 있어 보존했습니다.')
ignored = subprocess.run(['git', 'check-ignore', '-q', str(ENV)], cwd=ROOT)
if ignored.returncode:
    raise SystemExit('리허설 비밀파일이 git에서 제외되지 않아 중단했습니다.')
app_password = secrets.token_urlsafe(48)
migrate_password = secrets.token_urlsafe(48)
values = {
    'SPRING_PROFILES_ACTIVE': 'prod',
    'DB_URL': 'jdbc:mariadb://127.0.0.1:3307/haruchip_prod_test',
    'DB_USERNAME': APP, 'DB_PASSWORD': app_password,
    'FLYWAY_USER': MIGRATE, 'FLYWAY_PASSWORD': migrate_password,
    'JWT_SECRET': base64.b64encode(secrets.token_bytes(48)).decode(),
    'HARUCHIP_STORAGE_DIR': './uploads/prod-test',
    'HARUCHIP_PUBLIC_BASE_URL': 'http://localhost:8080',
    'CORS_ALLOWED_ORIGINS': 'http://localhost:*,http://127.0.0.1:*',
}
# 생성 파일은 쓰기 전부터 600이며 절대 stdout에 출력하지 않는다.
fd = os.open(ENV, os.O_WRONLY | os.O_CREAT | os.O_EXCL, 0o600)
with os.fdopen(fd, 'w') as out:
    for key, value in values.items():
        out.write(f"{key}='{value}'\n")
sql(f"""CREATE DATABASE {DB} CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;
CREATE USER '{APP}'@'127.0.0.1' IDENTIFIED BY '{app_password}';
CREATE USER '{MIGRATE}'@'127.0.0.1' IDENTIFIED BY '{migrate_password}';
GRANT SELECT, INSERT, UPDATE, DELETE ON {DB}.* TO '{APP}'@'127.0.0.1';
GRANT SELECT, INSERT, UPDATE, DELETE, CREATE, ALTER, INDEX, REFERENCES ON {DB}.* TO '{MIGRATE}'@'127.0.0.1';
""")
print('별도 리허설 DB와 최소 권한 계정 2개를 생성했습니다. 비밀값은 권한 600의 git 제외 파일에만 저장했습니다.')
