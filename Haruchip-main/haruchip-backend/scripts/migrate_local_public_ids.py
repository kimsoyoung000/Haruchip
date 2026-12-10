#!/usr/bin/env python3
"""소은의 명시적 승인 후 실행: 기존 로컬 데이터 보존 + UUID 컬럼만 추가/채움/제약."""
from pathlib import Path
import os
import subprocess
from datetime import datetime, timezone

ROOT = Path(__file__).resolve().parents[1]
CLI = ['mariadb', '--socket=/tmp/mariadb.sock', '-N', 'haruchip']

def query(sql):
    result = subprocess.run(CLI, input=sql, capture_output=True, text=True)
    if result.returncode:
        raise SystemExit('DB 요청 실패. SQL/개인정보는 출력하지 않습니다. 백업과 컬럼 상태를 확인하세요.')
    return result.stdout.strip()

if query("SELECT COUNT(*) FROM information_schema.columns WHERE table_schema='haruchip' AND table_name='users' AND column_name='public_id';") != '0':
    raise SystemExit('public_id 컬럼이 이미 있으므로 기존 상태를 보존하고 중단했습니다.')
backups = ROOT / 'backups'
backups.mkdir(mode=0o700, exist_ok=True)
os.chmod(backups, 0o700)
target = backups / ('before-public-id-' + datetime.now(timezone.utc).strftime('%Y%m%dT%H%M%SZ') + '.sql')
fd = os.open(target, os.O_WRONLY | os.O_CREAT | os.O_EXCL, 0o600)
with os.fdopen(fd, 'wb') as out:
    dumped = subprocess.run(['mariadb-dump', '--socket=/tmp/mariadb.sock', '--single-transaction', 'haruchip'], stdout=out, stderr=subprocess.PIPE)
if dumped.returncode:
    raise SystemExit('백업이 실패해 스키마를 바꾸지 않았습니다.')
tables = query("SELECT table_name FROM information_schema.tables WHERE table_schema='haruchip' AND table_type='BASE TABLE' ORDER BY table_name;").splitlines()
if not all(t.replace('_', '').isalnum() for t in tables):
    raise SystemExit('예상하지 못한 테이블명으로 중단했습니다.')
counts = {t: query(f'SELECT COUNT(*) FROM `{t}`;') for t in tables}
query((ROOT / 'src/main/resources/db/migration/V2__public_user_ids.sql').read_text())
if counts != {t: query(f'SELECT COUNT(*) FROM `{t}`;') for t in tables}:
    raise SystemExit('행 개수 검증 불일치. 백업을 보존했습니다. 자동 복원하지 않습니다.')
if query('SELECT COUNT(*) - COUNT(DISTINCT public_id) FROM users;') != '0':
    raise SystemExit('UUID 검증 불일치. 백업을 보존했습니다.')
print(f'기존 {len(tables)}개 테이블의 행 개수 보존 확인. 회원 {counts["users"]}명의 공개 UUID와 빈값·중복 방지를 적용했습니다.')
print('변경 전 백업은 git 제외 backups 폴더에 권한 600으로 보관했습니다.')
