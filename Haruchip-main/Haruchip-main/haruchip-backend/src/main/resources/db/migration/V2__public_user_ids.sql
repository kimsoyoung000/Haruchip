-- 데이터 보존: 기존 PK/FK는 유지하고 외부 식별자만 추가한다.
ALTER TABLE users ADD COLUMN public_id varchar(36) NULL;
UPDATE users SET public_id = LOWER(CONCAT(
    HEX(RANDOM_BYTES(4)), '-', HEX(RANDOM_BYTES(2)), '-4',
    SUBSTRING(HEX(RANDOM_BYTES(2)), 2), '-8',
    SUBSTRING(HEX(RANDOM_BYTES(2)), 2), '-', HEX(RANDOM_BYTES(6))))
WHERE public_id IS NULL;
ALTER TABLE users MODIFY COLUMN public_id varchar(36) NOT NULL;
ALTER TABLE users ADD CONSTRAINT uk_users_public_id UNIQUE (public_id);
