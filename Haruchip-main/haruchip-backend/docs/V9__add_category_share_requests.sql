-- [초안 / 승인 후 적용] 카테고리 연동 요청 테이블 신규 추가 (커플 · 여행 · 군대 · 결혼준비)
-- 절대 규칙: 기존 V1~V8 마이그레이션 및 기존 테이블/컬럼은 일절 수정(ALTER/DROP)하지 않습니다.
-- 소은(백엔드) 검토 및 승인 후 haruchip-backend/src/main/resources/db/migration/V9__add_category_share_requests.sql 로 배치해 적용하세요.

CREATE TABLE category_share_requests (
    id VARCHAR(64) NOT NULL,
    requester_id BIGINT NOT NULL,
    recipient_id BIGINT NOT NULL,
    category_key VARCHAR(32) NOT NULL CHECK (category_key IN ('couple', 'travel', 'military', 'wedding')),
    share_scope VARCHAR(16) NOT NULL CHECK (share_scope IN ('CATEGORY', 'TRIP')),
    source_category_id VARCHAR(64) NULL,
    source_category_name VARCHAR(50) NULL,
    target_trip_id VARCHAR(64) NULL,
    target_trip_title VARCHAR(200) NULL,
    shared_room_code VARCHAR(64) NOT NULL,
    status VARCHAR(16) NOT NULL CHECK (status IN ('PENDING', 'ACCEPTED', 'REJECTED', 'CANCELED')),
    snapshot_payload JSON NULL,
    version BIGINT NOT NULL DEFAULT 0,
    responded_at DATETIME(6) NULL,
    created_at DATETIME(6) NOT NULL,
    updated_at DATETIME(6) NOT NULL,
    PRIMARY KEY (id),
    KEY idx_csr_recipient_status (recipient_id, status, created_at),
    KEY idx_csr_requester_status (requester_id, status, created_at),
    KEY idx_csr_room_code (shared_room_code),
    KEY idx_csr_target_trip (target_trip_id),
    CONSTRAINT fk_csr_requester FOREIGN KEY (requester_id) REFERENCES users (id),
    CONSTRAINT fk_csr_recipient FOREIGN KEY (recipient_id) REFERENCES users (id)
) ENGINE=InnoDB;
