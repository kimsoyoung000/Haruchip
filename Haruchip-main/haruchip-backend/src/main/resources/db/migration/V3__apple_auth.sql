-- Apple provider 및 서버 전용 암호화 refresh token. 기존 계정 데이터는 그대로 유지.
ALTER TABLE users ADD COLUMN IF NOT EXISTS apple_refresh_ciphertext VARCHAR(8192) NULL;

-- MariaDB의 인라인 컬럼 CHECK는 DROP CONSTRAINT로 제거할 수 없다.
-- 컬럼 정의를 유지하고 CHECK만 교체한다. 테이블 수준 CHECK가 별도로 있으면 아래에서 정리.
ALTER TABLE users MODIFY COLUMN provider VARCHAR(16) NOT NULL;
ALTER TABLE login_histories MODIFY COLUMN provider VARCHAR(16) NULL;

-- Hibernate 등의 테이블 수준 CHECK가 남았다면 실제 이름을 확인하여 변경한다.
SET @hc_old_users_check = (
  SELECT CONSTRAINT_NAME FROM information_schema.CHECK_CONSTRAINTS
  WHERE CONSTRAINT_SCHEMA = DATABASE() AND TABLE_NAME = 'users'
    AND LOWER(CHECK_CLAUSE) LIKE '%provider%'
    AND UPPER(CHECK_CLAUSE) LIKE '%NAVER%' AND UPPER(CHECK_CLAUSE) NOT LIKE '%APPLE%'
  LIMIT 1
);
SET @hc_sql = IF(@hc_old_users_check IS NULL, 'SELECT 1',
  CONCAT('ALTER TABLE users DROP CONSTRAINT `', REPLACE(@hc_old_users_check, '`', '``'), '`'));
PREPARE hc_stmt FROM @hc_sql;
EXECUTE hc_stmt;
DEALLOCATE PREPARE hc_stmt;

SET @hc_old_history_check = (
  SELECT CONSTRAINT_NAME FROM information_schema.CHECK_CONSTRAINTS
  WHERE CONSTRAINT_SCHEMA = DATABASE() AND TABLE_NAME = 'login_histories'
    AND LOWER(CHECK_CLAUSE) LIKE '%provider%'
    AND UPPER(CHECK_CLAUSE) LIKE '%NAVER%' AND UPPER(CHECK_CLAUSE) NOT LIKE '%APPLE%'
  LIMIT 1
);
SET @hc_sql = IF(@hc_old_history_check IS NULL, 'SELECT 1',
  CONCAT('ALTER TABLE login_histories DROP CONSTRAINT `', REPLACE(@hc_old_history_check, '`', '``'), '`'));
PREPARE hc_stmt FROM @hc_sql;
EXECUTE hc_stmt;
DEALLOCATE PREPARE hc_stmt;

SET @hc_sql = IF(EXISTS(SELECT 1 FROM information_schema.CHECK_CONSTRAINTS
  WHERE CONSTRAINT_SCHEMA=DATABASE() AND TABLE_NAME='users'
    AND LOWER(CHECK_CLAUSE) LIKE '%provider%' AND UPPER(CHECK_CLAUSE) LIKE '%APPLE%'),
  'SELECT 1', 'ALTER TABLE users ADD CONSTRAINT ck_users_provider_v3 CHECK (provider IN (''LOCAL'',''GOOGLE'',''KAKAO'',''NAVER'',''APPLE''))');
PREPARE hc_stmt FROM @hc_sql;
EXECUTE hc_stmt;
DEALLOCATE PREPARE hc_stmt;

SET @hc_sql = IF(EXISTS(SELECT 1 FROM information_schema.CHECK_CONSTRAINTS
  WHERE CONSTRAINT_SCHEMA=DATABASE() AND TABLE_NAME='login_histories'
    AND LOWER(CHECK_CLAUSE) LIKE '%provider%' AND UPPER(CHECK_CLAUSE) LIKE '%APPLE%'),
  'SELECT 1', 'ALTER TABLE login_histories ADD CONSTRAINT ck_login_history_provider_v3 CHECK (provider IN (''LOCAL'',''GOOGLE'',''KAKAO'',''NAVER'',''APPLE''))');
PREPARE hc_stmt FROM @hc_sql;
EXECUTE hc_stmt;
DEALLOCATE PREPARE hc_stmt;
